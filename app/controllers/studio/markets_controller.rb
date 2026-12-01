module Studio
  class MarketsController < ApplicationController
    PHASE_ORDER = { locked: 0, open: 1, resolved: 2, cancelled: 3 }.freeze

    before_action :set_market, only: %i[ lock resolve cancel ]

    def index
      Markets::SettleSealed.call
      @markets = Current.user.created_markets.includes(:outcomes, :winning_outcome).order(created_at: :desc, id: :desc)
                        .sort_by.with_index { |market, index| [ PHASE_ORDER.fetch(market.phase), index ] }
    end

    def new
      @market = Current.user.created_markets.build(freeze_at: 0)
      build_blank_outcomes
    end

    def create
      @market = Current.user.created_markets.build(market_params.merge(stored_video))
      @market.betting_window_minutes = Market::BETTING_WINDOW_MINUTES
      @market.video_url = helpers.rails_blob_path(@market.video, only_path: true) if @market.video.attached?
      @market.sealed_answer_label = sealed_answer_label
      if @market.save
        redirect_to studio_markets_path, flash: { fresh: @market.id }
      else
        build_blank_outcomes
        render :new, status: :unprocessable_entity
      end
    end

    def lock
      redirect_with Markets::Lock.call(market: @market)
    end

    def resolve
      redirect_with Markets::Resolve.call(market: @market, winning_outcome_id: params[:winning_outcome_id])
    end

    def draft
      render json: Markets::Draft.call(**clip_params)
    rescue Markets::Draft::Unavailable
      head :service_unavailable
    end

    def review
      render json: Markets::Draft.review(**clip_params, outcomes: Array(params[:outcomes]).map(&:to_s),
                                         answer: params[:answer].to_s, freeze_at: params[:freeze_at].to_f)
    rescue Markets::Draft::Unavailable
      head :service_unavailable
    end

    def preview
      market = Current.user.created_markets.build(market_params.except(:video, :video_url))
      return head :unprocessable_entity unless market.outcomes.size.between?(Market::MIN_OUTCOMES, Market::MAX_OUTCOMES)

      market.locks_at = Market::BETTING_WINDOW_MINUTES.minutes.from_now
      market.outcomes.each.with_index(1) { |outcome, index| outcome.id = index }
      render partial: "studio/markets/preview", locals: { market: }
    end

    def cancel
      redirect_with Markets::Cancel.call(market: @market)
    end

    private
      def set_market
        @market = Current.user.created_markets.find(params[:id])
      end

      def market_params
        params.expect(market: [ :question, :description, :video, :video_url, :freeze_at,
                                outcomes_attributes: [ [ :label ] ] ])
      end

      def stored_video
        file = market_params[:video]
        return {} unless file.respond_to?(:original_filename)

        { video: ActiveStorage::Blob.create_and_upload!(io: file, filename: file.original_filename, content_type: file.content_type) }
      end

      def clip_params
        frames = Array(params[:frames]).first(Markets::Draft::MAX_FRAMES).map do |frame|
          { at: frame[:at].to_f, image: frame[:image].to_s }
        end
        { frames:, duration: params[:duration].to_f }
      end

      def sealed_answer_label
        index = params.dig(:market, :sealed_answer).to_s
        params.dig(:market, :outcomes_attributes, index, :label).to_s
      end

      def build_blank_outcomes
        (Market::MAX_OUTCOMES - @market.outcomes.size).times { @market.outcomes.build }
      end

      def redirect_with(result)
        if result.success?
          redirect_to studio_markets_path, status: :see_other
        else
          redirect_to studio_markets_path, alert: result.error, status: :see_other
        end
      end
  end
end
