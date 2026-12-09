class PreserveLegacyAttemptLimit < ActiveRecord::Migration[8.1]
  def up
    add_check_constraint :deliveries, "engine_version = 6 OR first_terminal_failure_at IS NOT NULL OR attempts_count " \
      "<= 2",
      name: :deliveries_valid_attempt_count_legacy, validate: false
    validate_check_constraint :deliveries, name: :deliveries_valid_attempt_count_legacy
  end

  def down
    if select_value("SELECT EXISTS (SELECT 1 FROM deliveries WHERE engine_version = 6) OR EXISTS (SELECT 1 FROM " \
      "delivery_replay_items)")
      raise ActiveRecord::IrreversibleMigration,
        "Retain the Phase 6 schema while Phase 6 deliveries or replay receipts exist"
    end

    remove_check_constraint :deliveries, name: :deliveries_valid_attempt_count_legacy
  end
end
