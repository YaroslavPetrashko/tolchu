module Markets
  # Settles a bounded batch of sealed markets whose betting window has closed. It runs inside
  # page loads (the feed, a clip page, a card refresh), so it must be cheap when
  # nothing is due and must never raise: a passing database clash is retried,
  # and a market that still cannot settle is logged and skipped so the rest
  # settle and the page renders.
  class SettleSealed < ApplicationService
    DEFAULT_LIMIT = 10
    MAX_ATTEMPTS = 3
    # Errors that come from timing, not from the market itself. The whole
    # settlement is one transaction that has been rolled back, so trying again
    # is safe.
    PASSING_ERRORS = [
      ActiveRecord::TransactionRollbackError, # deadlocks, serialization failures
      ActiveRecord::LockWaitTimeout,
      ActiveRecord::QueryCanceled
    ].freeze

    def initialize(now: Time.current, scope: Market.all, limit: DEFAULT_LIMIT, failed_ids: nil)
      raise ArgumentError, "limit must be a positive integer" unless limit.is_a?(Integer) && limit.positive?

      @now = now
      @scope = scope
      @limit = limit
      @failed_ids = failed_ids
    end

    def perform
      due = @scope.due_for_sealed_settlement(@now).reorder(:locks_at, :id).limit(@limit)
      return 0 unless due.exists?

      due.includes(:sealed_winner).to_a.count { |market| settle(market) }
    end

    private
      def settle(market)
        attempts = 0
        begin
          attempts += 1
          result = Resolve.call(market:, winning_outcome_id: market.sealed_winner.id)
          return true if result.success?
          return false if market.reload.settled?

          raise Failure, result.error
        rescue *PASSING_ERRORS
          retry if attempts < MAX_ATTEMPTS
          raise
        end
      rescue StandardError => e
        @failed_ids << market.id if @failed_ids
        Rails.logger.error("[Markets::SettleSealed] market #{market.id} could not be settled: #{e.class}: #{e.message}")
        Rails.error.report(e, handled: true, context: { market_id: market.id })
        false
      end
  end
end
