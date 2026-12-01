require "rails_helper"

RSpec.describe Market, "clip URLs" do
  [
    "https://cdn.example.com/clip.mp4",
    "https://cdn.example.com/clip.mp4?token=a%2Fb&expires=123",
    "https://cdn.example.com:8443/clip.webm",
    "https://[2001:db8::1]/clip.mp4",
    "/test-clips/clip.mp4?clip=12",
    "/clips/a%20clip.mp4"
  ].each do |url|
    it "accepts #{url.inspect}" do
      expect(build(:market, video_url: url)).to be_valid
    end
  end

  [
    "http://cdn.example.com/clip.mp4",
    "//cdn.example.com/clip.mp4",
    "/\\cdn.example.com/clip.mp4",
    "https://cdn.example.com\\@other.example/clip.mp4",
    "https:///clip.mp4",
    "https://",
    "https://user:password@cdn.example.com/clip.mp4",
    "https://cdn.example.com:invalid/clip.mp4",
    "https://[invalid]/clip.mp4",
    "https://./clip.mp4",
    "https://bad..example/clip.mp4",
    "https://-bad.example/clip.mp4",
    "https://%65xample.com/clip.mp4",
    "https://cdn.example.com/a clip.mp4",
    "https://cdn.example.com/clip.mp4\n",
    "/clips/clip\u0000.mp4",
    "javascript:alert(1)",
    "ftp://cdn.example.com/clip.mp4",
    "not-a-url"
  ].each do |url|
    it "rejects #{url.inspect}" do
      market = build(:market, video_url: url)

      expect(market).not_to be_valid
      expect(market.errors[:video_url]).to include("must be an HTTPS link or a root-relative path to a video file")
    end
  end
end
