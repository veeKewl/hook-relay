import { z } from 'zod'
import {
  deliveryStatusSchema,
  effectiveStatusSchema,
} from '@/features/deliveries/schemas'

const jsonObjectTextSchema = z.string().refine(
  (value) => {
    try {
      const parsed: unknown = JSON.parse(value)
      return typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed)
    } catch {
      return false
    }
  },
  { message: 'Payload must be a valid JSON object' },
)

export const publishTestEventSchema = z.object({
  application_id: z.string().min(1, 'Select an application'),
  type: z.string().min(1, 'Select an event type'),
  payload: jsonObjectTextSchema,
})

export type PublishTestEventInput = z.infer<typeof publishTestEventSchema>

const eventSchema = z.object({
  id: z.string(),
  application_id: z.string(),
  event_type: z.string(),
  payload: z.record(z.string(), z.unknown()),
  payload_expired_at: z.iso.datetime({ offset: true }).nullish(),
  idempotency_key: z.string().nullable(),
  created_at: z.iso.datetime({ offset: true }),
  deliveries: z.array(
    z.object({
      id: z.string(),
      webhook_endpoint_id: z.string(),
      status: deliveryStatusSchema,
      effective_status: effectiveStatusSchema.optional(),
      next_retry_at: z.iso.datetime({ offset: true }).nullish(),
      last_failure_reason: z.string().nullish(),
    }),
  ),
})
export const eventItemSchema = z.object({ data: eventSchema })
export const eventDetailSchema = z.object({
  data: eventSchema.extend({ payload_json: jsonObjectTextSchema }),
})
export const eventListSchema = z.object({
  data: z.array(eventSchema),
  meta: z.object({
    next_cursor: z.string().nullable(),
    limit: z.number().int().positive(),
  }),
})
export const publishPayloadSchema = z.object({
  type: z.string().min(1),
  dataJson: jsonObjectTextSchema,
})
