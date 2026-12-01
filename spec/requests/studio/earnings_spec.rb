require "rails_helper"

RSpec.describe "Creator earnings" do
  let(:creator) { create(:user) }

  def rewarded_market(owner: creator, **attributes)
    market = create(:market, creator: owner, **attributes)
    place_bet(user: create(:user), market:, outcome: "Lands it", stake: 100)
    place_bet(user: create(:user), market:, outcome: "Bails", stake: 100)
    Markets::Lock.call(market:)
    expect(Markets::Resolve.call(market:, winning_outcome_id: outcome(market, "Lands it").id)).to be_success
    market.reload
  end

  it "requires sign-in" do
    get studio_markets_path

    expect(response).to redirect_to(new_session_path)
  end

  it "shows lifetime and per-market earnings from the creator reward ledger" do
    first = rewarded_market(question: "First earned reward?")
    second = rewarded_market(question: "Second earned reward?")
    first.update_columns(creator_reward: 999)
    creator.wallet.credit!(200, kind: :payout, market: first)
    creator.wallet.credit!(300, kind: :starting_credits)
    sign_in_as creator

    get studio_markets_path

    document = Nokogiri::HTML5(response.body)
    expect(document.at_css("#creator-earnings-total").text).to eq("10 credits")
    expect(document.at_css("#creator-earnings-total .credit-amount svg[aria-hidden='true']")).to be_present
    expect(document.at_css("#creator-earnings-total .visually-hidden").text).to eq("credits")
    [ first, second ].each do |market|
      reward = document.at_css("#studio_market_#{market.id} .settlement div:nth-child(3) dd")
      expect(reward.text).to eq("5 credits")
    end
    expect(document.text).not_to include("999 credits")
  end

  it "does not include another creator's rewards or market details" do
    rewarded_market
    rival = rewarded_market(owner: create(:user), question: "Private rival earnings?")
    sign_in_as creator

    get studio_markets_path

    document = Nokogiri::HTML5(response.body)
    expect(document.at_css("#creator-earnings-total").text).to eq("5 credits")
    expect(document.at_css("#studio_market_#{rival.id}")).to be_nil
    expect(response.body).not_to include("Private rival earnings?")
  end

  it "explains zero earnings without counting refunds or uncontested settlements" do
    market = create(:market, creator:)
    place_bet(user: create(:user), market:, outcome: "Lands it", stake: 100)
    Markets::Lock.call(market:)
    Markets::Resolve.call(market:, winning_outcome_id: outcome(market, "Lands it").id)
    creator.wallet.credit!(100, kind: :refund, market:)
    sign_in_as creator

    get studio_markets_path

    document = Nokogiri::HTML5(response.body)
    expect(document.at_css("#creator-earnings-total").text).to eq("0 credits")
    expect(response.body).to include("No creator rewards yet")
    expect(document.at_css("#studio_market_#{market.id} .settlement div:nth-child(3) dd").text).to eq("0 credits")
  end

  it "includes rewards credited by request-time sealed settlement" do
    market = create(:market, creator:, sealed_answer_label: "Lands it")
    place_bet(user: create(:user), market:, outcome: "Lands it", stake: 100)
    place_bet(user: create(:user), market:, outcome: "Bails", stake: 100)
    market.update_columns(locks_at: 1.minute.ago)
    sign_in_as creator

    get studio_markets_path

    expect(market.reload).to be_resolved
    expect(Nokogiri::HTML5(response.body).at_css("#creator-earnings-total").text).to eq("5 credits")
  end
end
