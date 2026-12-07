require_relative "20261208000012_add_current_attempt_ownership_constraint"

class ValidateCurrentAttemptOwnershipConstraint < ActiveRecord::Migration[8.1]
  def up
    invalid = select_value(<<~SQL)
      SELECT EXISTS (
        SELECT 1 FROM deliveries
        LEFT JOIN delivery_attempts ON delivery_attempts.id = deliveries.current_attempt_id
          AND delivery_attempts.delivery_id = deliveries.id
        WHERE deliveries.current_attempt_id IS NOT NULL AND delivery_attempts.id IS NULL
      )
    SQL
    raise "Current attempt ownership audit failed. Repair invalid delivery pointers before migration." if invalid

    execute "ALTER TABLE deliveries VALIDATE CONSTRAINT deliveries_current_attempt_ownership_fk"
  end

  def down
    migration = AddCurrentAttemptOwnershipConstraint.new
    migration.down
    migration.up
  end
end
