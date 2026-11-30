import { describe, expect, it } from 'vitest'
import { computeOverviewStats, computeEndpointHealth } from '@/features/overview/stats'
import type { Delivery, Endpoint, HookEvent } from '@/lib/types'

function endpoint(overrides: Partial<Endpoint> = {}): Endpoint {
  return {
    id: 'end_1',
    applicationId: 'app_1',
    url: 'https://example.com',
    description: 'Test endpoint',
    subscribedEvents: ['order.created'],
    simulatedBehavior: 'reliable',
    active: true,
    createdAt: new Date().toISOString(),
    ...overrides,
  }
}

function delivery(overrides: Partial<Delivery> = {}): Delivery {
  return {
    id: 'del_1',
    eventId: 'evt_1',
    endpointId: 'end_1',
    applicationId: 'app_1',
    status: 'delivered',
    attempts: [],
    nextRetryAt: null,
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString(),
    ...overrides,
  }
}

describe('computeOverviewStats', () => {
  it('computes a success rate from resolved deliveries only', () => {
    const deliveries = [
      delivery({ id: '1', status: 'delivered' }),
      delivery({ id: '2', status: 'delivered' }),
      delivery({ id: '3', status: 'failed' }),
      delivery({ id: '4', status: 'pending' }),
    ]
    const stats = computeOverviewStats([] as HookEvent[], deliveries, [endpoint()])

    expect(stats.successRate).toBeCloseTo(2 / 3)
    expect(stats.deliveriesLast24h).toBe(4)
  })

  it('reports null success rate with no resolved deliveries', () => {
    const stats = computeOverviewStats(
      [],
      [delivery({ status: 'pending' })],
      [endpoint()],
    )
    expect(stats.successRate).toBeNull()
  })

  it('counts only active endpoints toward activeEndpoints', () => {
    const endpoints = [
      endpoint({ id: 'a', active: true }),
      endpoint({ id: 'b', active: false }),
    ]
    const stats = computeOverviewStats([], [], endpoints)
    expect(stats.activeEndpoints).toBe(1)
    expect(stats.endpointsTotal).toBe(2)
  })
})

describe('computeEndpointHealth', () => {
  it('groups deliveries per endpoint and computes success rate', () => {
    const endpoints = [endpoint({ id: 'e1' }), endpoint({ id: 'e2' })]
    const deliveries = [
      delivery({ id: '1', endpointId: 'e1', status: 'delivered' }),
      delivery({ id: '2', endpointId: 'e1', status: 'failed' }),
      delivery({ id: '3', endpointId: 'e2', status: 'delivered' }),
    ]

    const health = computeEndpointHealth(deliveries, endpoints)
    const e1 = health.find((h) => h.endpoint.id === 'e1')!
    const e2 = health.find((h) => h.endpoint.id === 'e2')!

    expect(e1.total).toBe(2)
    expect(e1.successRate).toBeCloseTo(0.5)
    expect(e2.successRate).toBe(1)
  })
})
