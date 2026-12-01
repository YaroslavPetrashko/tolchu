class MarketFeed
  RECENT_RESULTS_LIMIT = 12
  PAGE_SIZE = 12
  class InvalidCursor < StandardError; end

  attr_reader :viewer, :now, :focus_id, :page_number

  def initialize(viewer: nil, now: Time.current, focus_id: nil, cursor: nil)
    @viewer = viewer
    @focus_id = focus_id
    state = cursor_state(cursor) if cursor.present?
    @now = state ? Time.iso8601(state.fetch("time")) : now
    @position = state&.fetch("position")
    @page_number = state ? state.fetch("page") : 1
    @focused = base.find_by(id: focus_id) if !state && focus_id
    @focus_url = state ? state["focus_url"] : @focused&.video_url
  end

  def markets
    @markets ||= begin
      capacity = PAGE_SIZE - (@focused ? 1 : 0)
      rows = ranked_markets.limit(capacity + 1).to_a
      @more = rows.size > capacity
      page = rows.first(capacity)
      @last = page.last
      @focused ? [ @focused, *page ] : page
    end
  end

  def next_cursor
    markets
    return unless @more

    verifier.generate({ "time" => now.iso8601(6), "page" => page_number + 1, "focus_url" => @focus_url,
                        "position" => [ @last[:feed_phase], @last[:feed_order].to_s("F"), @last[:feed_id] ] },
                      purpose: "pagination", expires_in: 1.hour)
  end

  def bet_for(market)
    viewer_bets[market.id]
  end

  private
    def base
      Market.includes(:creator, :outcomes, :winning_outcome)
    end

    def ranked_markets
      recent = Market.resolved.order(resolved_at: :desc, id: :desc).limit(RECENT_RESULTS_LIMIT).select(:id)
      eligible = Market.where(status: %w[open locked]).or(Market.where(id: recent)).where(created_at: ..now)
      eligible = eligible.where.not(video_url: @focus_url) if @focus_url
      time = Market.connection.quote(now)
      phase = "CASE WHEN status = 'open' AND locks_at > #{time} THEN 0 WHEN status IN ('open', 'locked') THEN 1 ELSE 2 END"
      order = "CASE WHEN (#{phase}) = 0 THEN EXTRACT(EPOCH FROM locks_at) WHEN (#{phase}) = 1 THEN -EXTRACT(EPOCH FROM locks_at) ELSE -EXTRACT(EPOCH FROM COALESCE(resolved_at, created_at)) END"
      id = "CASE WHEN (#{phase}) = 0 THEN id ELSE -id END"
      ranked = eligible.select("markets.*", "#{phase} AS feed_phase", "#{order} AS feed_order", "#{id} AS feed_id",
                               "ROW_NUMBER() OVER (PARTITION BY video_url ORDER BY #{phase}, #{order}, #{id}) AS clip_rank")
      scope = base.from("(#{ranked.to_sql}) AS markets").where("clip_rank = 1")
      scope = scope.where("(feed_phase, feed_order, feed_id) > (?, ?::numeric, ?)", *@position) if @position
      scope.order(Arel.sql("feed_phase, feed_order, feed_id"))
    end

    def verifier
      Rails.application.message_verifier("market-feed")
    end

    def cursor_state(cursor)
      state = verifier.verified(cursor, purpose: "pagination") if cursor.is_a?(String) && cursor.bytesize <= 2_048
      valid = state.is_a?(Hash) && state["page"].is_a?(Integer) && state["page"] > 1 &&
              state["time"].is_a?(String) && state["position"].is_a?(Array) && state["position"].size == 3 &&
              state["position"][0].in?(0..2) && state["position"][1].is_a?(String) &&
              BigDecimal(state["position"][1], exception: false)&.finite? && state["position"][2].is_a?(Integer) &&
              (state["focus_url"].nil? || state["focus_url"].is_a?(String))
      raise InvalidCursor, "This feed link expired or is invalid. Reload the feed." unless valid

      Time.iso8601(state.fetch("time"))
      state
    rescue ArgumentError
      raise InvalidCursor, "This feed link expired or is invalid. Reload the feed."
    end

    def viewer_bets
      @viewer_bets ||= viewer ? viewer.bets.where(market_id: markets.map(&:id)).includes(:outcome).index_by(&:market_id) : {}
    end
end
