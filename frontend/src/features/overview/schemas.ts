import { z } from 'zod'

const count = z.number().int().nonnegative()
export const countsSchema = z.object({
  total_deliveries: count,
  successful_deliveries: count,
  failed_deliveries: count,
  pending_retries: count,
  success_rate_percent: z.number().min(0).max(100).nullable(),
  average_response_time_ms: z.number().nonnegative().nullable(),
  response_sample_count: count,
})
export const endpointMetricsSchema = countsSchema.extend({
  webhook_endpoint_id: z.string(),
  application_id: z.string(),
  endpoint_name: z.string(),
  endpoint_status: z.enum(['active', 'disabled', 'archived']),
})
export const metricsSchema = z.object({
  start_date: z.iso.date(),
  end_date: z.iso.date(),
  totals: countsSchema,
  daily: z.array(
    z.object({ date: z.iso.date(), total_deliveries: count, failed_deliveries: count }),
  ),
  recent_events: z.array(
    z.object({
      id: z.string(),
      application_id: z.string(),
      event_type: z.string(),
      created_at: z.iso.datetime({ offset: true }),
    }),
  ),
})
export type Counts = z.infer<typeof countsSchema>
export type EndpointMetrics = z.infer<typeof endpointMetricsSchema>
export type Metrics = z.infer<typeof metricsSchema>
