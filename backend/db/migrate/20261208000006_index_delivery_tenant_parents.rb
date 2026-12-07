class IndexDeliveryTenantParents < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :events, [ :application_id, :id ], unique: true, algorithm: :concurrently
    add_index :webhook_endpoints, [ :application_id, :id ], unique: true, algorithm: :concurrently
  end
end
