require "rails_helper"

RSpec.describe "Request-time settlement bounds" do
  def due_market(**attributes)
    create(:market, :expired, sealed_answer_label: "Lands it", **attributes)
  end

  it "settles only the requested clip on its show page" do
    unrelated = due_market
    target = due_market

    get market_path(target)

    expect(response).to have_http_status(:ok)
    expect(target.reload).to be_resolved
    expect(unrelated.reload).to be_open
  end

  it "settles only the requested clip on a card refresh" do
    unrelated = due_market
    target = due_market

    get card_market_path(target)

    expect(response).to have_http_status(:ok)
    expect(target.reload).to be_resolved
    expect(unrelated.reload).to be_open
  end

  it "caps feed settlement even when more markets are due" do
    markets = create_list(:market, 11, :expired, sealed_answer_label: "Lands it")

    get root_path

    expect(response).to have_http_status(:ok)
    expect(markets.count { |market| market.reload.resolved? }).to eq(10)
  end

  it "caps Studio work to the signed-in creator's markets" do
    creator = create(:user)
    unrelated = due_market
    markets = create_list(:market, 11, :expired, creator:, sealed_answer_label: "Lands it")
    sign_in_as creator

    get studio_markets_path

    expect(response).to have_http_status(:ok)
    expect(markets.count { |market| market.reload.resolved? }).to eq(10)
    expect(unrelated.reload).to be_open
  end

  it "does not settle anything for a missing clip" do
    unrelated = due_market

    get market_path(id: 0)

    expect(response).to have_http_status(:not_found)
    expect(unrelated.reload).to be_open
  end
end
