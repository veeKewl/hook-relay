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
