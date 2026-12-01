class WalletsController < ApplicationController
  ACTIVITY_LIMIT = 50

  def show
    @user = Current.user
    @activity_page = page_number(:activity_page)
    ledger = @user.ledger_entries
    latest_predictions = ledger.where.not(bet_id: nil).group(:bet_id).select("MAX(id)")
    @entries = ledger.where(bet_id: nil).or(ledger.where(id: latest_predictions))
                    .includes(:market, bet: :outcome).order(created_at: :desc, id: :desc)
                    .limit(ACTIVITY_LIMIT + 1).offset((@activity_page - 1) * ACTIVITY_LIMIT).to_a
    @more_entries = @entries.size > ACTIVITY_LIMIT
    @entries = @entries.first(ACTIVITY_LIMIT)
    @bet_counts = @user.bets.group(:status).count
    @prediction_net = @user.bets.where(status: %i[won lost]).sum("payout - stake")
  end

  private
    def page_number(name)
      page = Integer(params[name].to_s, exception: false)
      page&.between?(1, 100_000) ? page : 1
    end
end
