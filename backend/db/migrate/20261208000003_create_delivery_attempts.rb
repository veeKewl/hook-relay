class CreateDeliveryAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :delivery_attempts, id: :uuid do |t|
      t.references :delivery, null: false, type: :uuid, foreign_key: true
      t.integer :attempt_number, null: false
      t.string :destination_url, null: false
      t.string :outcome
      t.integer :http_status
      t.integer :duration_ms
      t.string :error_category
      t.text :response_excerpt
      t.datetime :started_at, null: false
      t.datetime :completed_at
    end

    add_index :delivery_attempts, [ :delivery_id, :attempt_number ], unique: true
  end
end
