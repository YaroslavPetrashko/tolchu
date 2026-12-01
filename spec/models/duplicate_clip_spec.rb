require "rails_helper"

RSpec.describe Market, "duplicate clip publishing" do
  let!(:original) { create(:market) }

  it "rejects reuse by the original creator and another creator" do
    [ original.creator, create(:user) ].each do |creator|
      duplicate = build(:market, creator:, video_url: original.video_url)

      expect(duplicate.save).to be(false)
      expect(duplicate.errors[:video_url]).to include("has already been published. Use a different clip")
    end
    expect(Market.where(video_url: original.video_url).count).to eq(1)
  end

  it "does not free the URL when the original is cancelled or resolved" do
    %w[cancelled resolved].each do |status|
      original.update_columns(status:)

      expect(build(:market, video_url: original.video_url)).not_to be_valid
    end
  end

  it "allows a different URL but rejects changing an existing market to a used URL" do
    other = create(:market)
    other.video_url = original.video_url

    expect(other.save).to be(false)
    expect(other.reload.video_url).not_to eq(original.video_url)
  end

  it "preserves old duplicate records and their ability to settle" do
    legacy = create(:market, :legacy_duplicate, video_url: original.video_url)

    expect(Markets::Lock.call(market: legacy)).to be_success
    expect(Markets::Resolve.call(market: legacy, winning_outcome_id: legacy.outcomes.first.id)).to be_success
    expect(original.reload).to be_open
  end

  context "with simultaneous publishers", :concurrency do
    it "rechecks a prevalidated URL after another connection publishes it" do
      candidate = build(:market)
      creator = create(:user)

      Market.cache do
        expect(candidate).to be_valid
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            create(:market, creator:, video_url: candidate.video_url)
          end
        end.value

        expect(candidate.save).to be(false)
      end
    end

    it "lets only one creator publish the URL" do
      creators = create_list(:user, 2)
      url = "https://cdn.example.com/simultaneous.mp4"

      results = in_parallel(2) do |index|
        market = build(:market, creator: creators[index], video_url: url)
        [ market.save, market.errors[:video_url] ]
      end

      expect(results.count { |saved, _| saved }).to eq(1)
      expect(results.find { |saved, _| !saved }.last).to include("has already been published. Use a different clip")
      expect(Market.where(video_url: url).count).to eq(1)
    end
  end
end
