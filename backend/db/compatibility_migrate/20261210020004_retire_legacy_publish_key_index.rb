# Kept outside ordinary db:migrate because pre-cutover images still use this unique guard.
class RetireLegacyPublishKeyIndex < ActiveRecord::Migration[8.1]
  INDEX = :index_events_on_application_id_and_idempotency_key

  def up
    remove_index :events, name: INDEX, if_exists: true, algorithm: :concurrently
  end

  def down
    add_index :events, [ :application_id, :idempotency_key ], name: INDEX, unique: true,
      where: "idempotency_key IS NOT NULL", if_not_exists: true, algorithm: :concurrently
  end
end
