class AuditRecord < ApplicationRecord
  belongs_to :workspace, optional: true
  belongs_to :application, optional: true

  def self.record!(actor_kind:, actor_id:, action:, target_id: nil, workspace: nil, application: nil,
    outcome: "succeeded", request_id: nil)
    create!(actor_kind:, actor_id:, action:, target_id:, workspace:, application:, outcome:, request_id:,
      created_at: Time.current)
  end

  def self.record_operator!(action:, target_id: nil, application: nil)
    return unless Current.operator

    record!(actor_kind: "operator", actor_id: Current.operator.id, workspace: Current.workspace, application:,
      action:, target_id:, request_id: Current.request_id)
  end
end
