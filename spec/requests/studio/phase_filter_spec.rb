require "rails_helper"

RSpec.describe "Studio phase counts and filters" do
  let(:creator) { create(:user) }

  before { sign_in_as creator }

  def document
    Nokogiri::HTML5(response.body)
  end

  def loaded_records(class_name)
    count = 0
    listener = ->(*, payload) { count += payload[:record_count] if payload[:class_name] == class_name }
    ActiveSupport::Notifications.subscribed(listener, "instantiation.active_record") { yield }
    count
  end

  def summary_stats
    document.css(".studio-stats > div").to_h do |item|
      [ item.at_css("dt").text.strip, item.at_css("dd").text.strip.to_i ]
    end
  end

  it "computes phase summary counts for the creator only without loading extra Market records" do
    create(:market, :locked, creator:, question: "Locked one?")
    create(:market, :expired, creator:, question: "Expired one?")
    create(:market, creator:, question: "Live one?")
    settled = create(:market, :locked, creator:, question: "Settled one?")
    Markets::Resolve.call(market: settled, winning_outcome_id: settled.outcomes.first.id)
    cancelled = create(:market, creator:, question: "Cancelled one?")
    Markets::Cancel.call(market: cancelled)

    rival_settled = create(:market, :locked, question: "Rival settled?")
    Markets::Resolve.call(market: rival_settled, winning_outcome_id: rival_settled.outcomes.first.id)
    create(:market, :locked, question: "Rival locked?")

    stub_const("Studio::MarketsController::PAGE_SIZE", 2)
    count = loaded_records("Market") { get studio_markets_path }

    expect(response).to have_http_status(:ok)
    expect(count).to be <= 3
    expect(summary_stats).to eq(
      "Needs result" => 2,
      "Live" => 1,
      "Settled" => 1,
      "Total markets" => 5
    )
    expect(document.at_css(".studio-stats .is-action dt").text.strip).to eq("Needs result")
    expect(document.css(".studio-filters a").map(&:text)).to eq([ "All", "Needs action", "Live", "Settled", "Cancelled" ])
    expect(document.at_css('.studio-filters a[aria-current="page"]').text).to eq("All")
  end

  it "loads zero Market records when the creator has no markets" do
    count = loaded_records("Market") { get studio_markets_path }

    expect(count).to eq(0)
    expect(summary_stats).to eq("Needs result" => 0, "Live" => 0, "Settled" => 0, "Total markets" => 0)
    expect(document.at_css(".studio-stats .is-action")).to be_nil
    expect(document.css(".studio-filters a").map(&:text)).to eq([ "All", "Needs action", "Live", "Settled" ])
  end

  it "filters by phase, handles invalid params safely, and shows a filtered empty state" do
    locked = create(:market, :locked, creator:, question: "Locked one?")
    expired = create(:market, :expired, creator:, question: "Expired one?")
    live = create(:market, creator:, question: "Live one?")

    get studio_markets_path(phase: "action")
    expect(document.css("article.studio-card").map { |card| card["id"] }).to contain_exactly(
      "studio_market_#{locked.id}",
      "studio_market_#{expired.id}"
    )
    expect(document.at_css('.studio-filters a[aria-current="page"]').text).to eq("Needs action")

    get studio_markets_path(phase: "live")
    expect(document.css("article.studio-card").map { |card| card["id"] }).to eq([ "studio_market_#{live.id}" ])
    expect(document.at_css('.studio-filters a[aria-current="page"]').text).to eq("Live")

    get studio_markets_path(phase: "settled")
    expect(document.css("article.studio-card")).to be_empty
    expect(response.body).to include("No markets match this filter.")
    expect(document.at_css('.empty-state a[href="/studio/markets#markets-heading"]').text).to eq("Show all markets")
    expect(summary_stats).to eq("Needs result" => 2, "Live" => 1, "Settled" => 0, "Total markets" => 3)

    [ "bogus", "", [ "live" ] ].each do |invalid|
      get studio_markets_path, params: { phase: invalid }
      expect(response).to have_http_status(:ok)
      expect(document.at_css('.studio-filters a[aria-current="page"]').text).to eq("All")
      expect(document.css("article.studio-card").size).to eq(3)
    end
  end

  it "preserves the active phase filter and anchor across pagination" do
    stub_const("Studio::MarketsController::PAGE_SIZE", 2)
    create_list(:market, 3, creator:)
    create(:market, :locked, creator:)

    count = loaded_records("Market") { get studio_markets_path(phase: "live") }
    expect(count).to be <= 3

    next_link = document.css('nav[aria-label="Studio market pages"] a').find { |link| link.text == "More markets" }
    expect(next_link["href"]).to include("page=2", "phase=live", "#markets-heading")

    get studio_markets_path(page: 2, phase: "live")
    expect(document.css("article.studio-card").size).to eq(1)
    prev_link = document.css('nav[aria-label="Studio market pages"] a').find { |link| link.text == "Previous markets" }
    expect(prev_link["href"]).to include("page=1", "phase=live", "#markets-heading")
  end
end
