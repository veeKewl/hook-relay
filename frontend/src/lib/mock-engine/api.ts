/**
 * Mock service layer. Every export here mirrors a future `/api/v1` Rails
 * endpoint (same shape, same async contract) so the UI and TanStack Query
 * hooks can be pointed at real HTTP calls later without changing callers.
 * Nothing in this module ever performs a real network request — delivery
 * outcomes are simulated by `delivery-simulator.ts` and `scheduler.ts`.
 */
import type {
  ApiKey,
  Application,
  Delivery,
  Endpoint,
  HookEvent,
  WorkspaceSettings,
} from '@/lib/types'
import {
  createApiKeySchema,
  createApplicationSchema,
  createEndpointSchema,
  publishEventSchema,
  workspaceSettingsSchema,
  type CreateApiKeyInput,
  type CreateApplicationInput,
  type CreateEndpointInput,
  type PublishEventInput,
  type WorkspaceSettingsInput,
} from '@/lib/schemas'
import { store, loadWorkspaceSettings, saveWorkspaceSettings } from '@/lib/mock-engine/db'
import { generateId } from '@/lib/mock-engine/id'
import {
  scheduleDelivery,
  replayDelivery as replayDeliveryAttempt,
} from '@/lib/mock-engine/scheduler'

function latency(min = 150, max = 400): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, min + Math.random() * (max - min)))
}

// --- Applications ----------------------------------------------------------

export async function listApplications(): Promise<Application[]> {
  await latency()
  return [...store.applications].sort((a, b) => b.createdAt.localeCompare(a.createdAt))
}

export async function getApplication(id: string): Promise<Application | undefined> {
  await latency()
  return store.applications.find((a) => a.id === id)
}

export async function createApplication(
  input: CreateApplicationInput,
): Promise<Application> {
  const parsed = createApplicationSchema.parse(input)
  await latency()
  const application: Application = {
    id: generateId('app'),
    name: parsed.name,
    description: parsed.description,
    createdAt: new Date().toISOString(),
  }
  store.setApplications([application, ...store.applications])
  return application
}

// --- Endpoints ---------------------------------------------------------------

export async function listEndpoints(applicationId?: string): Promise<Endpoint[]> {
  await latency()
  const all = [...store.endpoints].sort((a, b) => b.createdAt.localeCompare(a.createdAt))
  return applicationId ? all.filter((e) => e.applicationId === applicationId) : all
}

export async function createEndpoint(input: CreateEndpointInput): Promise<Endpoint> {
  const parsed = createEndpointSchema.parse(input)
  await latency()
  const endpoint: Endpoint = {
    id: generateId('end'),
    applicationId: parsed.applicationId,
    url: parsed.url,
    description: parsed.description,
    subscribedEvents: parsed.subscribedEvents,
    simulatedBehavior: parsed.simulatedBehavior,
    active: true,
    createdAt: new Date().toISOString(),
  }
  store.setEndpoints([endpoint, ...store.endpoints])
  return endpoint
}

export async function updateEndpoint(
  id: string,
  input: CreateEndpointInput,
): Promise<Endpoint> {
  const parsed = createEndpointSchema.parse(input)
  await latency()
  let updated: Endpoint | undefined
  const next = store.endpoints.map(function updateMatchingEndpoint(e) {
    if (e.id !== id) return e
    updated = { ...e, ...parsed }
    return updated
  })
  store.setEndpoints(next)
  if (!updated) throw new Error('Endpoint not found')
  return updated
}

export async function setEndpointActive(id: string, active: boolean): Promise<void> {
  await latency(80, 150)
  store.setEndpoints(store.endpoints.map((e) => (e.id === id ? { ...e, active } : e)))
}

// --- Events --------------------------------------------------------------

export async function listEvents(applicationId?: string): Promise<HookEvent[]> {
  await latency()
  const all = [...store.events].sort((a, b) => b.createdAt.localeCompare(a.createdAt))
  return applicationId ? all.filter((e) => e.applicationId === applicationId) : all
}

