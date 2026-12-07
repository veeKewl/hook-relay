class AddDeliverySendTracking < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    change_table :delivery_attempts, bulk: true do |t|
      t.datetime :send_authorized_at
      t.datetime :transport_closed_at
      t.datetime :request_started_at
    end
    add_index :deliveries, [ :last_enqueued_at, :created_at, :id ], where: "status = 'pending'",
      name: :index_deliveries_pending_dispatch, algorithm: :concurrently
  end
end
