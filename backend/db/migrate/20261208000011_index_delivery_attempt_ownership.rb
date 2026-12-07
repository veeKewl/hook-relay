class IndexDeliveryAttemptOwnership < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :delivery_attempts, [ :delivery_id, :id ], unique: true, algorithm: :concurrently
  end
end
