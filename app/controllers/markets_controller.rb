class MarketsController < ApplicationController
  allow_unauthenticated_access only: %i[ index show card ]
  before_action :settle_sealed_markets

  def index
    @feed = MarketFeed.new(viewer: Current.user, focus_id: Integer(params[:focus].to_s, exception: false), cursor: params[:cursor])
  rescue MarketFeed::InvalidCursor
    render :feed_expired, status: :bad_request
  end

  def show
    @market = Market.includes(:creator, :outcomes, :winning_outcome).find(params[:id])
    @viewer_bet = Current.user&.bet_on(@market)
    @practice_pick = practice_pick_for(@market, @viewer_bet)
  end

  def card
    market = Market.includes(:creator, :outcomes, :winning_outcome).find(params[:id])
    context = params[:context] == "page" ? "page" : "feed"
    user = Current.user&.reload
    viewer_bet = user&.bet_on(market)
    streams = [ turbo_stream.replace(market, partial: "markets/market",
                                     locals: { market:, viewer_bet:, context:, practice_pick: practice_pick_for(market, viewer_bet) }) ]
    if user
      streams << turbo_stream.replace("wallet-balance", partial: "layouts/wallet_balance", locals: { user: })
      streams << turbo_stream.replace("session-strip", partial: "markets/session_strip")
    end
    render turbo_stream: streams
  end

  private
    # A practice pick lives only in the link, so a refreshed card keeps showing its result.
    def practice_pick_for(market, viewer_bet)
      return unless params[:practice].present? && market.practice_for?(Current.user, viewer_bet)

      PracticePick.find(market:, outcome_id: params[:practice], stake: params[:practice_stake])
    end

    def settle_sealed_markets
      scope = action_name == "index" ? Market.all : Market.where(id: params[:id])
      Markets::SettleSealed.call(scope:)
    end
end
