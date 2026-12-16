class CreateAdmissionUsage < ActiveRecord::Migration[8.1]
  def change
    create_table :admission_usages do |table|
      table.string :scope, null: false
      table.datetime :window, null: false
      table.references :application, type: :uuid, index: false, foreign_key: true
      table.references :workspace, type: :uuid, index: false, foreign_key: true
      table.bigint :event_count, default: 0, null: false
      table.bigint :payload_bytes, default: 0, null: false

      table.index [ :scope, :window ], unique: true
      table.index :window
    end

    add_check_constraint :admission_usages, "event_count >= 0 AND payload_bytes >= 0",
      name: :admission_usages_nonnegative
  end
end
