require "rails_helper"

RSpec.describe MarketFeed do
  let(:viewer) { create(:user) }

  it "lists open markets (closing soonest first), then markets awaiting results, then recent results" do
    later = create(:market, locks_at: 9.minutes.from_now)
    sooner = create(:market, locks_at: 2.minutes.from_now)
    locked = create(:market, :locked)
    expired = create(:market, :expired)
    resolved = create(:market, :locked)
    Markets::Resolve.call(market: resolved, winning_outcome_id: resolved.outcomes.first.id)
    cancelled = create(:market)
    Markets::Cancel.call(market: cancelled)

    markets = described_class.new(viewer:).markets

    expect(markets.first(2)).to eq([ sooner, later ])
    expect(markets[2, 2]).to contain_exactly(locked, expired)
    expect(markets.last).to eq(resolved)
    expect(markets).not_to include(cancelled)
  end

  it "puts a focused market first, even one the feed would leave out" do
    open_market = create(:market)
    cancelled = create(:market)
    Markets::Cancel.call(market: cancelled)

    expect(described_class.new(focus_id: cancelled.id).markets).to eq([ cancelled, open_market ])
    expect(described_class.new(focus_id: open_market.id).markets.first).to eq(open_market)
    expect(described_class.new(focus_id: 0).markets).to eq([ open_market ])
  end

  it "only shows the most recent results" do
    stub_const("MarketFeed::RECENT_RESULTS_LIMIT", 1)
    2.times do
      market = create(:market, :locked)
      Markets::Resolve.call(market:, winning_outcome_id: market.outcomes.first.id)
    end

    expect(described_class.new.markets.size).to eq(1)
  end

  it "looks up the viewer's bet on each market" do
    market = create(:market)
    other = create(:market)
    bet = place_bet(user: viewer, market:, outcome: "Lands it", stake: 10)

    feed = described_class.new(viewer:)

    expect(feed.bet_for(market)).to eq(bet)
    expect(feed.bet_for(other)).to be_nil
  end

  it "has no bets for a signed-out viewer" do
    market = create(:market)
    expect(described_class.new.bet_for(market)).to be_nil
  end

  it "shows a shared clip only once, using the open market that closes soonest" do
    later = create(:market, locks_at: 9.minutes.from_now)
    sooner = create(:market, :legacy_duplicate, video_url: later.video_url, locks_at: 2.minutes.from_now)
    different = create(:market, locks_at: 10.minutes.from_now)

    expect(described_class.new.markets).to eq([ sooner, different ])
  end

  it "keeps an open prediction ahead of locked and resolved copies of the clip" do
    open_market = create(:market)
    create(:market, :legacy_duplicate, :locked, video_url: open_market.video_url)
    resolved = create(:market, :legacy_duplicate, :locked, video_url: open_market.video_url)
    Markets::Resolve.call(market: resolved, winning_outcome_id: resolved.outcomes.first.id)

    expect(described_class.new.markets).to eq([ open_market ])
    expect(resolved.reload).to be_resolved
  end

  it "focuses a previous prediction without repeating the clip's open market" do
    open_market = create(:market)
    previous = create(:market, :legacy_duplicate, video_url: open_market.video_url)
    bet = place_bet(user: viewer, market: previous, outcome: "Lands it", stake: 10)
    Markets::Lock.call(market: previous)
    Markets::Resolve.call(market: previous.reload, winning_outcome_id: previous.outcomes.first.id)

    feed = described_class.new(viewer:, focus_id: previous.id)

    expect(feed.markets).to eq([ previous ])
    expect(feed.bet_for(previous)).to eq(bet.reload)
    expect(viewer.bets.find(bet.id)).to be_refunded
  end

  it "uses the newest result when resolved markets share a clip" do
    older = create(:market, :locked)
    newer = create(:market, :legacy_duplicate, :locked, video_url: older.video_url)
    [ older, newer ].each do |market|
      Markets::Resolve.call(market:, winning_outcome_id: market.outcomes.first.id)
    end

    expect(described_class.new.markets).to eq([ newer ])
  end
end
