require "rails_helper"

RSpec.describe "Studio composer assistance" do
  let(:creator) { create(:user) }
  let(:clip) { { duration: 8.5, frames: [ { at: 1.2, image: "aGVsbG8=" } ] } }

  it "requires authentication for assistance and previews" do
    [ draft_studio_markets_path, review_studio_markets_path, preview_studio_markets_path ].each do |path|
      post path, params: {}
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in_as creator }

    it "returns a draft without publishing or uploading anything" do
      draft = { question: "Will it land?", outcomes: [ "Yes", "No" ], answer: 0, freeze_at: 1.2 }
      allow(Markets::Draft).to receive(:call).with(**clip).and_return(draft)

      expect { post draft_studio_markets_path, params: clip, as: :json }.not_to change(Market, :count)

      expect(response.parsed_body).to eq(draft.stringify_keys)
    end

    it "reviews the selected answer and freeze point" do
      allow(Markets::Draft).to receive(:review).with(**clip, outcomes: [ "Yes", "No" ], answer: "Yes", freeze_at: 3.0).and_return(freeze_at: 1.5)

      post review_studio_markets_path, params: clip.merge(outcomes: [ "Yes", "No" ], answer: "Yes", freeze_at: 3), as: :json

      expect(response.parsed_body).to eq("freeze_at" => 1.5)
    end

    it "leaves manual composition available when AI fails" do
      allow(Markets::Draft).to receive(:call).and_raise(Markets::Draft::Unavailable)
      allow(Markets::Draft).to receive(:review).and_raise(Markets::Draft::Unavailable)

      [ draft_studio_markets_path, review_studio_markets_path ].each do |path|
        post path, params: clip, as: :json
        expect(response).to have_http_status(:service_unavailable)
        expect(response.parsed_body.fetch("error")).to include("manually")
      end
    end

    it "renders the local feed player and disabled prediction pad without persisting state" do
      attributes = { question: "Will it land?", starts_at: 1, freeze_at: 2, betting_window_minutes: 60,
                     outcomes_attributes: { "0" => { label: "Yes" }, "1" => { label: "No" } } }
      counts = -> { [ Market.count, Outcome.count, ActiveStorage::Blob.count, LedgerEntry.count ] }

      expect { post preview_studio_markets_path, params: { market: attributes } }.not_to change(&counts)

      expect(response).to have_http_status(:ok)
      document = Nokogiri::HTML5(response.body)
      expect(document.at_css("article")[:"data-controller"]).to eq("clip")
      expect(document.at_css("article")[:"data-clip-freeze-at-value"]).to eq("2.0")
      expect(document.at_css("article")[:"data-clip-starts-at-value"]).to eq("1.0")
      expect(document.at_css(".clip-card__details .clip-card__question").text).to eq("Will it land?")
      expect(document.at_css("fieldset[disabled]")).to be_present
      expect(document.css("input[type=radio]").size).to eq(2)
      expect(document.css("form, turbo-cable-stream-source, [data-controller*=live-market]")).to be_empty
      expect(response.body).not_to include("sealed_winner")
    end

    it "rejects previews with an unsupported betting window or too few outcomes" do
      post preview_studio_markets_path, params: { market: { betting_window_minutes: 0, outcomes_attributes: [ { label: "Yes" }, { label: "No" } ] } }
      expect(response).to have_http_status(:unprocessable_entity)
      post preview_studio_markets_path, params: { market: { betting_window_minutes: 15, outcomes_attributes: [ { label: "Yes" } ] } }
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "publishes a duration entered in hours and minutes" do
      freeze_time do
        post studio_markets_path, params: { market: {
          question: "Will it land?", video_url: "https://example.com/custom-duration.mp4", freeze_at: 2,
          betting_hours: "1", betting_minutes: "7", sealed_answer: "0",
          outcomes_attributes: { "0" => { label: "Yes" }, "1" => { label: "No" } }
        } }

        expect(response).to redirect_to(studio_markets_path)
        expect(creator.created_markets.sole.locks_at).to eq(67.minutes.from_now)
      end
    end

    it "rejects malformed and out-of-range duration components" do
      [ [ "0", "0" ], [ "1.5", "0" ], [ "1", "60" ], [ "-1", "15" ], [ "72", "1" ] ].each do |hours, minutes|
        post preview_studio_markets_path, params: { market: {
          betting_hours: hours, betting_minutes: minutes,
          outcomes_attributes: [ { label: "Yes" }, { label: "No" } ]
        } }
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    it "persists the chosen start and betting window when publishing" do
      freeze_time do
        post studio_markets_path, params: { market: { question: "Will it land?", video_url: "https://cdn.example.com/trim.mp4",
          starts_at: 1.25, freeze_at: 3.5, betting_window_minutes: 60, sealed_answer: "0",
          outcomes_attributes: { "0" => { label: "Yes" }, "1" => { label: "No" } } } }

        expect(response).to redirect_to(studio_markets_path)
        expect(creator.created_markets.sole).to have_attributes(starts_at: 1.25, freeze_at: 3.5, locks_at: 60.minutes.from_now)
      end
    end

    it "rejects a published clip whose start follows its freeze point" do
      expect do
        post studio_markets_path, params: { market: { question: "Will it land?", video_url: "https://cdn.example.com/trim.mp4",
          starts_at: 4, freeze_at: 3, betting_window_minutes: 15, sealed_answer: "0",
          outcomes_attributes: { "0" => { label: "Yes" }, "1" => { label: "No" } } } }
      end.not_to change(Market, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("must be before the freeze point")
    end
  end
end
