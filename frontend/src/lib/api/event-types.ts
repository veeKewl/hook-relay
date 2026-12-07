import { apiRequest } from '@/lib/api/http-client'

export function getEventTypes(): Promise<{ data: string[] }> {
  return apiRequest<{ data: string[] }>('/event_types')
}
