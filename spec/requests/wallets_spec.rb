require "rails_helper"

RSpec.describe "Wallet" do
  it "requires a signed-in user" do
    get wallet_path
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    let(:fan) { User.register(username: "fan", email_address: "fan@example.com", password: "password123") }
    let(:market) { create(:market, question: "Will the free throw go in?", outcome_labels: %w[Swish Brick]) }
    let(:other_market) { create(:market, question: "Will he land the kickflip?") }

    before { sign_in_as fan }

    it "shares the labeled app navigation and keeps the wallet balance unique" do
      get wallet_path

      document = Nokogiri::HTML5(response.body)
      expect(document.css(".app-nav a.app-nav__item").map { |link| link.text.strip }).to eq([ "Watch", "Wallet", "Create", "Studio" ])
      expect(document.at_css('.app-nav a[aria-current="page"]')["href"]).to eq(wallet_path)
      expect(document.css("#wallet-balance").size).to eq(1)
      expect(document.at_css('.app-account[aria-haspopup="dialog"]')).to be_present
      expect(document.at_css(".account-sheet__handle")).to be_nil
    end

    it "shows the balance and a single receipt per prediction with icon-labeled amounts" do
      place_bet(user: fan, market:, outcome: "Swish", stake: 100)
      place_bet(user: create(:user), market:, outcome: "Brick", stake: 100)
      place_bet(user: fan, market: other_market, outcome: "Bails", stake: 40)
      Markets::Lock.call(market:)
      Markets::Resolve.call(market:, winning_outcome_id: outcome(market, "Swish").id)

      get wallet_path

      expect(Nokogiri::HTML5(response.body).at_css(".wallet-hero__balance").text).to eq("1,050 credits")
      document = Nokogiri::HTML5(response.body)
      expect(document.css(".ledger__status").map(&:text)).to include("Won", "Pending")
      expect(document.css(".ledger__net").text).to include("+90")
      expect(response.body).to include("Welcome bonus", "+1,000")
      expect(document.css(".ledger__entry").size).to eq(3)
      receipt = document.at_css(".ledger__entry--won")
      expect(receipt.at_css(".ledger__call").text).to include("100 credits staked")
      expect(receipt.at_css(".ledger__return").text).to include("190 credits")
      expect(document.css("details, summary")).to be_empty
    end

    it "shows lost and refunded predictions" do
      place_bet(user: fan, market:, outcome: "Swish", stake: 30)
      place_bet(user: create(:user), market:, outcome: "Brick", stake: 30)
      place_bet(user: fan, market: other_market, outcome: "Bails", stake: 20)
      Markets::Lock.call(market:)
      Markets::Resolve.call(market:, winning_outcome_id: outcome(market, "Brick").id)
      Markets::Cancel.call(market: other_market)

      get wallet_path

      document = Nokogiri::HTML5(response.body)
      expect(document.css(".ledger__status").map(&:text)).to include("Lost", "Refunded")
      expect(document.css(".ledger__net").text).to include("−30")
      expect(document.at_css(".ledger__entry--refunded .ledger__return").text).to include("20 credits", "Stake refunded")
    end

    it "nudges new users toward the feed" do
      get wallet_path
      expect(response.body).to include("No predictions yet.")
    end
  end
end
