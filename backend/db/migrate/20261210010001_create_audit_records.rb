class CreateAuditRecords < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_records, id: :uuid do |t|
      t.references :workspace, type: :uuid, foreign_key: true
      t.references :application, type: :uuid, foreign_key: true
      t.string :actor_kind, null: false, limit: 40
      t.string :actor_id, null: false, limit: 100
      t.string :action, null: false, limit: 80
      t.string :target_id, limit: 80
      t.datetime :created_at, null: false
      t.string :outcome, null: false, limit: 40
      t.string :request_id, limit: 100

      t.index [ :workspace_id, :created_at ]
      t.index :created_at
    end
  end
end
