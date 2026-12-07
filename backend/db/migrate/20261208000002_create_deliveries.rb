class CreateDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :deliveries, id: :uuid do |t|
      t.references :event, null: false, type: :uuid, foreign_key: true
      t.references :webhook_endpoint, null: false, type: :uuid, foreign_key: true
      t.references :application, null: false, type: :uuid, foreign_key: true
      t.string :status, null: false, default: "pending"
      t.string :destination_url, null: false
      t.integer :attempts_count, null: false, default: 0
      # No foreign-key constraint on current_attempt_id: `claim` must set it
      # in the same statement that transitions `status`, before the
      # DeliveryAttempt row exists (research.md §2). The real integrity
      # guarantee is delivery_attempts' own unique index, not a FK here.
      t.uuid :current_attempt_id
      t.datetime :last_attempt_started_at
      t.datetime :last_enqueued_at

      t.timestamps
    end

    add_index :deliveries, [ :event_id, :webhook_endpoint_id ], unique: true
    add_index :deliveries, [ :application_id, :created_at ]
    add_index :deliveries, [ :status, :last_attempt_started_at ]
  end
end
