# A locked clip should show its result without anyone stepping in. Every market posted from Studio
# carries a sealed answer and settles itself; the one demo market seeded without one ("Does #67
# finish at the rim?", answer: Scores) gets its answer sealed here, so the next page load settles it.
class SealTheDemoMarketWaitingOnAResult < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE outcomes SET sealed_winner = TRUE, updated_at = NOW()
      WHERE label = 'Scores'
        AND market_id IN (SELECT id FROM markets WHERE question = 'Does #67 finish at the rim?' AND status IN ('open', 'locked'))
        AND NOT EXISTS (SELECT 1 FROM outcomes sealed WHERE sealed.market_id = outcomes.market_id AND sealed.sealed_winner)
    SQL
  end

  def down
    # A market that settled on this answer has already paid out, so the seal stays.
  end
end
