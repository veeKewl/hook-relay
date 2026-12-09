class ExpandReliableDeliveryState < ActiveRecord::Migration[8.1]
  def up
    change_table :applications, bulk: true do |t|
      t.boolean :retries_enabled, default: true, null: false
      t.integer :max_attempts, default: 5, null: false
      t.integer :initial_delay_seconds, default: 30, null: false
      t.integer :max_delay_seconds, default: 1800, null: false
    end
    change_table :webhook_endpoints, bulk: true do |t|
      t.boolean :retries_enabled
      t.integer :max_attempts
      t.integer :initial_delay_seconds
      t.integer :max_delay_seconds
      t.bigint :destination_revision, default: 0, null: false
    end
    change_table :deliveries, bulk: true do |t|
      t.integer :engine_version, default: 5, null: false
      t.bigint :original_destination_revision
      t.datetime :first_terminal_failure_at
      t.jsonb :policy_snapshot
      t.string :work_kind
      t.bigint :work_generation, default: 0, null: false
      t.datetime :work_due_at
      t.integer :automatic_attempts_count, default: 0, null: false
      t.boolean :interruption_recovery_used, default: false, null: false
      t.datetime :processing_expires_at
      t.datetime :recovery_eligible_at
      t.bigint :failure_generation, default: 0, null: false
      t.datetime :last_terminal_failed_at
      t.string :last_failure_reason
      t.uuid :unresolved_send_attempt_id
    end
    change_table :delivery_attempts, bulk: true do |t|
      t.string :origin
      t.boolean :interruption_recovery, default: false, null: false
      t.datetime :observed_at
      t.datetime :scheduled_retry_at
    end

    remove_check_constraint :deliveries, name: :deliveries_valid_status
    remove_check_constraint :deliveries, name: :deliveries_valid_attempt_count
    add_check_constraint :deliveries, "status IN ('pending', 'processing', 'scheduled', 'delivered', 'failed')",
      name: :deliveries_valid_status, validate: false
    add_check_constraint :deliveries, "attempts_count >= 0 AND automatic_attempts_count BETWEEN 0 AND 10 AND " \
      "automatic_attempts_count <= attempts_count",
      name: :deliveries_valid_attempt_count, validate: false

    range = "max_attempts BETWEEN 1 AND 10 AND initial_delay_seconds >= 1 AND max_delay_seconds BETWEEN " \
      "initial_delay_seconds AND 86400"
    add_check_constraint :applications, range, name: :applications_retry_policy, validate: false
    add_check_constraint :webhook_endpoints, <<~SQL.squish, name: :webhook_endpoints_retry_policy, validate: false
      destination_revision >= 0 AND (
        num_nonnulls(retries_enabled, max_attempts, initial_delay_seconds, max_delay_seconds) = 0 OR
        (num_nonnulls(retries_enabled, max_attempts, initial_delay_seconds, max_delay_seconds) = 4 AND #{range})
      )
    SQL
    add_check_constraint :deliveries, <<~SQL.squish, name: :deliveries_retry_snapshot, validate: false
      (engine_version = 5 AND policy_snapshot IS NULL AND original_destination_revision IS NULL) OR
      (engine_version = 6 AND original_destination_revision IS NOT NULL AND original_destination_revision >= 0
        AND COALESCE((
          CASE WHEN jsonb_typeof(policy_snapshot) = 'object'
            AND jsonb_typeof(policy_snapshot->'enabled') = 'boolean'
            AND jsonb_typeof(policy_snapshot->'max_attempts') = 'number'
            AND jsonb_typeof(policy_snapshot->'initial_delay_seconds') = 'number'
            AND jsonb_typeof(policy_snapshot->'max_delay_seconds') = 'number'
          THEN (policy_snapshot->>'max_attempts')::numeric BETWEEN 1 AND 10
            AND (policy_snapshot->>'initial_delay_seconds')::numeric >= 1
            AND (policy_snapshot->>'max_delay_seconds')::numeric BETWEEN (policy_snapshot->>'initial_delay_seconds')::numeric AND 86400
            AND mod((policy_snapshot->>'max_attempts')::numeric, 1) = 0
            AND mod((policy_snapshot->>'initial_delay_seconds')::numeric, 1) = 0
            AND mod((policy_snapshot->>'max_delay_seconds')::numeric, 1) = 0
          ELSE false END), false))
    SQL
    add_check_constraint :deliveries, <<~SQL.squish, name: :deliveries_work_kind, validate: false
      work_generation >= 0 AND failure_generation >= 0 AND
      (work_kind IS NULL OR work_kind IN ('initial', 'automatic_retry', 'interruption_recovery', 'manual_replay'))
    SQL
    add_check_constraint :delivery_attempts, <<~SQL.squish, name: :delivery_attempts_reliable_origin, validate: false
      attempt_number > 0 AND (origin IS NULL OR origin IN ('initial', 'automatic_retry', 'manual_replay'))
      AND (NOT interruption_recovery OR origin IS NOT DISTINCT FROM 'automatic_retry')
    SQL
    add_foreign_key :deliveries, :delivery_attempts, column: [ :id, :unresolved_send_attempt_id ],
      primary_key: [ :delivery_id, :id ], name: :deliveries_unresolved_send_ownership_fk, validate: false
  end

  def down
    if select_value("SELECT EXISTS (SELECT 1 FROM deliveries WHERE engine_version = 6 OR attempts_count > 2 OR " \
      "status = 'scheduled')")
      raise ActiveRecord::IrreversibleMigration, "Phase 6 delivery history cannot be represented by the Phase 5 schema"
    end

    remove_foreign_key :deliveries, name: :deliveries_unresolved_send_ownership_fk
    remove_check_constraint :delivery_attempts, name: :delivery_attempts_reliable_origin
    remove_check_constraint :deliveries, name: :deliveries_retry_snapshot
    remove_check_constraint :deliveries, name: :deliveries_work_kind
    remove_check_constraint :deliveries, name: :deliveries_valid_attempt_count
    remove_check_constraint :deliveries, name: :deliveries_valid_status
    add_check_constraint :deliveries, "status IN ('pending', 'processing', 'delivered', 'failed')",
      name: :deliveries_valid_status
    add_check_constraint :deliveries, "attempts_count BETWEEN 0 AND 2", name: :deliveries_valid_attempt_count
    remove_check_constraint :webhook_endpoints, name: :webhook_endpoints_retry_policy
    remove_check_constraint :applications, name: :applications_retry_policy
    remove_columns :delivery_attempts, :origin, :interruption_recovery, :observed_at, :scheduled_retry_at
    remove_columns :deliveries,
      :engine_version, :original_destination_revision, :first_terminal_failure_at, :policy_snapshot,
      :work_kind, :work_generation, :work_due_at, :automatic_attempts_count, :interruption_recovery_used,
      :processing_expires_at, :recovery_eligible_at, :failure_generation, :last_terminal_failed_at,
      :last_failure_reason, :unresolved_send_attempt_id
    remove_columns :webhook_endpoints, :retries_enabled, :max_attempts, :initial_delay_seconds, :max_delay_seconds,
      :destination_revision
    remove_columns :applications, :retries_enabled, :max_attempts, :initial_delay_seconds, :max_delay_seconds
  end
end
