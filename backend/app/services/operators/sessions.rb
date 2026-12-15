module Operators
  module Sessions
    def self.sign_in!(operator, previous_session:, request_id:)
      version = operator.credential_version
      operator.with_lock do
        raise ActiveRecord::RecordNotFound if operator.disabled_at? || operator.credential_version != version

        previous_session&.update!(revoked_at: Time.current)
        workspaces = operator.active_workspaces.limit(2).to_a
        workspace = workspaces.first if workspaces.one?
        credentials = OperatorSession.issue!(operator, workspace:)
        audit!(operator, "operator.session.sign_in", workspace, request_id)
        credentials
      end
    end

    def self.select_workspace!(session, workspace, request_id:)
      operator = session.operator
      operator.with_lock do
        unless operator.disabled_at.nil? && operator.credential_version == session.credential_version &&
            operator.workspace_memberships.active.exists?(workspace:)
          raise ActiveRecord::RecordNotFound
        end

        credentials = session.revolve!(workspace)
        audit!(operator, "operator.session.select_workspace", workspace, request_id)
        credentials
      end
    end

    def self.sign_out!(session, request_id:)
      session.with_lock do
        session.update!(revoked_at: Time.current)
        audit!(session.operator, "operator.session.sign_out", session.selected_workspace, request_id)
      end
    end

    def self.audit!(operator, action, workspace, request_id)
      AuditRecord.record!(actor_kind: "operator", actor_id: operator.id, action:, target_id: operator.id, workspace:,
        request_id:)
    end
    private_class_method :audit!
  end
end
