class BackfillReliableDeliveryHistory < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    loop do
      changed = connection.update(<<~SQL)
        WITH batch AS (
          SELECT id FROM deliveries
          WHERE engine_version = 5 AND status = 'failed' AND first_terminal_failure_at IS NULL
          ORDER BY id LIMIT 1000 FOR UPDATE
        )
        UPDATE deliveries
        SET first_terminal_failure_at = COALESCE(attempt.completed_at, deliveries.updated_at),
            last_terminal_failed_at = COALESCE(attempt.completed_at, deliveries.updated_at),
            failure_generation = 1,
            last_failure_reason = CASE WHEN attempt.error_category = 'interrupted' THEN 'outcome_unknown' ELSE 'permanent_failure' END,
            unresolved_send_attempt_id = CASE
              WHEN attempt.error_category = 'interrupted' AND attempt.transport_closed_at IS NULL THEN attempt.id
            END
        FROM batch LEFT JOIN LATERAL (
          SELECT id, completed_at, error_category, transport_closed_at
          FROM delivery_attempts WHERE delivery_id = batch.id ORDER BY attempt_number DESC LIMIT 1
        ) attempt ON true
        WHERE deliveries.id = batch.id
      SQL
      break if changed.zero?
    end
  end

  def down
    # The original timestamps and attempts are untouched. The expanded schema can
    # keep the derived evidence until the preceding migrations remove its columns.
  end
end
