# A free prediction on a clip whose betting has closed. Nothing is saved and no credits move.
# Once the result is in it says whether the pick matched and what that stake would have paid;
# until then the pick is pending.
class PracticePick
  attr_reader :market, :outcome, :stake

  def self.find(market:, outcome_id:, stake: nil)
    return unless market.resolved? || market.awaiting_result?

    outcome = market.outcomes.find { |candidate| candidate.id.to_s == outcome_id.to_s } or return
    amount = Integer(stake.to_s, exception: false) || Bet::DEFAULT_STAKE
    new(market:, outcome:, stake: amount.clamp(Bet::MIN_STAKE, Bet::MAX_STAKE))
  end

  def initialize(market:, outcome:, stake:)
    @market = market
    @outcome = outcome
    @stake = stake
  end

  def pending?
    !market.resolved?
  end

  def won?
    !pending? && outcome.winner?
  end

  def status
    return "pending" if pending?

    won? ? "won" : "lost"
  end

  def verdict
    { "pending" => "Pending", "won" => "Called it", "lost" => "Missed" }.fetch(status)
  end

  def net
    return if pending?

    won? ? (market.projected_multiplier(outcome, stake:) * stake).floor - stake : -stake
  end

  def message
    return "Practice pick in. The result isn't out yet, and no credits are at stake." if pending?

    "#{won? ? 'Called it' : 'Missed it'}. Practice round: no credits won or lost."
  end

  def to_params
    { practice: outcome.id, practice_stake: stake }
  end
end
