namespace :markets do
  desc "Persist the locked status for open markets whose betting window has passed"
  task lock_expired: :environment do
    now = Time.current
    count = Markets::LockExpired.call(now:).value
    puts "Locked #{count} expired #{count == 1 ? 'market' : 'markets'}."
    settled = 0
    failed_ids = []
    Market.due_for_sealed_settlement(now).in_batches(of: 100) do |batch|
      settled += Markets::SettleSealed.call(now:, scope: batch, limit: 100, failed_ids:).value
    end
    puts "Settled #{settled} sealed #{settled == 1 ? 'market' : 'markets'}."
    abort "Failed to settle markets: #{failed_ids.join(', ')}." if failed_ids.any?
  end
end
