import type {
  ApiKey,
  Application,
  Delivery,
  Endpoint,
  HookEvent,
  WorkspaceSettings,
} from '@/lib/types'
import { generateSeedData } from '@/lib/mock-engine/seed'
import {
  loadCollection,
  loadValue,
  saveCollection,
  saveValue,
} from '@/lib/mock-engine/storage'

interface Database {
  applications: Application[]
  endpoints: Endpoint[]
  events: HookEvent[]
  deliveries: Delivery[]
  apiKeys: ApiKey[]
}

const SEED_VERSION_KEY = 'seed-version'
const CURRENT_SEED_VERSION = 2

function loadDatabase(): Database {
  const seededVersion = loadValue<number>(SEED_VERSION_KEY, 0)

  if (seededVersion !== CURRENT_SEED_VERSION) {
    const seed = generateSeedData()
    saveCollection('applications', seed.applications)
    saveCollection('endpoints', seed.endpoints)
    saveCollection('events', seed.events)
    saveCollection('deliveries', seed.deliveries)
    saveCollection('api-keys', seed.apiKeys)
    saveValue(SEED_VERSION_KEY, CURRENT_SEED_VERSION)
    return {
      applications: seed.applications,
      endpoints: seed.endpoints,
      events: seed.events,
      deliveries: seed.deliveries,
      apiKeys: seed.apiKeys,
    }
  }

  return {
    applications: loadCollection<Application>('applications', []),
    endpoints: loadCollection<Endpoint>('endpoints', []),
    events: loadCollection<HookEvent>('events', []),
    deliveries: loadCollection<Delivery>('deliveries', []),
    apiKeys: loadCollection<ApiKey>('api-keys', []),
  }
}

let db: Database | null = null

function getDb(): Database {
  if (!db) db = loadDatabase()
  return db
}

function persist(): void {
  if (!db) return
  saveCollection('applications', db.applications)
  saveCollection('endpoints', db.endpoints)
  saveCollection('events', db.events)
  saveCollection('deliveries', db.deliveries)
  saveCollection('api-keys', db.apiKeys)
}

export const store = {
  get applications() {
    return getDb().applications
  },
  get endpoints() {
    return getDb().endpoints
  },
  get events() {
    return getDb().events
  },
  get deliveries() {
    return getDb().deliveries
  },
  get apiKeys() {
    return getDb().apiKeys
  },
  setApplications(next: Application[]) {
    getDb().applications = next
    persist()
  },
  setEndpoints(next: Endpoint[]) {
    getDb().endpoints = next
    persist()
  },
  setEvents(next: HookEvent[]) {
    getDb().events = next
    persist()
  },
  setDeliveries(next: Delivery[]) {
    getDb().deliveries = next
    persist()
  },
  setApiKeys(next: ApiKey[]) {
    getDb().apiKeys = next
    persist()
  },
  reset() {
    db = null
    saveValue(SEED_VERSION_KEY, 0)
    getDb()
  },
}

export function loadWorkspaceSettings(): WorkspaceSettings {
  return loadValue<WorkspaceSettings>('workspace-settings', {
    workspaceName: 'HookRelay',
  })
}

export function saveWorkspaceSettings(settings: WorkspaceSettings): void {
  saveValue('workspace-settings', settings)
}
