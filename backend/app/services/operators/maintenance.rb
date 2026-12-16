module Operators
  class Maintenance
    def initialize(actor_id:)
      unless actor_id.is_a?(String) && actor_id.match?(/\A[a-zA-Z0-9_.:@-]{1,100}\z/)
        raise ArgumentError, "Supply a stable deployment maintainer identifier"
      end

      @actor_id = actor_id
    end

    def create_workspace!(name)
      Workspace.transaction do
        workspace = Workspace.create!(name:)
        AuditRecord.record!(actor_kind: "deployment_maintainer", actor_id: @actor_id, action: "workspace.create",
          target_id: workspace.id, workspace:)
        workspace
      end
    end

    def provision!(email, password, workspace: nil)
      Operator.transaction do
        operator = Operator.create!(normalized_email: email, password:)
        audit!("operator.provision", operator)
        grant_membership!(operator, workspace) if workspace
        operator
      end
    end

    def grant_membership!(operator, workspace)
      change_membership!(operator, workspace, action: "operator.membership.grant") do |membership, now|
        membership.update!(granted_at: now, revoked_at: nil) unless membership.persisted? && membership.revoked_at.nil?
      end
    end

    def revoke_membership!(operator, workspace)
      change_membership!(operator, workspace, action: "operator.membership.revoke") do |membership, now|
        raise ActiveRecord::RecordNotFound unless membership.persisted?

        membership.update!(revoked_at: now) if membership.revoked_at.nil?
      end
    end

    def set_operations_grant!(operator, granted:)
      action = granted ? "operator.operations.grant" : "operator.operations.revoke"
      operator.with_lock do
        operator.update!(operations_maintainer: granted)
        audit!(action, operator)
      end
    end

    def disable!(operator)
      operator.with_lock do
        now = Time.current
        operator.update!(disabled_at: operator.disabled_at || now, credential_version: operator.credential_version + 1)
        operator.operator_sessions.active.update_all(revoked_at: now)
        audit!("operator.disable", operator)
      end
    end

    def reset_password!(operator, password)
      operator.with_lock do
        operator.update!(password:, credential_version: operator.credential_version + 1)
        operator.operator_sessions.active.update_all(revoked_at: Time.current)
        audit!("operator.password.reset", operator)
      end
    end

    def invalidate_sessions!
      OperatorSession.transaction do
        count = OperatorSession.active.update_all(revoked_at: Time.current)
        AuditRecord.record!(actor_kind: "deployment_maintainer", actor_id: @actor_id,
          action: "operator.sessions.invalidate")
        count
      end
    end

    private

    def change_membership!(operator, workspace, action:)
      operator.with_lock do
        membership = operator.workspace_memberships.find_or_initialize_by(workspace:)
        yield membership, Time.current
        operator.touch if membership.saved_changes?
        audit!(action, operator, workspace:)
      end
    end

    def audit!(action, operator, workspace: nil)
      AuditRecord.record!(actor_kind: "deployment_maintainer", actor_id: @actor_id, action:,
        target_id: operator.id, workspace:)
    end
  end
end
