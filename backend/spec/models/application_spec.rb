require "rails_helper"

RSpec.describe Application, type: :model do
  let(:workspace) { create(:workspace) }

  describe "validations" do
    it "is valid with valid attributes" do
      expect(build(:application, workspace: workspace)).to be_valid
    end

    it "requires a name" do
      application = build(:application, workspace: workspace, name: "")
      expect(application).not_to be_valid
      expect(application.errors[:name]).to be_present
    end

    it "requires a name of at least 2 characters" do
      expect(build(:application, workspace: workspace, name: "A")).not_to be_valid
    end

    it "rejects a name over 100 characters" do
      expect(build(:application, workspace: workspace, name: "a" * 101)).not_to be_valid
    end

    it "strips surrounding whitespace from the name" do
      application = create(:application, workspace: workspace, name: "  Storefront  ")
      expect(application.name).to eq("Storefront")
    end

    it "enforces per-workspace uniqueness, case-insensitively" do
      create(:application, workspace: workspace, name: "Storefront")
      duplicate = build(:application, workspace: workspace, name: "STOREFRONT")

      expect(duplicate).not_to be_valid
    end

    it "allows the same name in a different workspace" do
      create(:application, workspace: workspace, name: "Storefront")
      other_workspace = create(:workspace)

      expect(build(:application, workspace: other_workspace, name: "Storefront")).to be_valid
    end

    it "allows an archived application's name to be reused by a new one" do
      create(:application, :archived, workspace: workspace, name: "Storefront")

      expect(build(:application, workspace: workspace, name: "Storefront")).to be_valid
    end

    it "rejects a description over 1000 characters" do
      expect(build(:application, workspace: workspace, description: "a" * 1001)).not_to be_valid
    end

    it "rejects an unrecognized environment" do
      expect(build(:application, workspace: workspace, environment: "sandbox")).not_to be_valid
    end

    it "rejects an unrecognized status" do
      expect(build(:application, workspace: workspace, status: "deleted")).not_to be_valid
    end

    it "allows a nil supported_event_types (supports the full catalog)" do
      expect(build(:application, workspace: workspace, supported_event_types: nil)).to be_valid
    end

    it "allows a valid subset of the global event-type catalog" do
      expect(build(:application, workspace: workspace,
        supported_event_types: [ "order.created", "payment.succeeded" ])).to be_valid
    end

    it "rejects an entry outside the global event-type catalog" do
      application = build(:application, workspace: workspace, supported_event_types: [ "not.a.real.type" ])

      expect(application).not_to be_valid
      expect(application.errors[:supported_event_types]).to be_present
    end
  end

  describe "#archive!" do
    it "sets status to archived and records archived_at" do
      application = create(:application, workspace: workspace)

      expect { application.archive! }.to change { application.reload.status }.to("archived")
      expect(application.archived_at).to be_present
    end

    it "is a no-op returning :already_archived when already archived" do
      application = create(:application, :archived, workspace: workspace)
      archived_at_was = application.archived_at

      result = application.archive!

      expect(result).to eq(:already_archived)
      expect(application.reload.archived_at).to eq(archived_at_was)
    end
  end

  describe "#restore!" do
    it "sets status back to active and clears archived_at" do
      application = create(:application, :archived, workspace: workspace)

      result = application.restore!

      expect(result).to eq(:restored)
      expect(application.reload.status).to eq("active")
      expect(application.archived_at).to be_nil
    end

    it "rejects a restore that would conflict with an active application's name, without saving" do
      create(:application, workspace: workspace, name: "Storefront")
      archived = create(:application, :archived, workspace: workspace, name: "Storefront")

      result = archived.restore!

      expect(result).to eq(:conflict)
      expect(archived.reload.status).to eq("archived")
    end
  end
end
