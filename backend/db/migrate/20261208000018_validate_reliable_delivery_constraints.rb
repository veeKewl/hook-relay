class ValidateReliableDeliveryConstraints < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_foreign_key :delivery_replay_items, :applications, column: [ :workspace_id, :application_id ],
      primary_key: [ :workspace_id, :id ], name: :delivery_replays_application_workspace_fk, validate: false
    add_foreign_key :delivery_replay_items, :deliveries, column: [ :application_id, :delivery_id ],
      primary_key: [ :application_id, :id ], name: :delivery_replays_delivery_application_fk, validate: false

    validate_check_constraint :applications, name: :applications_retry_policy
    validate_check_constraint :webhook_endpoints, name: :webhook_endpoints_retry_policy
    %i[deliveries_valid_status deliveries_valid_attempt_count deliveries_retry_snapshot
      deliveries_work_kind].each do |name|
      validate_check_constraint :deliveries, name: name
    end
    validate_check_constraint :delivery_attempts, name: :delivery_attempts_reliable_origin
    validate_foreign_key :deliveries, name: :deliveries_unresolved_send_ownership_fk
    validate_foreign_key :deliveries, name: :deliveries_replay_item_ownership_fk
    validate_foreign_key :delivery_attempts, name: :delivery_attempts_replay_item_ownership_fk
    validate_foreign_key :delivery_replay_items, name: :delivery_replays_application_workspace_fk
    validate_foreign_key :delivery_replay_items, name: :delivery_replays_delivery_application_fk
  end

  def down
    remove_foreign_key :delivery_replay_items, name: :delivery_replays_delivery_application_fk
    remove_foreign_key :delivery_replay_items, name: :delivery_replays_application_workspace_fk
  end
end
