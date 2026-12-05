require "rails_helper"

RSpec.describe "Demo seeds" do
  it "opens the second clip in the feed on the full ten-minute timer, with nothing longer" do
    freeze_time(with_usec: true) do
      expect { load Rails.root.join("db/seeds.rb") }.to output(/Seeded/).to_stdout

      live = MarketFeed.new.markets.select { |market| market.accepting_bets? }
      expect(live.first(2).map(&:question)).to eq([ "Does the corgi catch the ball?", "Will #67's pull-up jumper drop?" ])
      expect(live.first.locks_at).to be_within(1.second).of(5.minutes.from_now)
      expect(live.second.locks_at).to be_within(1.second).of(10.minutes.from_now)
      expect(Market.maximum(:locks_at)).to be <= 10.minutes.from_now + 1.second
      expect(Market.pluck(:question)).not_to include("Will he stick the standing backflip?", "Does he land the board flip?",
                                                     "Keepy-uppy: what happens to the ball?")
      # The early-locked clip carries its sealed answer, so the next page load settles it.
      expect(Markets::SettleSealed.call.value).to eq(1)
      expect(Market.find_by!(question: "Does #67 finish at the rim?")).to have_attributes(status: "resolved")
      expect(Market.where(status: %w[open locked]).where.not(id: live.map(&:id))).to be_empty
    end
  end
end
