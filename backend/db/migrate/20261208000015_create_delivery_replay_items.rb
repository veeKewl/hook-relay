class CreateDeliveryReplayItems < ActiveRecord::Migration[8.1]
  def up
    create_table :delivery_replay_items, id: :uuid do |t|
      t.uuid :delivery_id, null: false
      t.uuid :application_id, null: false
      t.uuid :workspace_id, null: false
      t.uuid :confirmation_id, null: false
      t.string :confirmation_digest, null: false
      t.bigint :expected_failure_generation, null: false
      t.bigint :expected_endpoint_revision, null: false
      t.boolean :destination_change_acknowledged, null: false
      t.string :destination_url
      t.string :admission_status, default: "unfinished", null: false
      t.string :execution_status
      t.string :execution_failure_reason
      t.string :refusal_reason
      t.datetime :result_at
      t.datetime :accepted_at

      t.index [ :delivery_id, :id ], unique: true
      t.index [ :workspace_id, :confirmation_id, :delivery_id ], unique: true,
        name: :delivery_replays_confirmation_selection
      t.index [ :delivery_id, :expected_failure_generation ], unique: true, where: "accepted_at IS NOT NULL",
        name: :delivery_replays_accepted_failure
      t.index [ :workspace_id, :accepted_at ], where: "accepted_at IS NOT NULL"
      t.index [ :delivery_id, :accepted_at ], where: "accepted_at IS NOT NULL"
      t.index [ :delivery_id, :result_at, :id ], where: "result_at IS NOT NULL"
    end
    add_foreign_key :delivery_replay_items, :applications
    add_foreign_key :delivery_replay_items, :workspaces
    add_foreign_key :delivery_replay_items, :deliveries
    add_check_constraint :delivery_replay_items, <<~SQL.squish, name: :delivery_replays_admission_consistency
      expected_failure_generation >= 0 AND expected_endpoint_revision >= 0 AND
      ((admission_status = 'unfinished' AND num_nonnulls(result_at, accepted_at, execution_status, refusal_reason, destination_url) = 0) OR
        (admission_status = 'refused' AND result_at IS NOT NULL AND refusal_reason IS NOT NULL AND
          num_nonnulls(accepted_at, execution_status, destination_url) = 0) OR
        (admission_status = 'accepted' AND accepted_at IS NOT NULL AND result_at IS NOT NULL AND
          destination_url IS NOT NULL AND refusal_reason IS NULL AND execution_status IS NOT NULL AND
          execution_status IN ('queued', 'processing', 'delivered', 'failed', 'canceled')))
    SQL
    add_column :deliveries, :current_replay_item_id, :uuid
    add_column :delivery_attempts, :replay_item_id, :uuid
    add_foreign_key :deliveries, :delivery_replay_items, column: [ :id, :current_replay_item_id ],
      primary_key: [ :delivery_id, :id ], name: :deliveries_replay_item_ownership_fk, validate: false
    add_foreign_key :delivery_attempts, :delivery_replay_items, column: [ :delivery_id, :replay_item_id ],
      primary_key: [ :delivery_id, :id ], name: :delivery_attempts_replay_item_ownership_fk, validate: false
  end

  def down
    if select_value("SELECT EXISTS (SELECT 1 FROM delivery_replay_items)")
      raise ActiveRecord::IrreversibleMigration, "Replay receipts must be retained"
    end

    remove_foreign_key :delivery_attempts, name: :delivery_attempts_replay_item_ownership_fk
    remove_foreign_key :deliveries, name: :deliveries_replay_item_ownership_fk
    remove_column :delivery_attempts, :replay_item_id
    remove_column :deliveries, :current_replay_item_id
    drop_table :delivery_replay_items
  end
end
