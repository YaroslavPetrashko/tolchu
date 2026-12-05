require "rails_helper"

RSpec.describe "HTML prediction returns on a continued feed" do
  let(:fan) { create(:user) }
  let(:market) { create(:market, locks_at: 10.minutes.from_now) }

  before do
    create_list(:market, 13)
    market
    sign_in_as fan
  end

  def document
    Nokogiri::HTML5(response.body)
  end

  def expect_focused_return
    expect(response).to redirect_to(root_path(focus: market.id, anchor: "market_#{market.id}"))
    follow_redirect!
    expect(document.css("article.clip-card").first["id"]).to eq("market_#{market.id}")
  end

  it "returns an HTML prediction from page two to its visible review card" do
    get root_path
    expect(document.at_css("#market_#{market.id}")).to be_nil
    get document.at_css('a[rel="next"]')["href"]
    expect(document.at_css("#market_#{market.id}")).to be_present

    post market_bets_path(market), params: { outcome_id: market.outcomes.first.id, stake: 10, context: "feed" }

    expect_focused_return
    expect(document.at_css("#market_#{market.id} .bet-pill__pick").text).to eq("Lands it")
    expect(fan.bets.sole.stake).to eq(10)
  end

  it "returns an HTML edit to the changed prediction rather than the first feed page" do
    bet = place_bet(user: fan, market:, outcome: "Lands it", stake: 10)

    patch market_bet_path(market, bet), params: { outcome_id: market.outcomes.last.id, stake: 20, context: "feed" }

    expect_focused_return
    expect(document.at_css("#market_#{market.id} .bet-pill__pick").text).to eq("Bails")
    expect(bet.reload.stake).to eq(20)
  end

  it "shows a rejected prediction's error on the affected clip" do
    post market_bets_path(market), params: { outcome_id: market.outcomes.first.id, stake: 101, context: "feed" }

    expect_focused_return
    expect(document.at_css("#bet_hint_market_#{market.id}").text).to include("Stake must be less than or equal to 100")
    expect(fan.bets).to be_empty
  end

  it "keeps rate-limit feedback visible for a clip beyond page one" do
    store = ActiveSupport::Cache::MemoryStore.new
    allow(Rails.cache).to receive(:increment) { |*args, **options| store.increment(*args, **options) }
    20.times do
      post market_bets_path(market), params: { outcome_id: market.outcomes.first.id, stake: 101, context: "feed" }
    end
    expect(Betting::PlaceBet).not_to receive(:call)

    post market_bets_path(market), params: { outcome_id: market.outcomes.first.id, stake: 10, context: "feed" }

    expect_focused_return
    expect(document.at_css("#bet_hint_market_#{market.id}").text).to include("placing bets too fast")
    expect(fan.bets).to be_empty
  end

  it "focuses the affected prediction when another market uses the same clip" do
    earlier = Market.where.not(id: market.id).first
    market.update_columns(video_url: earlier.video_url)

    post market_bets_path(market), params: { outcome_id: market.outcomes.first.id, stake: 10, context: "feed" }

    expect_focused_return
    expect(document.at_css("#market_#{earlier.id}")).to be_nil
    expect(document.at_css("#market_#{market.id} .bet-pill__pick").text).to eq("Lands it")
  end
end
