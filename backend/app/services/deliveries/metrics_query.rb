module Deliveries
  class MetricsQuery
    COUNTS = [
      "COUNT(*)",
      "COUNT(*) FILTER (WHERE deliveries.status = 'delivered')",
      "COUNT(*) FILTER (WHERE deliveries.status = 'failed')",
      "COUNT(*) FILTER (WHERE deliveries.status = 'scheduled')"
    ].map { |sql| Arel.sql(sql) }.freeze
    DAY = Arel.sql("deliveries.created_at::date")
    # Use the delivery-attempt index for each scoped delivery. A broad join can
    # choose to scan the full attempt table even when only one tenant is selected.
    MEASURED_ATTEMPTS_JOIN = Arel.sql(<<~SQL.squish)
      JOIN LATERAL (
        SELECT SUM(delivery_attempts.duration_ms) AS duration_sum, COUNT(*) AS sample_count
        FROM delivery_attempts
        WHERE delivery_attempts.delivery_id = deliveries.id
          AND delivery_attempts.completed_at IS NOT NULL
          AND delivery_attempts.duration_ms IS NOT NULL
          AND delivery_attempts.http_status BETWEEN 200 AND 599
      ) AS timings ON TRUE
    SQL
    MEASUREMENTS = [ Arel.sql("SUM(timings.duration_sum)"),
      Arel.sql("COALESCE(SUM(timings.sample_count), 0)::bigint") ].freeze

    def initialize(filters)
      @filters = filters
      @cohort = filters.deliveries.where(created_at: filters.interval)
    end

    def summary
      consistent_snapshot do
        totals = measures(@cohort.pick(*COUNTS), measured(@cohort).pick(*MEASUREMENTS))
        buckets = @cohort.group(DAY).pluck(DAY, COUNTS[0], COUNTS[2]).to_h do |day, total, failed|
          [ day, [ total, failed ] ]
        end
        daily = (@filters.start_date..@filters.end_date).map do |date|
          total, failed = buckets.fetch(date, [ 0, 0 ])
          { date: date.iso8601, total_deliveries: total, failed_deliveries: failed }
        end
        recent_events = @filters.events.order(created_at: :desc, id: :desc).limit(10)
          .pluck(:id, :application_id, :event_type, :created_at).map do |id, application_id, event_type, time|
            { id:, application_id:, event_type:, created_at: time.iso8601 }
          end
        { start_date: @filters.start_date.iso8601, end_date: @filters.end_date.iso8601, totals:, daily:,
          recent_events: }
      end
    end

    def endpoints(workspace, cursor:, limit:)
      consistent_snapshot do
        page = ReadPage.new(workspace.webhook_endpoints.where(id: @cohort.reselect(:webhook_endpoint_id)),
          columns: %w[id], direction: "asc", context: [ workspace.id, "metric_endpoints", *@filters.keys ],
          cursor:, limit:).call
        endpoints = page.fetch(:data)
        selected = @cohort.where(webhook_endpoint_id: endpoints.map(&:id))
        by_endpoint = "deliveries.webhook_endpoint_id"
        totals = selected.group(by_endpoint).pluck(by_endpoint, *COUNTS).to_h { |id, *values| [ id, values ] }
        samples = measured(selected).group(by_endpoint).pluck(by_endpoint, *MEASUREMENTS)
          .to_h { |id, *values| [ id, values ] }
        page.merge(data: endpoints.map do |endpoint|
          measures(totals[endpoint.id], samples[endpoint.id]).merge(webhook_endpoint_id: endpoint.id,
            application_id: endpoint.application_id, endpoint_name: endpoint.name, endpoint_status: endpoint.status)
        end)
      end
    end

    private

    def consistent_snapshot(&block)
      Delivery.with_connection do |connection|
        if connection.transaction_open?
          block.call
        else
          Delivery.transaction(isolation: :repeatable_read, &block)
        end
      end
    end

    def measured(deliveries)
      deliveries.joins(MEASURED_ATTEMPTS_JOIN)
    end

    def measures(counts, timings)
      total, delivered, failed, scheduled = counts || [ 0, 0, 0, 0 ]
      sum, count = timings || [ nil, 0 ]
      {
        total_deliveries: total, successful_deliveries: delivered, failed_deliveries: failed,
        pending_retries: scheduled,
        success_rate_percent: delivered + failed > 0 ? (100.0 * delivered / (delivered + failed)) : nil,
        average_response_time_ms: count.positive? ? sum.to_f / count : nil, response_sample_count: count
      }
    end
  end
end
