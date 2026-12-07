export type ApplicationEnvironment = 'development' | 'staging' | 'production'
export type ApplicationStatus = 'active' | 'archived'

export interface Application {
  id: string
  name: string
  description: string | null
  environment: ApplicationEnvironment
  status: ApplicationStatus
  supported_event_types: string[] | null
  created_at: string
  updated_at: string
  archived_at: string | null
}

export type EndpointStatus = 'active' | 'disabled' | 'archived'

export interface WebhookEndpoint {
  id: string
  application_id: string
  name: string
  destination_url: string
  description: string | null
  status: EndpointStatus
  signing_secret_prefix: string
  secret_rotated_at: string
  needs_secret_rotation: boolean
  subscribed_event_types: EventSubscription[]
  created_at: string
  updated_at: string
}

export interface WebhookEndpointWithSecret extends WebhookEndpoint {
  signing_secret: string
}

export interface EventSubscription {
  id: string
  event_type: string
  created_at: string
}

export interface Event {
  id: string
  application_id: string
  event_type: string
  payload: Record<string, unknown>
  idempotency_key: string | null
  created_at: string
  deliveries: Array<{ id: string; webhook_endpoint_id: string; status: DeliveryStatus }>
}

export type { Delivery, DeliveryAttempt } from '@/features/deliveries/schemas'

export type DeliveryStatus = 'pending' | 'processing' | 'delivered' | 'failed'

export interface ApplicationApiKey {
  id: string
  application_id: string
  label: string
  display_prefix: string
  revoked_at: string | null
  created_at: string
}

export interface ApplicationApiKeyWithToken extends ApplicationApiKey {
  api_key: string
}

export interface ApiErrorShape {
  error: {
    code: string
    message: string
    details?: Record<string, string[]>
  }
}

export interface ListMeta {
  next_cursor: string | null
  limit: number
}

export interface ListResponse<T> {
  data: T[]
  meta: ListMeta
}

export interface ItemResponse<T> {
  data: T
  /** Present alongside `data` only for the archive/restore no-op cases (already_archived/already_active). */
  error?: { code: string; message: string }
}
