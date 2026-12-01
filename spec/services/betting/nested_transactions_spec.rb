require "rails_helper"

RSpec.describe "Betting inside a caller's transaction", :concurrency do
  let(:market) { create(:market) }
  let(:fan) { create(:user, balance: 30) }

  before { allow(ActionCable.server).to receive(:broadcast) }

  def financial_state
    {
      balance: fan.reload.balance,
      ledger: fan.ledger_entries.order(:id).map(&:attributes),
      bets: market.bets.order(:id).map(&:attributes),
      market: market.reload.attributes,
      pools: market.outcomes.order(:id).pluck(:id, :pool)
    }
  end

  def place(stake:)
    Betting::PlaceBet.call(user: fan, market:, outcome_id: market.outcomes.first.id, stake:)
  end

  def change(bet, stake:, outcome_id: market.outcomes.last.id)
    Betting::ChangeBet.call(bet:, outcome_id:, stake:)
  end

  def committing_outer_transaction
    unrelated = nil
    Market.transaction do
      unrelated = create(:user, username: "outer_work")
      yield
    end
    expect(User.exists?(unrelated.id)).to be(true)
  end

  it "rolls back an unaffordable placement while unrelated outer work commits" do
    before = financial_state

    committing_outer_transaction { expect(place(stake: 50)).to be_failure }

    expect(financial_state).to eq(before)
    expect(ActionCable.server).not_to have_received(:broadcast)
  end

  it "rolls back the changed prediction and refund when its replacement stake fails" do
    bet = place(stake: 10).value
    before = financial_state

    committing_outer_transaction { expect(change(bet, stake: 50)).to be_failure }

    expect(financial_state).to eq(before)
    expect(ActionCable.server).to have_received(:broadcast).once
  end

  it "rejects invalid placements and changes without aborting the caller's work" do
    bet = place(stake: 10).value
    before = financial_state

    committing_outer_transaction do
      expect(place(stake: 0)).to be_failure
      expect(change(bet, stake: 0)).to be_failure
    end

    expect(financial_state).to eq(before)
    expect(ActionCable.server).to have_received(:broadcast).once
  end

  it "does not write or broadcast a no-op change inside the caller's transaction" do
    bet = place(stake: 10).value
    before = financial_state

    committing_outer_transaction do
      expect(change(bet, stake: 10, outcome_id: bet.outcome_id)).to be_success
    end

    expect(financial_state).to eq(before)
    expect(ActionCable.server).to have_received(:broadcast).once
  end

  it "does not commit or broadcast a successful placement before the outer transaction commits" do
    before = financial_state

    Market.transaction do
      expect(place(stake: 10)).to be_success
      expect(ActionCable.server).not_to have_received(:broadcast)
      raise ActiveRecord::Rollback
    end

    expect(financial_state).to eq(before)
    expect(ActionCable.server).not_to have_received(:broadcast)
  end

  it "does not commit or broadcast a successful change before the outer transaction commits" do
    bet = place(stake: 10).value
    before = financial_state

    Market.transaction do
      expect(change(bet, stake: 20)).to be_success
      expect(ActionCable.server).to have_received(:broadcast).once
      raise ActiveRecord::Rollback
    end

    expect(financial_state).to eq(before)
    expect(ActionCable.server).to have_received(:broadcast).once
  end
end
