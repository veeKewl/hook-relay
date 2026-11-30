module WorkspaceAuthHelper
  def workspace_auth_headers(workspace)
    { "X-Workspace-Token" => workspace.api_token }
  end
end

RSpec.configure do |config|
  config.include WorkspaceAuthHelper, type: :request
end
