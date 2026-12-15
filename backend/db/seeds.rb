unless Rails.env.production?
  workspace = Workspace.find_or_create_by!(name: "Local Development") do |w|
    w.api_token = "wst_#{SecureRandom.hex(16)}"
  end

  puts "Workspace: #{workspace.name} (#{workspace.id})"
  puts "X-Workspace-Token: #{workspace.api_token}"
  puts "Set frontend/.env's VITE_WORKSPACE_TOKEN to the value above."
end
