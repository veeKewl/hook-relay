import {
  eventDetailSchema,
  eventItemSchema,
  eventListSchema,
  publishPayloadSchema,
} from '@/features/events/schemas'
import type { z } from 'zod'
import { apiRequest } from '@/lib/api/http-client'
import { isOperatorBuild } from '@/lib/api/runtime'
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
  return apiRequest<unknown>(`/events${qs ? `?${qs}` : ''}`, {
    version: isOperatorBuild() ? 'v4' : 'v1',
  }).then(eventListSchema.parse)
}

export function getEvent(id: string): Promise<z.infer<typeof eventDetailSchema>> {
  return apiRequest<unknown>(`/events/${encodeURIComponent(id)}`).then(
    eventDetailSchema.parse,
  )
}

export type PublishEventPayload = z.infer<typeof publishPayloadSchema>

export function publishTestEvent(
  applicationId: string,
  payload: PublishEventPayload,
): Promise<ItemResponse<Event>> {
  const { type, dataJson } = publishPayloadSchema.parse(payload)
  return apiRequest<unknown>(
    `/applications/${encodeURIComponent(applicationId)}/events`,
    {
      method: 'POST',
      // Serialize the event type but preserve the already-validated JSON object text.
      jsonBody: '{"type":' + JSON.stringify(type) + ',"data":' + dataJson + '}',
    },
  ).then(eventItemSchema.parse)
}
