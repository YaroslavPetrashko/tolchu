require "rails_helper"

RSpec.describe Market do
  describe "validations" do
    subject { build(:market) }

    it { is_expected.to belong_to(:creator).class_name("User") }
    it { is_expected.to belong_to(:winning_outcome).class_name("Outcome").optional }
    it { is_expected.to have_many(:outcomes).dependent(:destroy) }
    it { is_expected.to have_many(:bets) }
    it { is_expected.to validate_presence_of(:question) }
    it { is_expected.to validate_length_of(:question).is_at_most(140) }
    it { is_expected.to validate_length_of(:description).is_at_most(500) }
    it { is_expected.to validate_presence_of(:video_url) }
    it { is_expected.to validate_numericality_of(:freeze_at).is_greater_than_or_equal_to(0).is_less_than(600) }
    it { is_expected.to validate_numericality_of(:starts_at).is_greater_than_or_equal_to(0).is_less_than(600) }

    it "keeps the selected clip start before a positive freeze point" do
      expect(build(:market, starts_at: 2, freeze_at: 4)).to be_valid
      expect(build(:market, starts_at: 4, freeze_at: 4)).not_to be_valid
      expect(build(:market, starts_at: 4, freeze_at: 0)).to be_valid
      market = build(:market, starts_at: 5, freeze_at: 4)
      expect(market).not_to be_valid
      expect(market.errors[:starts_at]).to include("must be before the freeze point")
    end

    it "accepts HTTPS links and root-relative paths for the clip" do
      expect(build(:market, video_url: "https://cdn.example.com/a.mp4")).to be_valid
      expect(build(:market, video_url: "/clips/a.mp4")).to be_valid
    end

    it "rejects clip links that aren't web URLs" do
      %w[javascript:alert(1) ftp://example.com/a.mp4 not-a-url].each do |url|
        market = build(:market, video_url: url)
        expect(market).not_to be_valid
        expect(market.errors.full_messages).to include("Clip URL must be an HTTPS link or a root-relative path to a video file")
      end
    end

    it "requires between two and four outcomes" do
      expect(build(:market, outcome_labels: [ "Only one" ])).not_to be_valid
      expect(build(:market, outcome_labels: %w[A B C D])).to be_valid
      too_many = build(:market, outcome_labels: %w[A B C D E])
      expect(too_many).not_to be_valid
      expect(too_many.errors.full_messages).to include("Outcomes must have between 2 and 4 options (you have 5)")
    end

    it "requires outcome labels to be different, ignoring case" do
      market = build(:market, outcome_labels: [ "Yes", "yes " ])
      expect(market).not_to be_valid
      expect(market.errors.full_messages).to include("Outcomes must all be different")
    end

    it "requires the betting deadline to be in the future when created" do
      market = build(:market, locks_at: 1.minute.ago)
      expect(market).not_to be_valid
      expect(market.errors.full_messages).to include("Betting deadline must be in the future")
    end

    it "accepts custom betting windows between one and ten minutes" do
      expect(build(:market, betting_window_minutes: 7)).to be_valid
      expect(build(:market, betting_window_minutes: 10)).to be_valid
      expect(build(:market, betting_window_minutes: 0)).not_to be_valid
      market = build(:market, betting_window_minutes: 11)
      expect(market).not_to be_valid
      expect(market.errors.full_messages).to include("Betting window must be between 1 and 10 minutes")
    end

    it "rejects a deadline more than ten minutes away, however it is set" do
      expect(build(:market, locks_at: 10.minutes.from_now)).to be_valid
      market = build(:market, locks_at: 11.minutes.from_now)
      expect(market).not_to be_valid
      expect(market.errors.full_messages).to include("Betting deadline can't be more than 10 minutes away")
    end

    it "only accepts known statuses" do
      expect(build(:market, status: "paused")).not_to be_valid
    end
  end

  describe "#practice_for?" do
    let(:market) { create(:market, :locked) }
    let(:fan) { create(:user) }

    it "opens practice on a locked or resolved market to guests and fans with no bet, but not to the creator" do
      [ {}, { status: "resolved", winning_outcome_id: market.outcomes.first.id } ].each do |change|
        market.update_columns(change) if change.any?

        expect(market.practice_for?(nil, nil)).to be(true)
        expect(market.practice_for?(fan, nil)).to be(true)
        expect(market.practice_for?(fan, build(:bet, user: fan, market:))).to be(false)
        expect(market.practice_for?(market.creator, nil)).to be(false)
      end
    end

    it "stays closed while real betting is open and opens when the deadline passes" do
      open_market = create(:market)

      expect(open_market.practice_for?(fan, nil)).to be(false)
      expect(open_market.practice_for?(fan, nil, open_market.locks_at + 1.second)).to be(true)
    end

    it "stays closed on a cancelled market" do
      market.update_columns(status: "cancelled")
      expect(market.practice_for?(fan, nil)).to be(false)
    end
  end

  describe "creating from the studio form" do
    let(:creator) { create(:user) }

    it "turns the betting window into a lock time" do
      freeze_time do
        market = creator.created_markets.create!(
          question: "Will it land?", video_url: "https://cdn.example.com/a.mp4", betting_window_minutes: 10,
          outcomes_attributes: [ { label: "Yes" }, { label: "No" } ]
        )
        expect(market.locks_at).to eq(10.minutes.from_now)
      end
    end

    it "ignores blank outcome fields and numbers the rest in order" do
      market = creator.created_markets.create!(
        question: "Will it land?", video_url: "https://cdn.example.com/a.mp4", betting_window_minutes: 10,
        outcomes_attributes: [ { label: "Yes" }, { label: "" }, { label: "No" }, { label: " " } ]
      )
      expect(market.outcomes.map { |o| [ o.label, o.position ] }).to eq([ [ "Yes", 0 ], [ "No", 1 ] ])
    end
  end

  describe "lifecycle predicates" do
    let(:market) { create(:market, locks_at: 10.minutes.from_now) }

    it "accepts bets while open and before the deadline" do
      expect(market.accepting_bets?).to be(true)
      expect(market.awaiting_result?).to be(false)
      expect(market.phase).to eq(:open)
    end

    it "stops accepting bets the instant the deadline passes, even before the status is updated" do
      expect(market.accepting_bets?(market.locks_at - 0.001)).to be(true)
      expect(market.accepting_bets?(market.locks_at)).to be(false)

      travel_to(market.locks_at + 1.second) do
        expect(market).to be_open
        expect(market.accepting_bets?).to be(false)
        expect(market.awaiting_result?).to be(true)
        expect(market.phase).to eq(:locked)
      end
    end

    it "reports locked, resolved, and cancelled phases" do
      market.update_columns(status: "locked")
      expect(market.phase).to eq(:locked)
      market.update_columns(status: "resolved")
      expect(market.phase).to eq(:resolved)
      expect(market).to be_settled
      market.update_columns(status: "cancelled")
      expect(market.phase).to eq(:cancelled)
      expect(market.awaiting_result?).to be(false)
    end
  end

  describe "scopes" do
    let!(:open_market) { create(:market, locks_at: 5.minutes.from_now) }
    let!(:expired_market) { create(:market, :expired) }
    let!(:locked_market) { create(:market, :locked) }

    it ".accepting_bets returns open markets before their deadline" do
      expect(described_class.accepting_bets).to contain_exactly(open_market)
    end

    it ".awaiting_result returns locked markets and open markets past their deadline" do
      expect(described_class.awaiting_result).to contain_exactly(expired_market, locked_market)
    end
  end

  describe "pool helpers" do
    let(:market) { create(:market) }

    before do
      place_bet(user: create(:user), market:, outcome: "Lands it", stake: 75)
      place_bet(user: create(:user), market:, outcome: "Bails", stake: 25)
      market.reload
    end

    it "computes the contest score from the outcome pools" do
      expect(market.contest_score).to eq(Rational(1, 2))
    end

    it "projects the payout multiple for an outcome" do
      expect(market.projected_multiplier(outcome(market, "Bails"))).to eq(Rational(95, 25))
      expect(market.projected_multiplier(outcome(market, "Lands it"), stake: 25)).to eq(Rational(119, 100))
    end
  end
end
