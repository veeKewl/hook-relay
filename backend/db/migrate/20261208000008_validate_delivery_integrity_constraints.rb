require_relative "20261208000007_add_delivery_integrity_constraints"

class ValidateDeliveryIntegrityConstraints < ActiveRecord::Migration[8.1]
  def up
    execute "ALTER TABLE deliveries VALIDATE CONSTRAINT deliveries_event_tenant_fk"
    execute "ALTER TABLE deliveries VALIDATE CONSTRAINT deliveries_endpoint_tenant_fk"
    validate_check_constraint :events, name: "events_payload_object"
    validate_check_constraint :deliveries, name: "deliveries_valid_status"
    validate_check_constraint :deliveries, name: "deliveries_valid_attempt_count"
  end

  def down
    remove_foreign_key :deliveries, name: "deliveries_event_tenant_fk"
    remove_foreign_key :deliveries, name: "deliveries_endpoint_tenant_fk"
    remove_check_constraint :events, name: "events_payload_object"
    remove_check_constraint :deliveries, name: "deliveries_valid_status"
    remove_check_constraint :deliveries, name: "deliveries_valid_attempt_count"
    AddDeliveryIntegrityConstraints.new.change
  end
end
