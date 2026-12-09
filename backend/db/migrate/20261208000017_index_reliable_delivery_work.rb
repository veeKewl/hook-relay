class IndexReliableDeliveryWork < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :applications, [ :workspace_id, :id ], unique: true, algorithm: :concurrently
    add_index :deliveries, [ :application_id, :id ], unique: true, algorithm: :concurrently
    add_index :deliveries, [ :work_due_at, :id ], where: "work_due_at IS NOT NULL", algorithm: :concurrently
    add_index :deliveries, [ :processing_expires_at, :id ],
      where: "status = 'processing' AND processing_expires_at IS NOT NULL",
      algorithm: :concurrently, name: :index_deliveries_modern_expiry
    add_index :deliveries, [ :recovery_eligible_at, :id ],
      where: "status = 'processing' AND recovery_eligible_at IS NOT NULL",
      algorithm: :concurrently, name: :index_deliveries_modern_recovery
    add_index :deliveries, [ :application_id, :last_terminal_failed_at, :id ],
      where: "last_terminal_failed_at IS NOT NULL AND (status = 'failed' OR current_replay_item_id IS NOT NULL)",
      algorithm: :concurrently, name: :index_deliveries_failure_scope
  end
end
