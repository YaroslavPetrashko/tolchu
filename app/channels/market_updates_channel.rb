require "digest"

class MarketUpdatesChannel < ActionCable::Channel::Base
  def subscribed
    id = Integer(params[:market_id].to_s, exception: false)
    market = Market.find_by(id:) if id
    if market
      @market_id = market.id
      stream_from("market_updates:#{market.id}")
    else
      reject
    end
  end

  def sync
    market = Market.includes(:outcomes).find_by(id: @market_id)
    transmit(self.class.payload(market).merge(sync: true)) if market
  end

  def self.revision(market, phase: market.phase)
    pools = market.outcomes.sort_by(&:id).map { |outcome| [ outcome.id, outcome.pool ] }
    Digest::SHA256.hexdigest([ phase.to_s, market.locks_at.iso8601(6), market.total_pool, market.bets_count, pools ].to_json)
  end

  def self.payload(market)
    phase = market.phase.to_s
    { market_id: market.id, phase:, revision: revision(market, phase:) }
  end

  def self.broadcast(market_id)
    market = Market.includes(:outcomes).find_by(id: market_id)
    return unless market

    ActionCable.server.broadcast("market_updates:#{market.id}", payload(market))
  rescue StandardError => error
    Rails.error.report(error, handled: true, context: { market_id: })
  end
end
