require "rails_helper"

RSpec.describe "Practice predictions on settled clips" do
  let(:creator) { create(:user, username: "StuntLab") }
  let(:market) { create(:market, creator:, question: "Will he land the kickflip?", outcome_labels: [ "Lands it", "Bails" ]) }
  let(:bettor) { create(:user) }
  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    place_bet(user: bettor, market:, outcome: "Lands it", stake: 60)
    place_bet(user: create(:user), market:, outcome: "Bails", stake: 40)
  end

  def settle
    Markets::Lock.call(market:)
    Markets::Resolve.call(market: market.reload, winning_outcome_id: outcome(market, "Lands it").id)
  end

  def card
    Nokogiri::HTML5.fragment(response.body).at_css("#market_#{market.id}")
  end

  def records
    [ Bet.count, LedgerEntry.count, User.sum(:balance), market.reload.total_pool, market.bets_count ]
  end

  context "when the result is in" do
    before { settle }

    it "offers guests a practice pad that hides the result and keeps the clip before the ending" do
      get root_path

      expect(card[:class].split).to include("clip-card--practice", "clip-card--resolved")
      expect(card["data-clip-revealed-value"]).to eq("false")
      expect(card.at_css("form.bet-pad--live")["action"]).to eq(market_practice_path(market))
      expect(card.at_css("form.bet-pad--live")["data-bet-pad-practice-value"]).to eq("true")
      expect(card.at_css("input[name=stake]")["max"]).to eq(Bet::MAX_STAKE.to_s)
      expect(card.text).to include("Practice round · no credits")
      expect(card.at_css("input[type=submit]")["value"]).to eq("Practice bet")
      expect(card.css(".outcome--winner, .outcome__winner")).to be_empty
      expect(card.css(".outcome__odds").size).to eq(2)
    end

    it "lets a signed-in fan with no credits practice too" do
      fan = create(:user)
      fan.wallet.debit!(fan.balance, kind: :stake)
      sign_in_as fan

      get root_path

      expect(card.at_css("input[name=stake]")["max"]).to eq(Bet::MAX_STAKE.to_s)
      expect(card.at_css("form.bet-pad--live input[type=submit]")["disabled"]).to be_nil
    end

    it "reveals a correct pick and the ending without saving anything or moving credits" do
      sign_in_as create(:user)

      expect do
        post market_practice_path(market), params: { outcome_id: outcome(market, "Lands it").id, stake: 20, context: "feed" }, headers: turbo
      end.not_to change { records }

      expect(response).to have_http_status(:ok)
      expect(card[:class].split).to include("clip-card--practice", "clip-card--review", "clip-card--won")
      expect(card["data-clip-revealed-value"]).to eq("true")
      expect(card.at_css(".bet-pad__figure").text).to include("+8")
      expect(card.at_css(".bet-pill").text).to include("Lands it", "Practice", "Called it")
      expect(card.at_css(".bet-pad__hint").text).to eq("Called it. Practice round: no credits won or lost.")
      expect(card.at_css(".bet-pad__hint")[:class]).not_to include("error")
      expect(card.at_css("form")).to be_nil
      expect(card["data-live-market-url-value"]).to include("practice=#{outcome(market, 'Lands it').id}", "practice_stake=20")
    end

    it "tells a guest when the pick missed" do
      post market_practice_path(market), params: { outcome_id: outcome(market, "Bails").id, stake: 20 }, headers: turbo

      expect(card[:class].split).to include("clip-card--lost")
      expect(card.at_css(".bet-pad__figure").text).to include("−20")
      expect(card.at_css(".bet-pill").text).to include("Bails", "Missed")
    end

    it "keeps the practice result when the card refreshes" do
      get card_market_path(market, context: "feed", practice: outcome(market, "Bails").id, practice_stake: 20), headers: turbo

      expect(response.body).to include("clip-card--lost", "Missed")
      expect(response.body).not_to include("Practice bet")
    end

    it "falls back to the clip's page without JavaScript and keeps the answer off it until the pick" do
      get market_path(market)
      expect(response.body).to include("Practice bet")
      expect(response.body).not_to include("is-winner", "(winner)")

      post market_practice_path(market), params: { outcome_id: outcome(market, "Lands it").id, stake: 10 }
      expect(response).to redirect_to(market_path(market, practice: outcome(market, "Lands it").id, practice_stake: 10))
      follow_redirect!

      expect(response.body).to include("Called it", "is-winner")
      expect(response.body).not_to include("Practice bet")
    end

    it "asks for an outcome when none was picked" do
      post market_practice_path(market), params: { stake: 10 }, headers: turbo

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Pick one of the outcomes to practice")

      post market_practice_path(market), params: { stake: 10 }
      expect(response).to redirect_to(market_path(market))
      expect(flash[:bet_error]).to eq("Pick one of the outcomes to practice")
    end

    it "shows fans who really bet their result, not a practice round" do
      sign_in_as bettor
      get root_path

      expect(card[:class].split).to include("clip-card--won")
      expect(card[:class].split).not_to include("clip-card--practice")
      expect(card["data-clip-revealed-value"]).to eq("true")

      post market_practice_path(market), params: { outcome_id: outcome(market, "Bails").id }, headers: turbo
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Practice isn&#39;t open on this clip").or include("Practice isn't open on this clip")
    end

    it "shows the creator the result of their own clip" do
      sign_in_as creator
      get market_path(market, practice: outcome(market, "Bails").id)

      expect(card[:class].split).not_to include("clip-card--practice")
      expect(response.body).to include("Winner", "is-winner", "Settled")
      expect(response.body).not_to include("Practice bet")
    end
  end

  it "does not open practice before the result is in" do
    Markets::Lock.call(market:)

    get root_path
    expect(card[:class].split).not_to include("clip-card--practice")
    expect(response.body).not_to include("Practice bet")

    post market_practice_path(market), params: { outcome_id: outcome(market, "Lands it").id }, headers: turbo
    expect(response).to have_http_status(:unprocessable_entity)
    expect(card).to be_nil

    get card_market_path(market, context: "feed", practice: outcome(market, "Lands it").id), headers: turbo
    expect(response.body).not_to include("Called it", "Missed")
  end
end
