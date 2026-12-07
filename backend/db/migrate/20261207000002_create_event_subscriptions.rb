class CreateEventSubscriptions < ActiveRecord::Migration[8.1]
  def change
    create_table :event_subscriptions, id: :uuid do |t|
      t.references :webhook_endpoint, null: false, type: :uuid, foreign_key: true
      t.string :event_type, null: false

      t.datetime :created_at, null: false
    end

    add_index :event_subscriptions, [ :webhook_endpoint_id, :event_type ], unique: true
  end
end
