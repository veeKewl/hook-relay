module Events
  module ReceiptBackfill
    BATCH_SIZE = 200

    def self.run(now: Time.current)
      added = 0
      missing_receipts(now).in_batches(of: BATCH_SIZE) do |batch|
        batch.each do |candidate|
          candidate.application.with_lock do
            event = Event.find_by(id: candidate.id)
            next unless event&.idempotency_key && !PublishReceipt.exists?(event_id: event.id)

            raise "An unexpired event payload is missing its receipt" if event.payload_expired_at?

            PublishReceipt.record!(event)
            added += 1
          end
        end
      end
      added
    end

    def self.verify!(now: Time.current)
      raise "Unexpired events are missing publish receipts" if missing_receipts(now).exists?

      verified = 0
      PublishReceipt.where("expires_at > ?", now).includes(:event).find_each(batch_size: BATCH_SIZE) do |receipt|
        event = receipt.event
        unless event.created_at == receipt.accepted_at && event.idempotency_key == receipt.idempotency_key &&
            (event.payload_expired_at? || receipt.equivalent?(event.event_type, event.payload))
          raise "Publish receipt parity failed"
        end

        verified += 1
      end
      verified
    end

    def self.missing_receipts(now)
      Event.where.not(idempotency_key: nil).where("created_at > ?", now - PublishReceipt::WINDOW)
        .where.not(id: PublishReceipt.select(:event_id))
    end
    private_class_method :missing_receipts
  end
end
