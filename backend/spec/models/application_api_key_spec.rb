require "rails_helper"

RSpec.describe ApplicationApiKey, type: :model do
  let(:application) { create(:application) }

  describe "validations" do
    it "requires a label" do
      key = ApplicationApiKey.new(application: application, label: nil)
      expect { key.save! }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  describe ".generate_for" do
    it "produces a distinct lookup_id, key_salt, and key_digest" do
      key = ApplicationApiKey.generate_for(application, label: "Prod")

      expect(key.lookup_id).to be_present
      expect(key.key_salt).to be_present
      expect(key.key_digest).to be_present
      expect(key.plaintext_token).to start_with("hr_live_")
      expect(key.plaintext_token).to include(key.lookup_id)
    end

    it "generates a different lookup_id/digest for a second key" do
      key1 = ApplicationApiKey.generate_for(application, label: "A")
      key2 = ApplicationApiKey.generate_for(application, label: "B")

      expect(key1.lookup_id).not_to eq(key2.lookup_id)
      expect(key1.key_digest).not_to eq(key2.key_digest)
    end
  end

  describe ".authenticate" do
    it "succeeds with the correct plaintext token" do
      key = ApplicationApiKey.generate_for(application, label: "Prod")

      expect(ApplicationApiKey.authenticate(key.plaintext_token)).to eq(key)
    end

    it "fails with a wrong secret for a real lookup_id" do
      key = ApplicationApiKey.generate_for(application, label: "Prod")
      tampered = key.plaintext_token.sub(/.{10}\z/, "0" * 10)

      expect(ApplicationApiKey.authenticate(tampered)).to be_nil
    end

    it "fails for an unknown token" do
      expect(ApplicationApiKey.authenticate("hr_live_doesnotexist")).to be_nil
    end

    it "fails for a revoked key" do
      key = ApplicationApiKey.generate_for(application, label: "Prod")
      key.revoke!

      expect(ApplicationApiKey.authenticate(key.plaintext_token)).to be_nil
    end
  end

  describe "#revoke!" do
    it "sets revoked_at once" do
      key = ApplicationApiKey.generate_for(application, label: "Prod")

      expect(key.revoke!).to eq(:revoked)
      expect(key.reload.revoked_at).to be_present
    end

    it "is a no-op, not an error, when already revoked" do
      key = ApplicationApiKey.generate_for(application, label: "Prod")
      key.revoke!

      expect(key.revoke!).to eq(:already_revoked)
    end
  end
end
