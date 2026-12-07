class CreateApplicationApiKeys < ActiveRecord::Migration[8.1]
  def change
    create_table :application_api_keys, id: :uuid do |t|
      t.references :application, null: false, type: :uuid, foreign_key: true
      t.string :label, null: false
      t.string :lookup_id, null: false
      t.string :key_salt, null: false
      t.string :key_digest, null: false
      t.string :display_prefix, null: false
      t.datetime :revoked_at

      t.datetime :created_at, null: false
    end

    add_index :application_api_keys, :lookup_id, unique: true
  end
end
