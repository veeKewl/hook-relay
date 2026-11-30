export type EventType =
  | 'order.created'
  | 'order.updated'
  | 'order.cancelled'
  | 'payment.succeeded'
  | 'payment.failed'
  | 'invoice.paid'
  | 'customer.created'
  | 'subscription.updated'

export const EVENT_TYPES: EventType[] = [
  'order.created',
  'order.updated',
  'order.cancelled',
  'payment.succeeded',
  'payment.failed',
  'invoice.paid',
  'customer.created',
  'subscription.updated',
]

export type SimulatedBehavior = 'reliable' | 'flaky' | 'slow' | 'down'

export interface Application {
  id: string
  name: string
  description: string
  createdAt: string
}

export interface Endpoint {
  id: string
  applicationId: string
  url: string
  description: string
  subscribedEvents: EventType[]
  simulatedBehavior: SimulatedBehavior
  active: boolean
  createdAt: string
}

export interface HookEvent {
  id: string
  applicationId: string
  type: EventType
  payload: Record<string, unknown>
  createdAt: string
}

export type AttemptStatus = 'succeeded' | 'failed' | 'pending'

export interface DeliveryAttempt {
  id: string
  attemptNumber: number
  status: AttemptStatus
  httpStatus: number | null
  requestHeaders: Record<string, string>
  requestBody: Record<string, unknown>
  responseBody: string | null
  latencyMs: number | null
  errorReason: string | null
  attemptedAt: string
}

export type DeliveryStatus = 'delivered' | 'failed' | 'retrying' | 'pending'

export interface Delivery {
  id: string
  eventId: string
  endpointId: string
  applicationId: string
  status: DeliveryStatus
  attempts: DeliveryAttempt[]
  nextRetryAt: string | null
  createdAt: string
  updatedAt: string
}

export interface ApiKey {
  id: string
  label: string
  prefix: string
  secret: string
  createdAt: string
  lastUsedAt: string | null
  revoked: boolean
}

export interface WorkspaceSettings {
  workspaceName: string
}
