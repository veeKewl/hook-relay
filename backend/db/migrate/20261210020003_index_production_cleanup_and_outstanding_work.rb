class IndexProductionCleanupAndOutstandingWork < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :events, [ :created_at, :id ], algorithm: :concurrently
    add_index :deliveries, [ :application_id, :id ],
      where: "status IN ('pending', 'scheduled', 'processing') OR unresolved_send_attempt_id IS NOT NULL",
      name: :index_deliveries_on_outstanding_application, algorithm: :concurrently
    add_index :deliveries, [ :updated_at, :id ], algorithm: :concurrently
    add_index :delivery_attempts, [ :completed_at, :id ], where: "response_excerpt IS NOT NULL",
      name: :index_delivery_attempts_on_retained_excerpt, algorithm: :concurrently
  end
end
