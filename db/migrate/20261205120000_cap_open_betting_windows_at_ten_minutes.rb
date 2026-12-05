# No betting window runs longer than ten minutes any more. Markets that were already open with
# a later deadline now close ten minutes after this runs; everything else is left alone.
class CapOpenBettingWindowsAtTenMinutes < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE markets SET locks_at = NOW() + INTERVAL '10 minutes', updated_at = NOW()
      WHERE status = 'open' AND locks_at > NOW() + INTERVAL '10 minutes'
    SQL
  end

  def down
    # The earlier deadlines are not recorded, so there is nothing to restore.
  end
end
