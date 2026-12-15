require "rails_helper"

RSpec.describe Operators::Maintenance do
  subject(:maintenance) { described_class.new(actor_id: "release-maintainer") }

  it "provisions stable identities and records membership, credential and session changes without credentials" do
    workspace = create(:workspace)
    password = "long-test-password"
    operator = maintenance.provision!(" OPERATOR@example.test ", password, workspace:)
    session, token = OperatorSession.issue!(operator, workspace:)

    expect(operator.normalized_email).to eq("operator@example.test")
    expect(operator.active_workspaces).to contain_exactly(workspace)

    maintenance.revoke_membership!(operator, workspace)
    expect(operator.active_workspaces).to be_empty
    maintenance.grant_membership!(operator, workspace)
    expect(operator.active_workspaces).to contain_exactly(workspace)

    replacement = "long-replacement-password"
    maintenance.reset_password!(operator, replacement)
    expect(operator.authenticate(password)).to be(false)
    expect(operator.authenticate(replacement)).to eq(operator)
    expect(session.reload.revoked_at).to be_present
    expect(OperatorSession.fetch(token)).to be_nil

    records = AuditRecord.where(actor_id: "release-maintainer", target_id: operator.id)
    expect(records.pluck(:action)).to contain_exactly("operator.provision", "operator.membership.grant",
      "operator.membership.revoke", "operator.membership.grant", "operator.password.reset")
    expect(records.as_json.to_json).not_to include(password, replacement, token)
  end

  it "invalidates all restored sessions while preserving operator identities" do
    operator = create(:operator)
    session, token = OperatorSession.issue!(operator)

    expect(maintenance.invalidate_sessions!).to eq(1)
    expect(OperatorSession.fetch(token)).to be_nil
    expect(session.reload.revoked_at).to be_present
    expect(operator.reload.disabled_at).to be_nil
    expect(AuditRecord.last.action).to eq("operator.sessions.invalidate")
  end
end
