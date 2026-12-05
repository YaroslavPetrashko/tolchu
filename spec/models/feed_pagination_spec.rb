require "rails_helper"

RSpec.describe MarketFeed, "pagination" do
  def all_pages(**options)
    pages = []
    cursor = nil
    loop do
      page = described_class.new(**options, cursor:)
      pages << page.markets
      cursor = page.next_cursor
      break unless cursor
      raise "Pagination did not finish" if pages.size > 10
    end
    pages
  end

  it "continues through phase boundaries and tied deadlines without repeating clips" do
    freeze_time do
      open_markets = create_list(:market, 15, locks_at: 10.minutes.from_now)
      locked = create_list(:market, 4, :locked)
      resolved = create_list(:market, 4, :locked)
      resolved.each { |market| market.update_columns(status: "resolved", resolved_at: 2.minutes.ago) }

      pages = all_pages

      expect(pages.map(&:size)).to eq([ 12, 11 ])
      expect(pages.flatten).to eq(open_markets + locked.reverse + resolved.reverse)
      expect(pages.flatten.map(&:video_url).uniq.size).to eq(23)
    end
  end

  it "loads at most one page and one lookahead market from the database" do
    create_list(:market, 30)
    loaded = 0
    count = ->(*, payload) { loaded += payload[:record_count] if payload[:class_name] == "Market" }

    ActiveSupport::Notifications.subscribed(count, "instantiation.active_record") do
      expect(described_class.new.markets.size).to eq(12)
    end

    expect(loaded).to eq(13)
  end

  it "deduplicates in SQL before applying the page limit" do
    duplicate = create(:market)
    create_list(:market, 20, :legacy_duplicate, video_url: duplicate.video_url)
    others = create_list(:market, 13)

    pages = all_pages

    expect(pages.map(&:size)).to eq([ 12, 2 ])
    expect(pages.flatten).to eq([ duplicate, *others ])
  end

  it "counts a focused historical clip within the page and excludes its URL from every continuation" do
    current = create(:market)
    historical = create(:market, :legacy_duplicate, video_url: current.video_url)
    historical.update_columns(status: "cancelled")
    others = create_list(:market, 13)

    pages = all_pages(focus_id: historical.id)

    expect(pages.map(&:size)).to eq([ 12, 2 ])
    expect(pages.flatten).to eq([ historical, *others ])
  end

  it "preserves the recent-result cap while continuing open markets" do
    open_markets = create_list(:market, 13)
    results = create_list(:market, 14, :locked)
    results.each { |market| market.update_columns(status: "resolved", resolved_at: 2.minutes.ago) }

    expect(all_pages.flatten).to eq(open_markets + results.reverse.first(12))
  end

  it "rejects tampered, expired, malformed, and oversized cursors" do
    create_list(:market, 13)
    token = described_class.new.next_cursor
    verifier = Rails.application.message_verifier("market-feed")
    invalid_shape = verifier.generate({ "time" => "invalid" }, purpose: "pagination")
    [ "#{token}x", invalid_shape, "x" * 2_049, [ token ] ].each do |invalid|
      expect { described_class.new(cursor: invalid) }.to raise_error(MarketFeed::InvalidCursor)
    end
    travel 61.minutes
    expect { described_class.new(cursor: token) }.to raise_error(MarketFeed::InvalidCursor)
  end

  it "keeps a continuation's deadline snapshot and does not include newly posted markets" do
    create_list(:market, 13)
    first = described_class.new
    cursor = first.next_cursor
    travel 1.minute
    newer = create(:market)
    continuation = described_class.new(cursor:)

    expect(continuation.now).to be_within(0.000001).of(first.now)
    expect(continuation.markets).not_to include(newer)
    expect(continuation.markets.size).to eq(1)
  end
end
