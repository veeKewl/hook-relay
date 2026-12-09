import { z } from 'zod'

export const deliveryStatusSchema = z.enum([
  'pending',
  'processing',
  'delivered',
  'failed',
])

const attemptSchema = z.object({
  id: z.string(),
  attempt_number: z.number().int().positive(),
  destination_origin: z.url().nullable(),
  outcome: z.enum(['delivered', 'failed']).nullable(),
  http_status: z.number().int().min(200).max(599).nullable(),
  duration_ms: z.number().nonnegative().nullable(),
  error_category: z.string().nullable(),
  started_at: z.iso.datetime({ offset: true }),
  request_started_at: z.iso.datetime({ offset: true }).nullish(),
  completed_at: z.iso.datetime({ offset: true }).nullable(),
})

const deliverySchema = z.object({
  id: z.string(),
  event_id: z.string(),
  webhook_endpoint_id: z.string(),
  application_id: z.string(),
  status: deliveryStatusSchema,
  destination_origin: z.url().nullable(),
  attempts: z.array(attemptSchema),
  created_at: z.iso.datetime({ offset: true }),
  updated_at: z.iso.datetime({ offset: true }),
})

export const deliveryItemSchema = z.object({ data: deliverySchema })
export const deliveryListSchema = z.object({
  data: z.array(deliverySchema),
  meta: z.object({
    next_cursor: z.string().nullable(),
    limit: z.number().int().positive(),
  }),
})

export type Delivery = z.infer<typeof deliverySchema>
export type DeliveryAttempt = z.infer<typeof attemptSchema>

export const effectiveStatusSchema = deliveryStatusSchema.or(z.literal('scheduled'))
export type EffectiveStatus = z.infer<typeof effectiveStatusSchema>

const time = z.iso.datetime({ offset: true })
export const reasonSchema = z.object({ code: z.string(), message: z.string() })
export const eligibilitySchema = z.object({
  eligible: z.boolean(),
  reason: reasonSchema.nullable(),
})
export const replayReceiptSchema = z.object({
  id: z.string(),
  delivery_id: z.string(),
  admission_status: z.enum(['accepted', 'refused']),
  result_at: time,
  refusal_reason: reasonSchema.nullable(),
  accepted_at: time.optional(),
  initiator_workspace_id: z.string().optional(),
  execution_status: z
    .enum(['queued', 'processing', 'delivered', 'failed', 'canceled'])
    .nullish(),
  execution_failure_reason: reasonSchema.nullish(),
})
export type ReplayReceipt = z.infer<typeof replayReceiptSchema>

export const deliverySummarySchema = deliverySchema.omit({ attempts: true }).extend({
  status: effectiveStatusSchema,
  event_type: z.string(),
  endpoint_name: z.string().nullish(),
  attempts_count: z.number().int().nonnegative(),
  next_retry_at: time.nullable(),
  last_terminal_failed_at: time.nullable(),
  last_failure_reason: reasonSchema.nullable(),
  replay_eligibility: eligibilitySchema,
})
export const deliveryDetailSchema = deliverySummarySchema.extend({
  latest_replay: replayReceiptSchema.nullable(),
})
export const historyAttemptSchema = attemptSchema.omit({ outcome: true }).extend({
  origin: z.enum(['initial', 'automatic_retry', 'manual_replay']),
  interruption_recovery: z.boolean(),
  replay_item_id: z.string().nullable(),
  status: z.enum(['processing', 'delivered', 'failed', 'interrupted']),
  error_detail: z.string().nullable(),
  scheduled_retry_at: time.nullable(),
})

export type DeliverySummary = z.infer<typeof deliverySummarySchema>
export type HistoryAttempt = z.infer<typeof historyAttemptSchema>

export function paginatedSchema<T extends z.ZodType>(item: T) {
  return z.object({ data: z.array(item), meta: deliveryListSchema.shape.meta })
}
