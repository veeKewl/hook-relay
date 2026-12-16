class CreateProductionOperatorAccess < ActiveRecord::Migration[8.1]
  def change
    create_table :operators, id: :uuid do |t|
      t.string :normalized_email, null: false, limit: 254
      t.string :password_digest, null: false
      t.datetime :disabled_at
      t.bigint :credential_version, null: false, default: 0
      t.boolean :operations_maintainer, null: false, default: false
      t.timestamps

      t.index :normalized_email, unique: true
      t.check_constraint "credential_version >= 0", name: :operators_credential_version_nonnegative
    end

    create_table :workspace_memberships, id: :uuid do |t|
      t.references :operator, type: :uuid, null: false, foreign_key: true, index: false
      t.references :workspace, type: :uuid, null: false, foreign_key: true
      t.datetime :granted_at, null: false
      t.datetime :revoked_at

      t.index [ :operator_id, :workspace_id ], unique: true
      t.check_constraint "revoked_at IS NULL OR revoked_at >= granted_at", name: :workspace_memberships_revocation_order
    end

    create_table :operator_sessions, id: :uuid do |t|
      t.references :operator, type: :uuid, null: false, foreign_key: true
      t.references :selected_workspace, type: :uuid, foreign_key: { to_table: :workspaces }, index: false
      t.string :token_digest, limit: 64, null: false
      t.bigint :credential_version, null: false
      t.datetime :created_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at

      t.index :token_digest, unique: true
      t.index :expires_at
      t.index :last_seen_at
      t.index :revoked_at, where: "revoked_at IS NOT NULL"
    end

    create_table :operator_login_windows do |t|
      t.string :bucket, null: false, limit: 12
      t.datetime :expires_at, null: false
      t.integer :failures, null: false, default: 0

      t.index [ :bucket, :expires_at ], unique: true
      t.index :expires_at
    end
  end
end
