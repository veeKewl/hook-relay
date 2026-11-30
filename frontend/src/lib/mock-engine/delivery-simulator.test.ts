import { describe, expect, it } from 'vitest'
import { simulateAttempt, retryDelayMs } from '@/lib/mock-engine/delivery-simulator'
import type { Endpoint, HookEvent } from '@/lib/types'

function endpoint(behavior: Endpoint['simulatedBehavior']): Endpoint {
  return {
    id: 'end_1',
    applicationId: 'app_1',
    url: 'https://example.com',
    description: 'Test endpoint',
    subscribedEvents: ['order.created'],
    simulatedBehavior: behavior,
    active: true,
    createdAt: new Date().toISOString(),
  }
}

const event: HookEvent = {
  id: 'evt_1',
  applicationId: 'app_1',
  type: 'order.created',
  payload: { id: 'evt_1' },
  createdAt: new Date().toISOString(),
}

describe('simulateAttempt', () => {
  it('never resolves a "down" endpoint as succeeded', () => {
    for (let i = 0; i < 20; i++) {
      const attempt = simulateAttempt(
        endpoint('down'),
        event,
        1,
        new Date().toISOString(),
      )
      expect(attempt.status).toBe('failed')
      expect(attempt.httpStatus).toBeNull()
    }
  })

  it('echoes the event payload and attempt number into the simulated request', () => {
    const attempt = simulateAttempt(
      endpoint('reliable'),
      event,
      3,
      new Date().toISOString(),
    )
    expect(attempt.attemptNumber).toBe(3)
    expect(attempt.requestBody).toBe(event.payload)
    expect(attempt.requestHeaders['X-HookRelay-Delivery-Attempt']).toBe('3')
  })

  it('mostly succeeds for a "reliable" endpoint', () => {
    const outcomes = Array.from(
      { length: 50 },
      () => simulateAttempt(endpoint('reliable'), event, 1, '').status,
    )
    const successRate = outcomes.filter((s) => s === 'succeeded').length / outcomes.length
    expect(successRate).toBeGreaterThan(0.8)
  })
})

describe('retryDelayMs', () => {
  it('grows exponentially and caps at 30s', () => {
    expect(retryDelayMs(1)).toBe(2000)
    expect(retryDelayMs(2)).toBe(4000)
    expect(retryDelayMs(10)).toBe(30_000)
  })
})
