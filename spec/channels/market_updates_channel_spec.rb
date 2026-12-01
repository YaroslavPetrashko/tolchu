require "rails_helper"

RSpec.describe MarketUpdatesChannel, type: :channel do
  it "lets a guest subscribe to a public market" do
    market = create(:market)
    stub_connection current_user: nil

    subscribe market_id: market.id

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from("market_updates:#{market.id}")
  end

  it "rejects unknown or malformed market identifiers" do
    stub_connection current_user: nil
    subscribe market_id: "not-an-id"

    expect(subscription).to be_rejected
  end

  it "synchronizes only public state after subscription confirmation" do
    market = create(:market, sealed_answer_label: "Lands it")
    stub_connection current_user: nil
    subscribe market_id: market.id

    perform :sync

    expect(transmissions.last).to eq("market_id" => market.id, "phase" => "open", "revision" => described_class.revision(market), "sync" => true)
  end
end
