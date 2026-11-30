import {
  EVENT_TYPES,
  type Application,
  type ApiKey,
  type Delivery,
  type Endpoint,
  type HookEvent,
} from '@/lib/types'
import { generateId } from '@/lib/mock-engine/id'
import {
  MAX_ATTEMPTS,
  retryDelayMs,
  simulateAttempt,
} from '@/lib/mock-engine/delivery-simulator'

function isoMinutesAgo(minutes: number): string {
  return new Date(Date.now() - minutes * 60_000).toISOString()
}

function pick<T>(arr: T[]): T {
  return arr[Math.floor(Math.random() * arr.length)]
}

function buildPayload(type: string, seedNumber: number): Record<string, unknown> {
  const base = {
    id: `evt_${seedNumber}`,
    type,
    created: isoMinutesAgo(0),
  }
  if (type.startsWith('order')) {
    return {
      ...base,
      data: {
        order_id: `ord_${1000 + seedNumber}`,
        amount: 1200 + seedNumber * 37,
        currency: 'usd',
      },
    }
  }
  if (type.startsWith('payment')) {
    return {
      ...base,
      data: { payment_id: `pay_${2000 + seedNumber}`, amount: 4900, currency: 'usd' },
    }
  }
  if (type.startsWith('invoice')) {
    return { ...base, data: { invoice_id: `inv_${3000 + seedNumber}`, amount_due: 0 } }
  }
  if (type.startsWith('customer')) {
    return {
      ...base,
      data: {
        customer_id: `cus_${4000 + seedNumber}`,
        email: `user${seedNumber}@example.com`,
      },
    }
  }
  return {
    ...base,
    data: { subscription_id: `sub_${5000 + seedNumber}`, status: 'active' },
  }
}

export function generateSeedData(): {
  applications: Application[]
  endpoints: Endpoint[]
  events: HookEvent[]
  deliveries: Delivery[]
  apiKeys: ApiKey[]
} {
  const applications: Application[] = [
    {
      id: generateId('app'),
      name: 'Storefront',
      description: 'Primary e-commerce storefront and checkout',
      createdAt: isoMinutesAgo(60 * 24 * 40),
    },
    {
      id: generateId('app'),
      name: 'Billing Service',
      description: 'Subscription billing and invoicing',
      createdAt: isoMinutesAgo(60 * 24 * 22),
    },
  ]

  const endpoints: Endpoint[] = [
    {
      id: generateId('end'),
      applicationId: applications[0].id,
      url: 'https://api.partner-crm.example.com/webhooks/hookrelay',
      description: 'Partner CRM sync',
      subscribedEvents: ['order.created', 'order.updated', 'order.cancelled'],
      simulatedBehavior: 'reliable',
      active: true,
      createdAt: isoMinutesAgo(60 * 24 * 38),
    },
    {
      id: generateId('end'),
      applicationId: applications[0].id,
      url: 'https://hooks.analytics-tool.example.com/ingest',
      description: 'Analytics ingestion',
      subscribedEvents: ['order.created', 'customer.created'],
      simulatedBehavior: 'flaky',
      active: true,
      createdAt: isoMinutesAgo(60 * 24 * 30),
    },
    {
      id: generateId('end'),
      applicationId: applications[1].id,
      url: 'https://api.finance-ops.example.com/hooks/billing',
      description: 'Finance ops ledger sync',
      subscribedEvents: ['payment.succeeded', 'payment.failed', 'invoice.paid'],
      simulatedBehavior: 'slow',
      active: true,
      createdAt: isoMinutesAgo(60 * 24 * 20),
    },
    {
      id: generateId('end'),
      applicationId: applications[1].id,
      url: 'https://legacy.internal-tool.example.com/webhook',
      description: 'Legacy internal tool (being retired)',
      subscribedEvents: ['subscription.updated'],
      simulatedBehavior: 'down',
      active: true,
      createdAt: isoMinutesAgo(60 * 24 * 15),
    },
  ]

  const events: HookEvent[] = []
  const deliveries: Delivery[] = []

  let seedNumber = 1
  const totalEvents = 90

  for (let i = 0; i < totalEvents; i++) {
    const application = pick(applications)
    const applicationEndpoints = endpoints.filter(
      (e) => e.applicationId === application.id,
    )
    const eventType = pick(EVENT_TYPES)
    const minutesAgo = Math.round(
      ((totalEvents - i) * (60 * 24 * 12)) / totalEvents + Math.random() * 60,
    )
    const createdAt = isoMinutesAgo(minutesAgo)

    const event: HookEvent = {
      id: generateId('evt'),
      applicationId: application.id,
      type: eventType,
      payload: buildPayload(eventType, seedNumber++),
      createdAt,
    }
    events.push(event)

    const matchingEndpoints = applicationEndpoints.filter((e) =>
      e.subscribedEvents.includes(eventType),
    )
    for (const endpoint of matchingEndpoints) {
      const attempts = []
      let attemptTime = new Date(createdAt)
      let delivered = false
      let attemptNumber = 1

      while (attemptNumber <= MAX_ATTEMPTS) {
        const attempt = simulateAttempt(
          endpoint,
          event,
          attemptNumber,
          attemptTime.toISOString(),
        )
        attempts.push(attempt)
        if (attempt.status === 'succeeded') {
          delivered = true
          break
        }
        attemptTime = new Date(attemptTime.getTime() + retryDelayMs(attemptNumber) * 6)
        attemptNumber++
      }

      const lastAttempt = attempts[attempts.length - 1]
      deliveries.push({
        id: generateId('del'),
        eventId: event.id,
        endpointId: endpoint.id,
        applicationId: application.id,
        status: delivered ? 'delivered' : 'failed',
        attempts,
        nextRetryAt: null,
        createdAt,
        updatedAt: lastAttempt.attemptedAt,
      })
    }
  }

  const apiKeys: ApiKey[] = [
    {
      id: generateId('key'),
      label: 'Production',
      prefix: 'hr_live_8f2a',
      secret: 'hr_live_8f2a9c1d4e6b7a3f0912cdef34567890',
      createdAt: isoMinutesAgo(60 * 24 * 40),
      lastUsedAt: isoMinutesAgo(12),
      revoked: false,
    },
    {
      id: generateId('key'),
      label: 'Staging',
      prefix: 'hr_test_1b4c',
      secret: 'hr_test_1b4c7d2e9f0a3b5c6d8e1f2a4b6c8d9e',
      createdAt: isoMinutesAgo(60 * 24 * 30),
      lastUsedAt: isoMinutesAgo(60 * 6),
      revoked: false,
    },
  ]

  return { applications, endpoints, events, deliveries, apiKeys }
}
