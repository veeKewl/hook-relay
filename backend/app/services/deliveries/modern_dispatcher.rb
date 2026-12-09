module Deliveries
  class ModernDispatcher
    def initialize(delivery_id, application_id, generation)
      @work = ModernWork.new(delivery_id, application_id, generation)
    end

    def call
      attempt = @work.claim
      return unless attempt

      body, headers = @work.authorize(attempt)
      return unless body

      blocked = false
      closed = false
      request_started_at = nil
      result = SafeRequestClient.call(url: attempt.destination_url, body:, headers:, capture_excerpt: false,
        before_send: -> { !(blocked = @work.before_send_failure(attempt)) },
        on_close: lambda { |started_at|
          request_started_at = started_at
          closed = true
        })
      raise "Delivery transport did not confirm closure" unless closed

      complete(attempt, result, blocked: blocked || nil)
    rescue StandardError
      AttemptFinalizer.record_closure(attempt, request_started_at:) if closed
      raise
    end

    private

    def complete(attempt, result, blocked:)
      AttemptFinalizer.complete(attempt, result, blocked:)
    rescue ActiveRecord::ActiveRecordError
      AttemptFinalizer.complete(attempt, result, blocked:)
    end
  end
end
