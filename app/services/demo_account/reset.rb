module DemoAccount
  # The shared demo login (fan@tolchu.app) starts clean on every sign-in, so whoever tries the
  # app next is not stuck behind someone else's bets: its bets and wallet history are cleared
  # and its balance goes back to the starting credits.
  #
  # Stakes still waiting on a result come back out of their pools. Markets that already settled
  # keep their pools and prediction counts, because other bettors were paid from those totals.
  class Reset < ApplicationService
    EMAIL = "fan@tolchu.app".freeze

    def self.applies_to?(user)
      user.email_address == EMAIL
    end

    def initialize(user:)
      @user = user
    end

    def perform
      return false unless self.class.applies_to?(@user)

      reopened = []
      User.transaction do
        # Markets before the user, the same order placing a bet takes its locks in.
        markets = Market.where(id: @user.bets.pending.select(:market_id)).order(:id).lock.to_a
        @user.lock!
        pending = @user.bets.pending.to_a
        fail!("A bet was placed while the demo account was resetting") unless pending.all? { |bet| markets.map(&:id).include?(bet.market_id) }

        pending.each do |bet|
          Outcome.update_counters(bet.outcome_id, pool: -bet.stake)
          Market.update_counters(bet.market_id, total_pool: -bet.stake, bets_count: -1)
          reopened << bet.market_id
        end
        LedgerEntry.where(user_id: @user.id).delete_all
        Bet.where(user_id: @user.id).delete_all
        @user.update_columns(balance: 0, updated_at: Time.current)
        @user.wallet.credit!(User::STARTING_CREDITS, kind: :starting_credits)
      end
      reopened.uniq.each { |market_id| MarketUpdatesChannel.broadcast(market_id) }
      true
    end
  end
end
