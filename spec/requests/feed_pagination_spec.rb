require "rails_helper"

RSpec.describe "Feed continuation" do
  def cards
    Nokogiri::HTML5(response.body).css("article.clip-card")
  end

  def continuation
    Nokogiri::HTML5(response.body).at_css('a[rel="next"]')["href"]
  end

  it "offers a normal continuation link and a matching Turbo frame" do
    markets = create_list(:market, 13)

    get root_path

    expect(cards.size).to eq(12)
    expect(response.body).to include('id="feed-page-1"', 'data-turbo-frame="feed-page-2"')
    get continuation

    expect(response).to have_http_status(:ok)
    expect(cards.map { |card| card["id"] }).to eq([ "market_#{markets.last.id}" ])
    expect(response.body).to include('id="feed-page-2"', "You're all caught up.")
    expect(response.body).not_to include("Load more clips")
  end

  it "renders each continuation for the requesting viewer, never the cursor's original viewer" do
    first_viewer = create(:user)
    next_viewer = create(:user)
    markets = create_list(:market, 13)
    market = markets.last
    place_bet(user: first_viewer, market:, outcome: "Lands it", stake: 10)
    place_bet(user: next_viewer, market:, outcome: "Bails", stake: 30)
    sign_in_as first_viewer
    get root_path
    path = continuation
    get path
    expect(response.body).to include('title="Lands it">Lands it</button>')

    delete session_path
    sign_in_as next_viewer
    get path
    expect(response.body).to include('title="Bails">Bails</button>')
    expect(response.body).not_to include('title="Lands it">Lands it</button>')

    delete session_path
    get path
    expect(response.body).to include("Sign in to predict")
    expect(response.body).not_to include("wallet-balance", "clip-card--review")
  end

  it "rejects a malformed continuation with a bad-request response" do
    get root_path(cursor: "not-a-cursor")

    expect(response).to have_http_status(:bad_request)
    expect(response.body).to include("This feed link expired or is invalid.", "Reload feed")
  end

  it "includes a coherent versioned wallet update inside a signed-in continuation frame" do
    user = create(:user, balance: 80)
    create_list(:market, 13)
    sign_in_as user
    get root_path
    path = continuation
    user.wallet.debit!(70, kind: :stake)

    get path, headers: { "Turbo-Frame" => "feed-page-2" }

    fragment = Nokogiri::HTML5(response.body)
    frame = fragment.at_css("turbo-frame#feed-page-2")
    wallet = frame.at_css('turbo-stream[target="wallet-balance"] #wallet-balance')
    expect(wallet).to be_present
    expect(wallet["data-wallet-balance-amount-value"]).to eq("10")
    expect(wallet["data-wallet-balance-revision-value"]).to eq(user.ledger_entries.maximum(:id).to_s)
    expect(frame.at_css('input[name="stake"]')["max"]).to eq("10")
  end

  it "keeps an expired frame request recoverable through a full feed reload" do
    get root_path(cursor: "not-a-cursor"), headers: { "Turbo-Frame" => "feed-page-2" }

    expect(response).to have_http_status(:bad_request)
    expect(response.body).to include('id="feed-page-2" target="_top"', 'href="/"')
  end
end
