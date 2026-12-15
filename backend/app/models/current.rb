class Current < ActiveSupport::CurrentAttributes
  attribute :workspace
  attribute :application
  attribute :operator, :operator_session, :request_id
end
