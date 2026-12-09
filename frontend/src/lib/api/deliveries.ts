import { z } from 'zod'
import {
  deliveryDetailSchema,
  deliverySummarySchema,
  historyAttemptSchema,
  paginatedSchema,
  replayReceiptSchema,
  type EffectiveStatus,
} from '@/features/deliveries/schemas'
import { apiRequest } from '@/lib/api/http-client'

export interface ListDeliveriesParams {
  application_id?: string
  event_id?: string
  webhook_endpoint_id?: string
  status?: EffectiveStatus
  cursor?: string
  limit?: number
}

export function deliveryRead<T extends z.ZodType>(
  path: string,
  schema: T,
  filters: Readonly<Record<string, string | number | undefined>> = {},
): Promise<z.infer<T>> {
  const params = new URLSearchParams()
  for (const [key, value] of Object.entries(filters)) {
    if (value !== undefined && value !== '') params.set(key, String(value))
  }
  return apiRequest<unknown>(`${path}${params.size ? `?${params}` : ''}`, {
    version: 'v3',
  }).then((body) => schema.parse(body))
}

export function listDeliveries(params: ListDeliveriesParams = {}) {
  return deliveryRead('/deliveries', paginatedSchema(deliverySummarySchema), {
    ...params,
  })
}

export function getDelivery(id: string) {
  return deliveryRead(
    `/deliveries/${encodeURIComponent(id)}`,
    z.object({ data: deliveryDetailSchema }),
  )
}

export function listAttempts(id: string, cursor?: string) {
  return deliveryRead(
    `/deliveries/${encodeURIComponent(id)}/attempts`,
    paginatedSchema(historyAttemptSchema),
    { cursor },
  )
}

export function listReplayHistory(id: string, cursor?: string) {
  return deliveryRead(
    `/deliveries/${encodeURIComponent(id)}/replays`,
    paginatedSchema(replayReceiptSchema),
    { cursor },
  )
}
