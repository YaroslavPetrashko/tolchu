require "rails_helper"

RSpec.describe "Wallet snapshots" do
  it "includes the current balance and a zero revision before any ledger entry" do
    user = create(:user, balance: 3)

    expect(user.wallet.snapshot).to eq(amount: 3, revision: 0)
  end

  it "reloads a stale user and versions the balance with that user's latest ledger entry" do
    user = create(:user, balance: 3)
    stale = User.find(user.id)
    user.wallet.credit!(50, kind: :refund)
    revision = user.ledger_entries.maximum(:id)
    create(:user).wallet.credit!(10, kind: :payout)

    expect(stale.wallet.snapshot).to eq(amount: 53, revision:)
    user.wallet.debit!(53, kind: :stake)
    expect(stale.wallet.snapshot).to eq(amount: 0, revision: user.ledger_entries.maximum(:id))
  end

  context "during a wallet mutation", :concurrency do
    it "never pairs an old amount with a newly committed revision" do
      user = create(:user, balance: 3)
      balance_read = Concurrent::CountDownLatch.new(1)
      continue_read = Concurrent::CountDownLatch.new(1)
      writer_finished = Concurrent::CountDownLatch.new(1)
      writer = reader = nil
      begin
        reader = Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            fresh = User.find(user.id)
            allow(fresh).to receive(:balance).and_wrap_original do |original|
              amount = original.call
              balance_read.count_down
              continue_read.wait
              amount
            end
            fresh.wallet.snapshot
          end
        end
        expect(balance_read.wait(5)).to be(true)
        writer = Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            User.find(user.id).wallet.credit!(50, kind: :refund)
          ensure
            writer_finished.count_down
          end
        end
        writer_finished.wait(1)
        continue_read.count_down
        result = reader.value
        writer.value

        expect(result).to eq(amount: 3, revision: 0)
        expect(user.reload.balance).to eq(53)
      ensure
        continue_read.count_down
        writer&.join
        reader&.join
      end
    end
  end
end
