class CreateEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :events, id: :uuid do |t|
      t.references :application, null: false, type: :uuid, foreign_key: true
      t.string :event_type, null: false
      t.jsonb :payload, null: false
      t.string :idempotency_key

      t.datetime :created_at, null: false
    end

    add_index :events, [ :application_id, :idempotency_key ],
              unique: true,
              where: "idempotency_key IS NOT NULL",
              name: "index_events_on_application_id_and_idempotency_key"
    add_index :events, [ :application_id, :created_at ]
  end
end
