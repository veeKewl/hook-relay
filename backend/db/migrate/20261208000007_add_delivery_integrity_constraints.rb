class AddDeliveryIntegrityConstraints < ActiveRecord::Migration[8.1]
  def change
    add_foreign_key :deliveries, :events,
      column: [ :application_id, :event_id ], primary_key: [ :application_id, :id ],
      name: :deliveries_event_tenant_fk, validate: false
    add_foreign_key :deliveries, :webhook_endpoints,
      column: [ :application_id, :webhook_endpoint_id ], primary_key: [ :application_id, :id ],
      name: :deliveries_endpoint_tenant_fk, validate: false
    add_check_constraint :events, "jsonb_typeof(payload) = 'object'", name: :events_payload_object, validate: false
    add_check_constraint :deliveries, "status IN ('pending', 'processing', 'delivered', 'failed')",
      name: :deliveries_valid_status, validate: false
    add_check_constraint :deliveries, "attempts_count BETWEEN 0 AND 2",
      name: :deliveries_valid_attempt_count, validate: false
  end
end
