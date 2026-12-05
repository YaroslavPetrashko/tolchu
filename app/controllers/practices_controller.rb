# Practice picks on clips whose betting has closed, with or without a result yet.
# Open to guests; nothing is written and no credits move.
class PracticesController < ApplicationController
  allow_unauthenticated_access

  def create
    market = Market.includes(:creator, :outcomes, :winning_outcome).find(params[:market_id])
    context = params[:context] == "feed" ? "feed" : "page"
    viewer_bet = Current.user&.bet_on(market)
    pick = PracticePick.find(market:, outcome_id: params[:outcome_id], stake: params[:stake]) if market.practice_for?(Current.user, viewer_bet)

    respond_to do |format|
      if pick
        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(market, partial: "markets/market",
                                                    locals: { market:, viewer_bet:, context:, practice_pick: pick })
        end
        format.html { redirect_to market_path(market, **pick.to_params) }
      else
        message = market.practice_for?(Current.user, viewer_bet) ? "Pick one of the outcomes to practice" : "Practice isn't open on this clip"
        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(helpers.dom_id(market, :bet_hint), partial: "markets/bet_hint",
                                                    locals: { market:, message: }), status: :unprocessable_entity
        end
        format.html { redirect_to market_path(market), flash: { bet_error: message, bet_error_market_id: market.id } }
      end
    end
  end
end
