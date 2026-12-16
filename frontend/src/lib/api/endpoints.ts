import { apiRequest } from '@/lib/api/http-client'
import { isOperatorBuild } from '@/lib/api/runtime'
import type {
  EventSubscription,
  ItemResponse,
  ListResponse,
  WebhookEndpoint,
  WebhookEndpointWithSecret,
} from '@/lib/api/types'

export interface ListEndpointsParams {
  q?: string
  application_id?: string
  status?: WebhookEndpoint['status']
  cursor?: string
  limit?: number
}

export function listEndpoints(
  params: ListEndpointsParams = {},
): Promise<ListResponse<WebhookEndpoint>> {
  const query = new URLSearchParams()
  if (params.q) query.set('q', params.q)
  if (params.application_id) query.set('application_id', params.application_id)
  if (params.status) query.set('status', params.status)
  if (params.cursor) query.set('cursor', params.cursor)
  if (params.limit) query.set('limit', String(params.limit))

  const qs = query.toString()
  return apiRequest<ListResponse<WebhookEndpoint>>(`/endpoints${qs ? `?${qs}` : ''}`, {
    version: isOperatorBuild() ? 'v4' : 'v1',
  })
}

export type UpdateEndpointPayload = Partial<{
  name: string
  destination_url: string
  description: string
  status: WebhookEndpoint['status']
}>

export function updateEndpoint(
  id: string,
  payload: UpdateEndpointPayload,
): Promise<ItemResponse<WebhookEndpoint>> {
  return apiRequest<ItemResponse<WebhookEndpoint>>(`/endpoints/${id}`, {
    method: 'PATCH',
    body: payload,
  })
}

export function rotateEndpointSecret(
  id: string,
): Promise<ItemResponse<WebhookEndpointWithSecret>> {
  return apiRequest<ItemResponse<WebhookEndpointWithSecret>>(
    `/endpoints/${id}/rotate_secret`,
    {
      method: 'POST',
    },
  )
}

export interface CreateEndpointPayload {
  application_id: string
  name: string
  destination_url: string
  description?: string
  status?: WebhookEndpoint['status']
  event_types?: string[]
}

export function createEndpoint(
  payload: CreateEndpointPayload,
): Promise<ItemResponse<WebhookEndpointWithSecret>> {
  return apiRequest<ItemResponse<WebhookEndpointWithSecret>>('/endpoints', {
    method: 'POST',
    body: payload,
  })
}

export function getEndpoint(id: string): Promise<ItemResponse<WebhookEndpoint>> {
  return apiRequest<ItemResponse<WebhookEndpoint>>(`/endpoints/${id}`)
}

export function createEventSubscription(
  endpointId: string,
  eventType: string,
): Promise<
  ItemResponse<EventSubscription> & { error?: { code: string; message: string } }
> {
  return apiRequest(`/endpoints/${endpointId}/event_subscriptions`, {
    method: 'POST',
    body: { event_type: eventType },
  })
}

export function deleteEventSubscription(
  endpointId: string,
  subscriptionId: string,
): Promise<{ data: { id: string; deleted: boolean } }> {
  return apiRequest(`/endpoints/${endpointId}/event_subscriptions/${subscriptionId}`, {
    method: 'DELETE',
  })
}
