require "rails_helper"

RSpec.describe "Publishing clip URLs" do
  let(:creator) { create(:user) }
  let(:attributes) do
    {
      question: "Will it land?", freeze_at: 1, betting_window_minutes: 15, sealed_answer: "0",
      outcomes_attributes: { "0" => { label: "Yes" }, "1" => { label: "No" } }
    }
  end

  before { sign_in_as creator }

  it "refuses another creator's clip without saving a market or outcomes" do
    original = create(:market)

    expect { post studio_markets_path, params: { market: attributes.merge(video_url: original.video_url) } }
      .not_to change { [ Market.count, Outcome.count ] }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Clip URL has already been published. Use a different clip")
    expect(response.body).to include(attributes[:question], original.video_url)
  end

  it "refuses browser authority tricks without creating a market or outcomes" do
    [ "http://cdn.example.com/clip.mp4", "//other.example/clip.mp4", "/\\other.example/clip.mp4" ].each do |url|
      expect { post studio_markets_path, params: { market: attributes.merge(video_url: url) } }
        .not_to change { [ Market.count, Outcome.count ] }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Clip URL must be an HTTPS link or a root-relative path to a video file")
    end
  end

  it "keeps signed HTTPS queries and local clip paths intact" do
    [ "https://cdn.example.com/clip.mp4?signature=a%2Fb&expires=123", "/test-clips/clip.mp4?clip=8" ].each do |url|
      expect { post studio_markets_path, params: { market: attributes.merge(video_url: url) } }
        .to change(creator.created_markets, :count).by(1)

      expect(response).to redirect_to(studio_markets_path)
      expect(creator.created_markets.order(:id).last.video_url).to eq(url)
    end
  end
end
