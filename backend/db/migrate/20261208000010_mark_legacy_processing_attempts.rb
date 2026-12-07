class MarkLegacyProcessingAttempts < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE delivery_attempts AS attempts
      SET send_authorized_at = attempts.started_at
      FROM deliveries
      WHERE deliveries.current_attempt_id = attempts.id
        AND deliveries.status = 'processing'
        AND attempts.completed_at IS NULL
        AND attempts.send_authorized_at IS NULL
    SQL
  end

  def down
    # Clearing these markers could let a worker resend an uncertain delivery.
    raise ActiveRecord::IrreversibleMigration, "Legacy send ownership cannot be safely restored"
  end
end
