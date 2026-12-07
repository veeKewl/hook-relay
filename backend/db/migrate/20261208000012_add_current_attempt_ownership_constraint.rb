class AddCurrentAttemptOwnershipConstraint < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      ALTER TABLE deliveries ADD CONSTRAINT deliveries_current_attempt_ownership_fk
        FOREIGN KEY (id, current_attempt_id) REFERENCES delivery_attempts (delivery_id, id)
        ON DELETE SET NULL (current_attempt_id) NOT VALID
    SQL
  end

  def down
    remove_foreign_key :deliveries, name: "deliveries_current_attempt_ownership_fk"
  end
end
