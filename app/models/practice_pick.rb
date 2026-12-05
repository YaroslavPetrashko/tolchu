# A free prediction on a clip whose result is already in. Nothing is saved and no credits move:
# it only says whether the pick matched the result and what that stake would have paid.
class PracticePick
  attr_reader :market, :outcome, :stake

  def self.find(market:, outcome_id:, stake: nil)
    return unless market.resolved?

    outcome = market.outcomes.find { |candidate| candidate.id.to_s == outcome_id.to_s } or return
    amount = Integer(stake.to_s, exception: false) || Bet::DEFAULT_STAKE
    new(market:, outcome:, stake: amount.clamp(Bet::MIN_STAKE, Bet::MAX_STAKE))
  end

  def initialize(market:, outcome:, stake:)
    @market = market
    @outcome = outcome
    @stake = stake
  end

  def won?
    outcome.winner?
  end

  def status
    won? ? "won" : "lost"
  end

  def net
    won? ? (market.projected_multiplier(outcome, stake:) * stake).floor - stake : -stake
  end

  def message
    "#{won? ? 'Called it' : 'Missed it'}. Practice round: no credits won or lost."
  end

  def to_params
    { practice: outcome.id, practice_stake: stake }
  end
end
