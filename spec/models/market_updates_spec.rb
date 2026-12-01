require "rails_helper"

RSpec.describe "Committed public market invalidations", :concurrency do
  let(:market) { create(:market) }
  let(:fan) { create(:user) }

  before { allow(ActionCable.server).to receive(:broadcast) }

  it "broadcasts only the market identity and public phase after placing and changing a bet" do
    bet = place_bet(user: fan, market:, outcome: "Lands it", stake: 10)
    Betting::ChangeBet.call(bet:, outcome_id: market.outcomes.last.id, stake: 20)

    expect(ActionCable.server).to have_received(:broadcast)
      .with("market_updates:#{market.id}", { market_id: market.id, phase: "open", revision: a_string_matching(/\A[0-9a-f]{64}\z/) }).twice
  end

  it "does not broadcast a rolled-back prediction or a rejected bet" do
    market
    fan
    Market.transaction do
      place_bet(user: fan, market:, outcome: "Lands it", stake: 10)
      raise ActiveRecord::Rollback
    end
    Betting::PlaceBet.call(user: fan, market: market.reload, outcome_id: 0, stake: 10)

    expect(ActionCable.server).not_to have_received(:broadcast)
    expect(fan.bets.count).to eq(0)
  end

  it "broadcasts early locks and results without exposing the sealed answer" do
    sealed = create(:market, sealed_answer_label: "Lands it")
    Markets::Lock.call(market: sealed)
    Markets::Resolve.call(market: sealed.reload, winning_outcome_id: sealed.outcomes.first.id)

    expect(ActionCable.server).to have_received(:broadcast)
      .with("market_updates:#{sealed.id}", { market_id: sealed.id, phase: "locked", revision: a_string_matching(/\A[0-9a-f]{64}\z/) }).once
    expect(ActionCable.server).to have_received(:broadcast)
      .with("market_updates:#{sealed.id}", { market_id: sealed.id, phase: "resolved", revision: a_string_matching(/\A[0-9a-f]{64}\z/) }).once
  end

  it "broadcasts cancellations" do
    Markets::Cancel.call(market:)

    expect(ActionCable.server).to have_received(:broadcast)
      .with("market_updates:#{market.id}", { market_id: market.id, phase: "cancelled", revision: a_string_matching(/\A[0-9a-f]{64}\z/) }).once
  end

  it "does not turn a committed prediction into an HTTP error when broadcasting fails" do
    allow(ActionCable.server).to receive(:broadcast).and_raise(IOError, "Cable unavailable")
    allow(Rails.error).to receive(:report)

    expect { place_bet(user: fan, market:, outcome: "Lands it", stake: 10) }.not_to raise_error
    expect(fan.bets.count).to eq(1)
    expect(Rails.error).to have_received(:report).with(an_instance_of(IOError), handled: true, context: { market_id: market.id })
  end

  it "versions public pools and deadlines without including the sealed answer" do
    original = MarketUpdatesChannel.revision(market.reload)
    market.outcomes.first.update_columns(sealed_winner: true)
    expect(MarketUpdatesChannel.revision(market.reload)).to eq(original)

    market.locks_at += 1.minute
    expect(MarketUpdatesChannel.revision(market)).not_to eq(original)
    market.reload
    bet = place_bet(user: fan, market:, outcome: "Lands it", stake: 10)
    before_change = MarketUpdatesChannel.revision(market.reload)
    Betting::ChangeBet.call(bet:, outcome_id: market.outcomes.last.id, stake: 10)
    expect(MarketUpdatesChannel.revision(market.reload)).not_to eq(before_change)
  end
end
