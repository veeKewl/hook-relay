class CreateWebhookEndpoints < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_endpoints, id: :uuid do |t|
      t.references :application, null: false, type: :uuid, foreign_key: true
      t.string :name, null: false
      t.string :destination_url, null: false
      t.text :description
      t.string :status, null: false, default: "active"
      t.string :signing_secret_digest, null: false
      t.string :signing_secret_prefix, null: false
      t.datetime :secret_rotated_at, null: false

      t.timestamps
    end

    add_index :webhook_endpoints, [ :application_id, :status ]
  end
end
