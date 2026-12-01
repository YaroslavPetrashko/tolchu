require "rails_helper"

RSpec.describe "Shared prediction rate limit" do
  let(:fan) { create(:user) }
  let(:market) { create(:market) }
  let(:limiter_store) { ActiveSupport::Cache::MemoryStore.new }
  let(:turbo_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    allow(Rails.cache).to receive(:increment) { |*args, **options| limiter_store.increment(*args, **options) }
    sign_in_as fan
  end

  def fill_mixed_bucket
    post market_bets_path(market), params: { outcome_id: market.outcomes.first.id, stake: 10, context: "feed" }
    @bet = fan.bets.sole
    19.times do |index|
      patch market_bet_path(market, @bet), params: { outcome_id: market.outcomes.last.id, stake: 11 + index, context: "feed" },
                                            headers: turbo_headers
      expect(response).to have_http_status(:ok)
    end
  end

  it "blocks a change after twenty mixed requests without changing the prediction or ledger" do
    fill_mixed_bucket
    expect(Betting::ChangeBet).not_to receive(:call)
    ledger_count = fan.ledger_entries.count

    patch market_bet_path(market, @bet), params: { outcome_id: market.outcomes.first.id, stake: 50, context: "feed" },
                                          headers: turbo_headers

    expect(response).to have_http_status(:too_many_requests)
    expect(response.body).to include(%(target="bet_hint_market_#{market.id}"), "placing bets too fast", 'role="status"')
    expect(response.body).not_to include('target="flash"')
    expect(@bet.reload.stake).to eq(29)
    expect(fan.ledger_entries.count).to eq(ledger_count)
  end

  it "also blocks creation after the shared bucket fills and renders its HTML error on the feed" do
    fill_mixed_bucket
    another = create(:market)
    expect(Betting::PlaceBet).not_to receive(:call)

    post market_bets_path(another), params: { outcome_id: another.outcomes.first.id, stake: 10, context: "feed" }

    expect(response).to redirect_to(root_path(focus: another.id, anchor: "market_#{another.id}"))
    follow_redirect!
    fragment = Nokogiri::HTML5(response.body)
    expect(fragment.at_css("#bet_hint_market_#{another.id}").text).to include("placing bets too fast")
    expect(another.bets.count).to eq(0)
  end

  it "allows another user's changes while the first user's bucket is full" do
    fill_mixed_bucket
    other = create(:user)
    other_bet = place_bet(user: other, market:, outcome: market.outcomes.first.label, stake: 10)
    delete session_path
    sign_in_as other

    patch market_bet_path(market, other_bet), params: { outcome_id: market.outcomes.last.id, stake: 20 }, headers: turbo_headers

    expect(response).to have_http_status(:ok)
    expect(other_bet.reload.stake).to eq(20)
  end

  it "accepts changes again once the shared minute expires" do
    fill_mixed_bucket

    travel 61.seconds do
      patch market_bet_path(market, @bet), params: { outcome_id: market.outcomes.first.id, stake: 50 }, headers: turbo_headers
    end

    expect(response).to have_http_status(:ok)
    expect(@bet.reload.stake).to eq(50)
  end
end
