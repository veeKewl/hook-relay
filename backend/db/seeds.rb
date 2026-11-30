# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

workspace = Workspace.find_or_create_by!(name: "Local Development") do |w|
  w.api_token = "wst_#{SecureRandom.hex(16)}"
end

puts "Workspace: #{workspace.name} (#{workspace.id})"
puts "X-Workspace-Token: #{workspace.api_token}"
puts "Set frontend/.env's VITE_WORKSPACE_TOKEN to the value above."
