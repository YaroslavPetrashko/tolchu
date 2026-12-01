require "rails_helper"

RSpec.describe "Bet responses after a concurrent settlement" do
  let(:fan) { create(:user, balance: 1_000) }
  let(:market) { create(:market, sealed_answer_label: "Lands it") }
  let(:pick) { outcome(market, "Lands it") }
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    place_bet(user: create(:user), market:, outcome: "Bails", stake: 50)
    sign_in_as fan
  end

  %i[create update].each do |action|
    context "after #{action}" do
      %i[resolved cancelled].each do |terminal|
        it "renders the #{terminal} prediction when settlement finishes before the response" do
          existing = place_bet(user: fan, market:, outcome: "Lands it", stake: 20) if action == :update
          service = action == :create ? Betting::PlaceBet : Betting::ChangeBet
          allow(service).to receive(:call).and_wrap_original do |original, **arguments|
            result = original.call(**arguments)
            expect(result).to be_success
            fresh_market = Market.find(market.id)
            if terminal == :resolved
              expect(Markets::Lock.call(market: fresh_market)).to be_success
              expect(Markets::Resolve.call(market: fresh_market, winning_outcome_id: pick.id)).to be_success
            else
              expect(Markets::Cancel.call(market: fresh_market)).to be_success
            end
            expect(result.value).to be_pending
            result
          end

          parameters = { outcome_id: pick.id, stake: 50, context: "feed" }
          if action == :create
            post market_bets_path(market), params: parameters, headers:
          else
            patch market_bet_path(market, existing), params: parameters, headers:
          end

          expect(response).to have_http_status(:ok)
          status, payout, balance = terminal == :resolved ? [ "won", 95, 1_045 ] : [ "refunded", 50, 1_000 ]
          fragment = Nokogiri::HTML5.fragment(response.body)
          card = fragment.at_css("turbo-stream[target='market_#{market.id}'] article")
          expect(card["class"].split).to include("clip-card--#{terminal}", "clip-card--#{status}")
          expect(card["class"].split).not_to include("clip-card--pending")
          expect(card.at_css(".bet-pill--#{status} .bet-pill__pick").text).to eq("Lands it")
          expect(card["data-live-market-bet-value"]).to end_with(":#{status}:#{payout}")
          expect(card.css("form.bet-pad--live")).to be_empty
          expect(fan.bets.find_by!(market:)).to have_attributes(status:, payout:, stake: 50)
          wallet = fragment.at_css("turbo-stream[target='wallet-balance'] #wallet-balance")
          expect(wallet["data-wallet-balance-amount-value"]).to eq(balance.to_s)
          expect(wallet["data-wallet-balance-revision-value"]).to eq(fan.ledger_entries.maximum(:id).to_s)
          expect(fan.reload.balance).to eq(balance)
        end
      end
    end
  end
end
