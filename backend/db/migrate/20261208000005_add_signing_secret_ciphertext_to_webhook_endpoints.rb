class AddSigningSecretCiphertextToWebhookEndpoints < ActiveRecord::Migration[8.1]
  def change
    add_column :webhook_endpoints, :signing_secret_ciphertext, :text
  end
end
