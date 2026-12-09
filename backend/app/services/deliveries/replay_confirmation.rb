require "digest"

module Deliveries
  class ReplayConfirmation
    UUID = /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i

    class Conflict < StandardError; end
    class Invalid < StandardError; end

    def initialize(workspace)
      @workspace = workspace
    end

    def preview(ids)
      selected = deliveries(normalize_ids(ids, nonempty: true))
      confirmation_id = SecureRandom.uuid
      items = selected.map do |delivery|
        endpoint = delivery.webhook_endpoint
        changed = endpoint.destination_url != delivery.destination_url
        reason = ReplayEligibility.reason(delivery)
        {
          delivery_id: delivery.id, application_id: delivery.application_id, event_id: delivery.event_id,
          event_type: delivery.event.event_type, webhook_endpoint_id: endpoint.id, endpoint_name: endpoint.name,
          original_origin: DestinationSafety.origin(delivery.destination_url),
          target_origin: DestinationSafety.origin(endpoint.destination_url),
          destination_changed: changed, eligibility: { eligible: reason.nil?, reason: Diagnostics.reason(reason) }
        }
      end

      bounds = selected.map do |delivery|
        [ delivery.id, delivery.failure_generation, delivery.webhook_endpoint.destination_revision ]
      end
      changed = items.select { |entry| entry[:destination_changed] }.pluck(:delivery_id)
      claims = { "workspace_id" => @workspace.id, "confirmation_id" => confirmation_id, "items" => bounds,
        "changed" => changed }
      { confirmation_id:, confirmation_token: verifier.generate(claims), items: }
    end

    def register(id, token, acknowledgments)
      raise Invalid, "Supply a valid confirmation" unless id.is_a?(String) && id.match?(UUID) &&
        token.is_a?(String) && token.bytesize.between?(1, 16_384)

      changed_ack = normalize_ids(acknowledgments)
      digest = Digest::SHA256.hexdigest(JSON.generate([ token, changed_ack ]))
      @workspace.with_lock do
        registered = relation.where(confirmation_id: id).order(:delivery_id).to_a
        if registered.any?
          deliveries(registered.map(&:delivery_id))
          unless registered.first.confirmation_digest == digest
            raise Conflict, "The original confirmation must be resubmitted unchanged"
          end

          next registered.map(&:id)
        end

        claims = verifier.verified(token)
        unless claims && claims["workspace_id"] == @workspace.id && claims["confirmation_id"] == id
          raise Invalid, "Review the selected deliveries again"
        end
        raise Invalid, "Acknowledge each changed destination" unless claims.fetch("changed").sort == changed_ack

        bounds = claims.fetch("items").index_by(&:first)
        deliveries(bounds.keys).map do |delivery|
          _delivery_id, generation, revision = bounds.fetch(delivery.id)
          relation.create!(delivery:, application_id: delivery.application_id, confirmation_id: id,
            confirmation_digest: digest, expected_failure_generation: generation, expected_endpoint_revision: revision,
            destination_change_acknowledged: changed_ack.include?(delivery.id)).id
        end
      end
    end

    private

    def relation
      DeliveryReplayItem.where(workspace_id: @workspace.id)
    end

    def verifier
      Rails.application.message_verifier("delivery-replay-confirmation")
    end

    def normalize_ids(ids, nonempty: false)
      unless ids.is_a?(Array) && ids.size <= 50 && (!nonempty || ids.any?) &&
          ids.all? { |id| id.is_a?(String) && id.match?(UUID) }
        raise Invalid, "Select up to 50 distinct delivery IDs"
      end

      normalized = ids.map(&:downcase)
      raise Invalid, "Select distinct delivery IDs" unless normalized.uniq.size == normalized.size

      normalized.sort
    end

    def deliveries(ids)
      rows = @workspace.deliveries.where(id: ids).includes(:application, :event, :webhook_endpoint).order(:id).to_a
      raise ActiveRecord::RecordNotFound unless rows.size == ids.size

      rows
    end
  end
end
