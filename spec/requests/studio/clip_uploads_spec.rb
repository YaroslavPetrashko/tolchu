require "rails_helper"

RSpec.describe "Publishing uploaded clips" do
  let(:creator) { create(:user) }
  let(:attributes) do
    {
      question: "Will it land?", freeze_at: 1.2, betting_window_minutes: 10, sealed_answer: "0",
      outcomes_attributes: { "0" => { label: "Yes" }, "1" => { label: "No" } }
    }
  end

  before { sign_in_as creator }

  def video_upload
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clip.mp4"), "video/mp4")
  end

  it "stores the video and publishes a playable URL" do
    expect { post studio_markets_path, params: { market: attributes.merge(clip: video_upload) } }
      .to change(Market, :count).by(1)

    market = creator.created_markets.last
    expect(market.clip).to be_attached
    expect(market.clip.download).to eq(File.binread(Rails.root.join("spec/fixtures/files/clip.mp4")))
    expect(market.freeze_at).to eq(1.2)
    expect(market.video_url).to start_with("/rails/active_storage/blobs/redirect/")
    get market.video_url
    expect(response).to have_http_status(:redirect)
    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to eq(market.clip.download)
  end

  it "keeps the uploaded video when another field fails validation" do
    post studio_markets_path, params: { market: attributes.merge(question: "", clip: video_upload) }
    expect(response).to have_http_status(:unprocessable_entity)
    token = Nokogiri::HTML5(response.body).at_css("input[name='market[clip_signed_id]']")["value"]
    expect(token).to be_present

    expect { post studio_markets_path, params: { market: attributes.merge(clip_signed_id: token) } }
      .to change(Market, :count).by(1)
    expect(creator.created_markets.last.clip).to be_attached
  end

  it "rejects non-video contents and invalid upload references" do
    post studio_markets_path, params: { market: attributes.merge(clip: Rack::Test::UploadedFile.new(StringIO.new("not a video"), "text/plain", original_filename: "clip.txt")) }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("must be an MP4, WebM or MOV video")

    post studio_markets_path, params: { market: attributes.merge(clip_signed_id: "invalid") }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Choose the video again")
    expect(creator.created_markets).to be_empty
  end
end
