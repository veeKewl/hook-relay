require "rails_helper"

RSpec.describe Retention::Cleanup do
  let(:now) { Time.current.change(usec: 0) }

  it "erases eligible payloads and skips protected and newly accepted events" do
    aged = create(:event, created_at: now - 45.days)
    protected_event = create(:event, created_at: now - 45.days)
    create(:delivery, event: protected_event)
    fresh = create(:event, created_at: now - 20.days)

    expect(described_class.call(now: now).fetch(:payloads)).to eq(1)
    expect(aged.reload.payload_expired_at).to eq(now)
    expect(aged.payload).to eq({})
    expect(protected_event.reload.payload_expired_at).to be_nil
    expect(fresh.reload.payload_expired_at).to be_nil
    expect(described_class.call(now: now).fetch(:payloads)).to eq(0)
  end

  it "removes expired, idle, and revoked sessions while keeping a current session and audit record" do
    operator = Operator.create!(normalized_email: "cleanup@example.test", password: "synthetic-test-password")
    current, = OperatorSession.issue!(operator, now:)
    expired, = OperatorSession.issue!(operator, now: now - 1.day)
    idle, = OperatorSession.issue!(operator, now: now - 30.minutes)
    revoked, = OperatorSession.issue!(operator, now:)
    revoked.update!(revoked_at: now)
    audit = AuditRecord.record!(actor_kind: "operator", actor_id: operator.id, action: "operator.revoked")

    expect(described_class.call(now:, prune_content: false).fetch(:operator_sessions)).to eq(3)
    expect(OperatorSession.where(id: [ current.id, expired.id, idle.id, revoked.id ]).pluck(:id)).to eq([ current.id ])
    expect(AuditRecord.exists?(audit.id)).to be(true)
  end

  it "keeps payload needed by an accepted replay and refuses replay after payload erasure" do
    queued = create(:delivery, :failed, failure_generation: 1, event: create(:event, created_at: now - 45.days))
    eligible = create(:delivery, :failed, event: create(:event, created_at: now - 45.days))
    confirmation = Deliveries::ReplayConfirmation.new(queued.application.workspace)
    preview = confirmation.preview([ queued.id ])
    items = confirmation.register(preview.fetch(:confirmation_id), preview.fetch(:confirmation_token), [])
    Deliveries::ReplayAdmission.new(queued.application.workspace).call(items)

    expect(described_class.call(now: now).fetch(:payloads)).to eq(1)
    expect(queued.event.reload.payload_expired_at).to be_nil
    expect(Deliveries::ReplayEligibility.reason(eligible.reload)).to eq("payload_expired")
  end
end
