import { z } from 'zod'
import { apiRequest } from './http-client'
import { eligibilitySchema, replayReceiptSchema } from '@/features/deliveries/schemas'

const previewSchema = z.object({
  confirmation_id: z.string(),
  confirmation_token: z.string(),
  items: z.array(
    z.object({
      delivery_id: z.string(),
      application_id: z.string(),
      event_id: z.string(),
      event_type: z.string(),
      webhook_endpoint_id: z.string(),
      endpoint_name: z.string(),
      original_origin: z.url().nullable(),
      target_origin: z.url().nullable(),
      destination_changed: z.boolean(),
      eligibility: eligibilitySchema,
    }),
  ),
})
export type ReplayPreview = z.infer<typeof previewSchema>
const previewEnvelope = z.object({ data: previewSchema })
const confirmEnvelope = z.object({
  data: z.object({ confirmation_id: z.string(), items: z.array(replayReceiptSchema) }),
})

export async function previewReplay(ids: string[]) {
  return previewEnvelope.parse(
    await apiRequest<unknown>('/delivery_replays/preview', {
      method: 'POST',
      version: 'v3',
      body: { delivery_ids: ids },
    }),
  ).data
}

export async function confirmReplay(preview: ReplayPreview, acknowledged: string[]) {
  return confirmEnvelope.parse(
    await apiRequest<unknown>('/delivery_replays', {
      method: 'POST',
      version: 'v3',
      body: {
        confirmation_id: preview.confirmation_id,
        confirmation_token: preview.confirmation_token,
        acknowledged_destination_change_ids: acknowledged,
      },
    }),
  ).data
}
