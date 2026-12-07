import { deliveryItemSchema, deliveryListSchema } from '@/features/deliveries/schemas'
import { apiRequest } from '@/lib/api/http-client'
import type {
  Delivery,
  DeliveryStatus,
  ItemResponse,
  ListResponse,
} from '@/lib/api/types'

export interface ListDeliveriesParams {
  application_id?: string
  event_id?: string
  webhook_endpoint_id?: string
  status?: DeliveryStatus
  cursor?: string
  limit?: number
}

export function listDeliveries(
  params: ListDeliveriesParams = {},
): Promise<ListResponse<Delivery>> {
  const query = new URLSearchParams()
  if (params.application_id) query.set('application_id', params.application_id)
  if (params.event_id) query.set('event_id', params.event_id)
  if (params.webhook_endpoint_id)
    query.set('webhook_endpoint_id', params.webhook_endpoint_id)
  if (params.status) query.set('status', params.status)
  if (params.cursor) query.set('cursor', params.cursor)
  if (params.limit) query.set('limit', String(params.limit))

  const qs = query.toString()
  return apiRequest<unknown>(`/deliveries${qs ? `?${qs}` : ''}`, { version: 'v2' }).then(
    deliveryListSchema.parse,
  )
}

export function getDelivery(id: string): Promise<ItemResponse<Delivery>> {
  return apiRequest<unknown>(`/deliveries/${encodeURIComponent(id)}`, {
    version: 'v2',
  }).then(deliveryItemSchema.parse)
}
