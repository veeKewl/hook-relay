class CreateApplications < ActiveRecord::Migration[8.1]
  def change
    create_table :applications, id: :uuid do |t|
      t.references :workspace, null: false, type: :uuid, foreign_key: true
      t.string :name, null: false
      t.text :description
      t.string :environment, null: false, default: "development"
      t.string :status, null: false, default: "active"
      t.datetime :archived_at

      t.timestamps
    end

    # Partial: only active applications must have a unique name per workspace;
    # an archived application's name is free for reuse (see Application model).
    add_index :applications, "workspace_id, lower(name)", unique: true,
                                                            where: "status = 'active'",
                                                            name: "index_applications_on_workspace_id_and_lower_name"
    add_index :applications, [ :workspace_id, :status ]
  end
end
