require "rails_helper"

RSpec.describe DemoAccount::Reset do
  let(:fan) { create(:user, username: "fan", email_address: "fan@tolchu.app") }
  let(:other) { create(:user) }
  let(:open_market) { create(:market, outcome_labels: [ "Lands it", "Bails" ]) }
  let(:settled_market) { create(:market, outcome_labels: [ "Lands it", "Bails" ]) }

  before do
    place_bet(user: fan, market: open_market, outcome: "Lands it", stake: 30)
    place_bet(user: other, market: open_market, outcome: "Bails", stake: 20)
    place_bet(user: fan, market: settled_market, outcome: "Lands it", stake: 50)
    place_bet(user: other, market: settled_market, outcome: "Bails", stake: 50)
    Markets::Lock.call(market: settled_market)
    Markets::Resolve.call(market: settled_market.reload, winning_outcome_id: outcome(settled_market, "Lands it").id)
  end

  it "clears the demo fan's bets and wallet history and restores the starting credits" do
    expect(fan.reload.balance).not_to eq(User::STARTING_CREDITS)

    expect(described_class.call(user: fan).value).to be(true)

    expect(fan.reload.balance).to eq(User::STARTING_CREDITS)
    expect(fan.bets).to be_empty
    expect(fan.ledger_entries.map { |entry| [ entry.kind, entry.amount, entry.balance_after ] })
      .to eq([ [ "starting_credits", User::STARTING_CREDITS, User::STARTING_CREDITS ] ])
  end

  it "takes pending stakes back out of the pool so the fan can bet on that market again" do
    allow(MarketUpdatesChannel).to receive(:broadcast)

    described_class.call(user: fan)

    expect(open_market.reload).to have_attributes(total_pool: 20, bets_count: 1)
    expect(outcome(open_market, "Lands it").pool).to eq(0)
    expect(outcome(open_market, "Bails").pool).to eq(20)
    expect(MarketUpdatesChannel).to have_received(:broadcast).with(open_market.id).once
    expect(Betting::PlaceBet.call(user: fan.reload, market: open_market, outcome_id: outcome(open_market, "Bails").id, stake: 10)).to be_success
  end

  it "leaves settled markets and everyone else's bets and credits as they were" do
    before_reset = [ settled_market.reload.attributes.slice("total_pool", "bets_count", "house_take", "status"),
                     settled_market.outcomes.map(&:pool), other.reload.balance, other.bets.count, other.ledger_entries.count ]

    described_class.call(user: fan)

    expect([ settled_market.reload.attributes.slice("total_pool", "bets_count", "house_take", "status"),
             settled_market.outcomes.map(&:pool), other.reload.balance, other.bets.count, other.ledger_entries.count ]).to eq(before_reset)
    expect(settled_market.practice_for?(fan, fan.bet_on(settled_market))).to be(true)
  end

  it "does nothing for any other account" do
    expect { expect(described_class.call(user: other).value).to be(false) }
      .not_to change { [ other.reload.balance, other.bets.count, other.ledger_entries.count, Bet.count ] }
  end

  it "can run again on an already clean account" do
    2.times { described_class.call(user: fan) }

    expect(fan.reload.balance).to eq(User::STARTING_CREDITS)
    expect(fan.ledger_entries.count).to eq(1)
  end
end
