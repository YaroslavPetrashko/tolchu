require "rails_helper"

RSpec.describe Markets::SettleSealed do
  def expired_market(**attributes)
    create(:market, :expired, sealed_answer_label: "Lands it", **attributes)
  end

  it "settles at most ten due markets by default" do
    markets = create_list(:market, 11, :expired, sealed_answer_label: "Lands it")

    expect(described_class.call.value).to eq(10)
    expect(markets.count { |market| market.reload.resolved? }).to eq(10)
    expect(markets.last.reload).to be_open
  end

  it "settles the oldest deadline first, with the id breaking ties" do
    newer = expired_market
    older = expired_market
    older.update_columns(locks_at: 2.minutes.ago)
    tied = expired_market
    tied.update_columns(locks_at: older.locks_at)

    expect(described_class.call(limit: 1).value).to eq(1)
    expect(older.reload).to be_resolved
    expect(newer.reload).to be_open
    expect(tied.reload).to be_open
  end

  [ nil, 0, -1, 1.5, "10" ].each do |limit|
    it "rejects an unbounded or invalid limit #{limit.inspect}" do
      expect { described_class.call(limit:) }.to raise_error(ArgumentError, "limit must be a positive integer")
    end
  end

  it "collects failed ids while paying healthy markets" do
    broken = expired_market
    healthy = expired_market
    failed_ids = []
    allow(Markets::Resolve).to receive(:call).and_call_original
    allow(Markets::Resolve).to receive(:call).with(hash_including(market: broken))
                                             .and_raise(ActiveRecord::RecordInvalid)

    expect(described_class.call(failed_ids:).value).to eq(1)
    expect(failed_ids).to eq([ broken.id ])
    expect(healthy.reload).to be_resolved
    expect(broken.reload).to be_open
  end

  it "collects rejected settlements instead of silently treating them as success" do
    broken = expired_market
    failed_ids = []
    allow(Markets::Resolve).to receive(:call)
      .and_return(ApplicationService::Result.new(value: nil, error: "Cannot settle"))

    expect(described_class.call(failed_ids:).value).to eq(0)
    expect(failed_ids).to eq([ broken.id ])
  end

  it "does not report another worker's completed settlement as a failure" do
    market = expired_market
    failed_ids = []
    allow(Markets::Resolve).to receive(:call).and_wrap_original do |original, **arguments|
      original.call(**arguments)
      ApplicationService::Result.new(value: nil, error: "This market has already been settled")
    end

    expect(described_class.call(failed_ids:).value).to eq(0)
    expect(failed_ids).to be_empty
    expect(market.reload).to be_resolved
  end
end
