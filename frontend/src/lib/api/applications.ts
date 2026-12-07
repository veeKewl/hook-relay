import { apiRequest } from '@/lib/api/http-client'
import type { Application, ItemResponse, ListResponse } from '@/lib/api/types'

export interface ListApplicationsParams {
  q?: string
  status?: 'active' | 'archived'
  environment?: Application['environment']
  cursor?: string
  limit?: number
}

export function listApplications(
  params: ListApplicationsParams = {},
): Promise<ListResponse<Application>> {
  const query = new URLSearchParams()
  if (params.q) query.set('q', params.q)
  if (params.status) query.set('status', params.status)
  if (params.environment) query.set('environment', params.environment)
  if (params.cursor) query.set('cursor', params.cursor)
  if (params.limit) query.set('limit', String(params.limit))

  const qs = query.toString()
  return apiRequest<ListResponse<Application>>(`/applications${qs ? `?${qs}` : ''}`)
}

export function getApplication(id: string): Promise<ItemResponse<Application>> {
  return apiRequest<ItemResponse<Application>>(`/applications/${id}`)
}

export interface CreateApplicationPayload {
  name: string
  description?: string
  environment?: Application['environment']
  supported_event_types?: string[] | null
}

export function createApplication(
  payload: CreateApplicationPayload,
): Promise<ItemResponse<Application>> {
  return apiRequest<ItemResponse<Application>>('/applications', {
    method: 'POST',
    body: payload,
  })
}

export type UpdateApplicationPayload = Partial<CreateApplicationPayload>

export function updateApplication(
  id: string,
  payload: UpdateApplicationPayload,
): Promise<ItemResponse<Application>> {
  return apiRequest<ItemResponse<Application>>(`/applications/${id}`, {
    method: 'PATCH',
    body: payload,
  })
}

export function archiveApplication(id: string): Promise<ItemResponse<Application>> {
  return apiRequest<ItemResponse<Application>>(`/applications/${id}/archive`, {
    method: 'POST',
  })
}

export function restoreApplication(id: string): Promise<ItemResponse<Application>> {
  return apiRequest<ItemResponse<Application>>(`/applications/${id}/restore`, {
    method: 'POST',
  })
}
