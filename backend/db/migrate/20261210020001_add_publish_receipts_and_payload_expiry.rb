class AddPublishReceiptsAndPayloadExpiry < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :payload_expired_at, :datetime
    add_column :events, :payload_size_bytes, :integer

    create_table :publish_receipts, id: :uuid do |table|
      table.references :application, type: :uuid, null: false, index: false, foreign_key: true
      table.uuid :event_id, null: false
      table.string :idempotency_key, null: false
      table.datetime :accepted_at, null: false
      table.datetime :expires_at, null: false
      table.string :canonical_digest, null: false
      table.integer :key_version, null: false
      table.integer :algorithm_version, null: false
      table.jsonb :response_metadata, default: {}, null: false

      table.index [ :application_id, :idempotency_key ], unique: true
      table.index :event_id, unique: true
      table.index [ :expires_at, :id ]
    end

    add_foreign_key :publish_receipts, :events, column: [ :application_id, :event_id ],
      primary_key: [ :application_id, :id ]
    add_check_constraint :publish_receipts, <<~SQL.squish, name: :publish_receipts_valid_window
      octet_length(idempotency_key) BETWEEN 1 AND 255 AND key_version > 0
        AND algorithm_version > 0 AND expires_at = accepted_at + INTERVAL '90 days'
    SQL
  end
end
