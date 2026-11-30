class CreateWorkspaces < ActiveRecord::Migration[8.1]
  def change
    create_table :workspaces, id: :uuid do |t|
      t.string :name, null: false
      t.string :api_token, null: false

      t.timestamps
    end

    add_index :workspaces, :api_token, unique: true
  end
end
