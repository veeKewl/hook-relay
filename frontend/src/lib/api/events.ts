import { apiRequest } from '@/lib/api/http-client'
import type { Event, ItemResponse, ListResponse } from '@/lib/api/types'

export interface ListEventsParams {
  application_id?: string
  event_type?: string
  cursor?: string
  limit?: number
}

export function listEvents(params: ListEventsParams = {}): Promise<ListResponse<Event>> {
  const query = new URLSearchParams()
  if (params.application_id) query.set('application_id', params.application_id)
  if (params.event_type) query.set('event_type', params.event_type)
  if (params.cursor) query.set('cursor', params.cursor)
  if (params.limit) query.set('limit', String(params.limit))

  const qs = query.toString()
  return apiRequest<ListResponse<Event>>(`/events${qs ? `?${qs}` : ''}`)
}

export function getEvent(id: string): Promise<ItemResponse<Event>> {
  return apiRequest<ItemResponse<Event>>(`/events/${id}`)
}

export interface PublishEventPayload {
  type: string
  data: Record<string, unknown>
}

export function publishTestEvent(
  applicationId: string,
  payload: PublishEventPayload,
): Promise<ItemResponse<Event>> {
  return apiRequest<ItemResponse<Event>>(`/applications/${applicationId}/events`, {
    method: 'POST',
    body: payload,
  })
}
