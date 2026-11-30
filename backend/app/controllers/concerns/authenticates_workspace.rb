module AuthenticatesWorkspace
  extend ActiveSupport::Concern

  included do
    before_action :authenticate_workspace!
  end

  private

  def authenticate_workspace!
    token = request.headers["X-Workspace-Token"]
    workspace = token.present? ? Workspace.find_by(api_token: token) : nil

    if workspace.nil?
      render_error(:unauthenticated, "Missing or invalid X-Workspace-Token header", status: :unauthorized)
      return
    end

    Current.workspace = workspace
  end
end
