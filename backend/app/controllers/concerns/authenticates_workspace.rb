module AuthenticatesWorkspace
  extend ActiveSupport::Concern

  include PrivateOperatorAccess

  included do
    before_action :authenticate_workspace!
  end

  private

  def authenticate_workspace!
    if Rails.env.production? || private_operator_request?
      authenticate_operator_workspace!
    elsif Rails.env.development? || Rails.env.test?
      authenticate_development_workspace!
    else
      render_not_found
    end
  end

  def authenticate_operator_workspace!
    authenticate_private_operator!
    return if performed?

    workspace = Current.operator.active_workspaces.find_by(id: Current.operator_session.selected_workspace_id)
    unless workspace
      render_error(:workspace_access_required, "Select an authorized workspace", status: :forbidden)
      return
    end

    verify_operator_csrf! unless request.get? || request.head? || request.options?
    Current.workspace = workspace unless performed?
  end

  def retire_legacy_filter!(replacement, *keys)
    return unless Rails.env.production?
    return if controller_path.start_with?("api/v4/") || keys.none? { |key| params[key].present? }

    render_error(:legacy_filter_retired, "Use #{replacement} for filtered reads", status: :gone)
  end

  def verify_application_filter!
    id = params[:application_id]
    return unless id.present?

    raise ActiveRecord::RecordNotFound unless id.is_a?(String) && Current.workspace.applications.exists?(id:)
  end

  def authenticate_development_workspace!
    token = request.headers["X-Workspace-Token"]
    workspace = token.present? ? Workspace.find_by(api_token: token) : nil

    if workspace.nil?
      render_error(:unauthenticated, "Missing or invalid X-Workspace-Token header", status: :unauthorized)
      return
    end

    Current.workspace = workspace
  end
end
