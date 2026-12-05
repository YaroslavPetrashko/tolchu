require "rails_helper"

RSpec.describe PracticePick do
  let(:market) { create(:market, :locked, outcome_labels: [ "Lands it", "Bails" ]) }
  let(:resolved) do
    create(:market, outcome_labels: [ "Lands it", "Bails" ]).tap do |settled|
      place_bet(user: create(:user), market: settled, outcome: "Lands it", stake: 60)
      place_bet(user: create(:user), market: settled, outcome: "Bails", stake: 40)
      Markets::Lock.call(market: settled)
      Markets::Resolve.call(market: settled.reload, winning_outcome_id: outcome(settled, "Lands it").id)
      settled.reload
    end
  end

  it "says a pick on the winning outcome was right and what the stake would have paid" do
    pick = described_class.find(market: resolved, outcome_id: outcome(resolved, "Lands it").id, stake: "20")

    expect(pick).to have_attributes(won?: true, status: "won", stake: 20)
    # 20 more on the winner: pool 120, rake 5, so 115 * 20 / 80 = 28 back, 8 up.
    expect(pick.net).to eq(8)
    expect(pick.message).to eq("Called it. Practice round: no credits won or lost.")
    expect(pick.to_params).to eq(practice: outcome(resolved, "Lands it").id, practice_stake: 20)
  end

  it "says a pick on any other outcome missed and would have lost the stake" do
    pick = described_class.find(market: resolved, outcome_id: outcome(resolved, "Bails").id.to_s, stake: 15)

    expect(pick).to have_attributes(won?: false, status: "lost", net: -15)
    expect(pick.message).to start_with("Missed it.")
  end

  it "uses the default stake when none is given and keeps stakes within the betting limits" do
    id = outcome(resolved, "Bails").id

    expect(described_class.find(market: resolved, outcome_id: id).stake).to eq(Bet::DEFAULT_STAKE)
    expect(described_class.find(market: resolved, outcome_id: id, stake: "lots").stake).to eq(Bet::DEFAULT_STAKE)
    expect(described_class.find(market: resolved, outcome_id: id, stake: 5_000).stake).to eq(Bet::MAX_STAKE)
    expect(described_class.find(market: resolved, outcome_id: id, stake: -3).stake).to eq(Bet::MIN_STAKE)
  end

  it "is pending on a locked market until the result is in" do
    pick = described_class.find(market:, outcome_id: market.outcomes.first.id, stake: 25)

    expect(pick).to have_attributes(pending?: true, won?: false, status: "pending", verdict: "Pending", net: nil, stake: 25)
    expect(pick.message).to eq("Practice pick in. The result isn't out yet, and no credits are at stake.")

    market.update_columns(status: "resolved", winning_outcome_id: market.outcomes.first.id)
    expect(described_class.find(market: market.reload, outcome_id: market.outcomes.first.id)).to have_attributes(status: "won", verdict: "Called it")
    expect(described_class.find(market:, outcome_id: market.outcomes.last.id)).to have_attributes(status: "lost", verdict: "Missed")
  end

  it "has nothing to say while real betting is open, on a cancelled market, or about another market's outcome" do
    expect(described_class.find(market: create(:market), outcome_id: Outcome.last.id)).to be_nil
    expect(described_class.find(market: resolved, outcome_id: market.outcomes.first.id)).to be_nil
    expect(described_class.find(market: resolved, outcome_id: nil)).to be_nil

    market.update_columns(status: "cancelled")
    expect(described_class.find(market: market.reload, outcome_id: market.outcomes.first.id)).to be_nil
  end
end
