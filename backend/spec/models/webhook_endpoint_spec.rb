require "rails_helper"

RSpec.describe WebhookEndpoint, type: :model do
  let(:application) { create(:application) }

  describe "validations" do
    it "is valid with valid attributes" do
      expect(build(:webhook_endpoint, application: application)).to be_valid
    end

    it "requires a name" do
      endpoint = build(:webhook_endpoint, application: application, name: "")
      expect(endpoint).not_to be_valid
      expect(endpoint.errors[:name]).to be_present
    end

    it "rejects a name over 100 characters" do
      expect(build(:webhook_endpoint, application: application, name: "a" * 101)).not_to be_valid
    end

    it "requires a destination_url" do
      endpoint = build(:webhook_endpoint, application: application, destination_url: "")
      expect(endpoint).not_to be_valid
      expect(endpoint.errors[:destination_url]).to be_present
    end

    it "rejects a non-HTTPS destination_url" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "http://example.com/hook")).not_to be_valid
    end

    it "rejects a malformed destination_url" do
      expect(build(:webhook_endpoint, application: application, destination_url: "not a url")).not_to be_valid
    end

    it "rejects a literal loopback IPv4 address" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "https://127.0.0.1/hook")).not_to be_valid
    end

    it "rejects a literal loopback IPv6 address" do
      expect(build(:webhook_endpoint, application: application, destination_url: "https://[::1]/hook")).not_to be_valid
    end

    it "rejects a literal private-range IPv4 address" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "https://10.0.0.5/hook")).not_to be_valid
    end

    it "rejects the cloud-metadata link-local address" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "https://169.254.169.254/latest/meta-data")).not_to be_valid
    end

    it "rejects localhost by hostname" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "https://localhost/hook")).not_to be_valid
    end

    it "rejects the metadata.google.internal hostname" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "https://metadata.google.internal/hook")).not_to be_valid
    end

    it "accepts a normal public HTTPS destination" do
      expect(build(:webhook_endpoint, application: application,
        destination_url: "https://example.com/hooks/test")).to be_valid
    end

    it "defaults status to active" do
      endpoint = WebhookEndpoint.new(application: application, name: "Test", destination_url: "https://example.com/hook")
      endpoint.valid?
      expect(endpoint.status).to eq("active")
    end

    it "rejects an unrecognized status" do
      expect(build(:webhook_endpoint, application: application, status: "deleted")).not_to be_valid
    end
  end

  describe "signing secret generation" do
    it "generates a secret on create, exposing it only transiently" do
      endpoint = create(:webhook_endpoint, application: application)

      expect(endpoint.plaintext_secret).to start_with("whsec_")
      expect(endpoint.signing_secret_digest).to be_present
      expect(endpoint.signing_secret_digest).not_to eq(endpoint.plaintext_secret)
      expect(BCrypt::Password.new(endpoint.signing_secret_digest)).to eq(endpoint.plaintext_secret)
    end

    it "sets a display-safe prefix and secret_rotated_at on create" do
      endpoint = create(:webhook_endpoint, application: application)

      expect(endpoint.signing_secret_prefix).to eq(endpoint.plaintext_secret.first(14))
      expect(endpoint.secret_rotated_at).to be_present
    end

    it "does not leak the plaintext secret through inspect or errors" do
      endpoint = create(:webhook_endpoint, application: application)

      expect(endpoint.inspect).not_to include(endpoint.plaintext_secret)
      expect(endpoint.errors.full_messages.join).not_to include(endpoint.plaintext_secret)
    end
  end

  describe "#rotate_secret!" do
    it "generates a new secret, invalidating the old one" do
      endpoint = create(:webhook_endpoint, application: application)
      old_digest = endpoint.signing_secret_digest
      old_secret = endpoint.plaintext_secret

      endpoint.rotate_secret!

      expect(endpoint.signing_secret_digest).not_to eq(old_digest)
      expect(BCrypt::Password.new(endpoint.signing_secret_digest)).not_to eq(old_secret)
      expect(endpoint.plaintext_secret).not_to eq(old_secret)
    end

    it "advances secret_rotated_at and updates the display prefix" do
      endpoint = create(:webhook_endpoint, application: application)
      old_prefix = endpoint.signing_secret_prefix
      old_rotated_at = endpoint.secret_rotated_at

      endpoint.rotate_secret!

      expect(endpoint.signing_secret_prefix).not_to eq(old_prefix)
      expect(endpoint.reload.secret_rotated_at).to be >= old_rotated_at
    end

    it "works regardless of the endpoint's current status" do
      endpoint = create(:webhook_endpoint, :archived, application: application)

      expect { endpoint.rotate_secret! }.not_to raise_error
    end

    it "populates a decryptable signing_secret_ciphertext, matching the freshly-revealed plaintext" do
      endpoint = create(:webhook_endpoint, application: application)
      endpoint.rotate_secret!

      expect(endpoint.usable_signing_secret).to eq(endpoint.plaintext_secret)
      expect(endpoint.needs_secret_rotation?).to eq(false)
    end
  end

  describe "#needs_secret_rotation?" do
    it "is true at creation time too: both creation and rotation populate the field" do
      endpoint = create(:webhook_endpoint, application: application)
      expect(endpoint.needs_secret_rotation?).to eq(false)
      expect(endpoint.usable_signing_secret).to eq(endpoint.plaintext_secret)
    end

    it "is true for a legacy endpoint with no signing_secret_ciphertext" do
      endpoint = create(:webhook_endpoint, application: application)
      endpoint.update_column(:signing_secret_ciphertext, nil)

      expect(endpoint.reload.needs_secret_rotation?).to eq(true)
    end
  end

  describe "status transitions" do
    %w[active disabled archived].each do |from|
      %w[active disabled archived].each do |to|
        next if from == to

        it "allows #{from} -> #{to} directly, with no guard" do
          endpoint = create(:webhook_endpoint, application: application, status: from)

          endpoint.status = to
          expect(endpoint).to be_valid
          expect(endpoint.save).to be true
        end
      end
    end

    it "allows editing any field while disabled or archived" do
      %w[disabled archived].each do |status|
        endpoint = create(:webhook_endpoint, application: application, status: status)

        expect(endpoint.update(description: "Updated while #{status}")).to be true
      end
    end
  end
end
