class AllowTokenlessProductionWorkspaces < ActiveRecord::Migration[8.1]
  def up
    change_column_null :workspaces, :api_token, true
  end

  def down
    if select_value("SELECT EXISTS (SELECT 1 FROM workspaces WHERE api_token IS NULL)")
      raise ActiveRecord::IrreversibleMigration, "Production workspaces must remain usable without interim tokens"
    end

    change_column_null :workspaces, :api_token, false
  end
end