export async function publishEvent(
  input: PublishEventInput,
): Promise<{ event: HookEvent; deliveries: Delivery[] }> {
  const parsed = publishEventSchema.parse(input)
  await latency(200, 500)

  const event: HookEvent = {
    id: generateId('evt'),
    applicationId: parsed.applicationId,
    type: parsed.type,
    payload: JSON.parse(parsed.payload),
    createdAt: new Date().toISOString(),
  }
  store.setEvents([event, ...store.events])

  const matchingEndpoints = store.endpoints.filter(
    (e) =>
      e.applicationId === parsed.applicationId &&
      e.active &&
      e.subscribedEvents.includes(parsed.type),
  )

  const deliveries: Delivery[] = matchingEndpoints.map((endpoint) => ({
    id: generateId('del'),
    eventId: event.id,
    endpointId: endpoint.id,
    applicationId: parsed.applicationId,
    status: 'pending',
    attempts: [],
    nextRetryAt: new Date().toISOString(),
    createdAt: event.createdAt,
    updatedAt: event.createdAt,
  }))

  store.setDeliveries([...deliveries, ...store.deliveries])
  for (const delivery of deliveries) {
    scheduleDelivery(delivery.id)
  }

  return { event, deliveries }
}

// --- Deliveries ------------------------------------------------------------

export interface DeliveryFilters {
  applicationId?: string
  endpointId?: string
  status?: Delivery['status']
}

export async function listDeliveries(filters: DeliveryFilters = {}): Promise<Delivery[]> {
  await latency()
  let all = [...store.deliveries].sort((a, b) => b.createdAt.localeCompare(a.createdAt))
  if (filters.applicationId)
    all = all.filter((d) => d.applicationId === filters.applicationId)
  if (filters.endpointId) all = all.filter((d) => d.endpointId === filters.endpointId)
  if (filters.status) all = all.filter((d) => d.status === filters.status)
  return all
}

export async function getDelivery(id: string): Promise<Delivery | undefined> {
  await latency(80, 150)
  return store.deliveries.find((d) => d.id === id)
}

export async function replayDelivery(id: string): Promise<void> {
  await latency(120, 250)
  replayDeliveryAttempt(id)
}

// --- API keys ----------------------------------------------------------------

export async function listApiKeys(): Promise<ApiKey[]> {
  await latency()
  return [...store.apiKeys].sort((a, b) => b.createdAt.localeCompare(a.createdAt))
}

export async function createApiKey(input: CreateApiKeyInput): Promise<ApiKey> {
  const parsed = createApiKeySchema.parse(input)
  await latency()
  const prefix = `hr_live_${Math.random().toString(36).slice(2, 6)}`
  const key: ApiKey = {
    id: generateId('key'),
    label: parsed.label,
    prefix,
    secret: `${prefix}_${Math.random().toString(36).slice(2, 10)}${Math.random().toString(36).slice(2, 10)}`,
    createdAt: new Date().toISOString(),
    lastUsedAt: null,
    revoked: false,
  }
  store.setApiKeys([key, ...store.apiKeys])
  return key
}

export async function revokeApiKey(id: string): Promise<void> {
  await latency(100, 200)
  store.setApiKeys(store.apiKeys.map((k) => (k.id === id ? { ...k, revoked: true } : k)))
}

// --- Settings ----------------------------------------------------------------

export async function getWorkspaceSettings(): Promise<WorkspaceSettings> {
  await latency(50, 120)
  return loadWorkspaceSettings()
}

export async function updateWorkspaceSettings(
  input: WorkspaceSettingsInput,
): Promise<WorkspaceSettings> {
  const parsed = workspaceSettingsSchema.parse(input)
  await latency()
  saveWorkspaceSettings(parsed)
  return parsed
}
