require "rails_helper"

RSpec.describe "Replay receipt constraints", type: :model do
  def receipt_for(delivery)
    now = Time.current
    {
      delivery_id: delivery.id, application_id: delivery.application_id,
      workspace_id: delivery.application.workspace_id,
      confirmation_id: SecureRandom.uuid, confirmation_digest: "fixture-digest", expected_failure_generation: 1,
      expected_endpoint_revision: 0, destination_change_acknowledged: false,
      admission_status: "accepted", accepted_at: now, result_at: now,
      execution_status: "queued", destination_url: delivery.destination_url
    }
  end

  it "admits each failed generation once across confirmations" do
    values = receipt_for(create(:delivery, :failed))
    DeliveryReplayItem.create!(values)

    expect do
      DeliveryReplayItem.transaction(requires_new: true) do
        DeliveryReplayItem.create!(values.merge(confirmation_id: SecureRandom.uuid))
      end
    end.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "rejects a delivery from another application in the same workspace" do
    delivery = create(:delivery, :failed)
    other_application = create(:application, workspace: delivery.application.workspace)

    expect do
      DeliveryReplayItem.transaction(requires_new: true) do
        DeliveryReplayItem.create!(receipt_for(delivery).merge(application_id: other_application.id))
      end
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end
end
