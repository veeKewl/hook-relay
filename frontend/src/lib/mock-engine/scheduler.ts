import type { Delivery } from '@/lib/types'
import { store } from '@/lib/mock-engine/db'
import { MAX_ATTEMPTS, simulateAttempt } from '@/lib/mock-engine/delivery-simulator'

/**
 * Wall-clock pacing for the live simulation. Compressed relative to the
 * realistic backoff schedule used when generating historical seed data, so an
 * interactive publish-and-watch flow resolves in a few seconds rather than
 * minutes.
 */
function scheduledDelayMs(attemptNumber: number): number {
  return Math.min(900 + attemptNumber * 700, 4000)
}

function updateDelivery(id: string, patch: Partial<Delivery>): void {
  const deliveries = store.deliveries
  const next = deliveries.map((d) =>
    d.id === id ? { ...d, ...patch, updatedAt: new Date().toISOString() } : d,
  )
  store.setDeliveries(next)
}

function runAttempt(deliveryId: string, attemptNumber: number): void {
  const delivery = store.deliveries.find((d) => d.id === deliveryId)
  if (!delivery) return

  const endpoint = store.endpoints.find((e) => e.id === delivery.endpointId)
  const event = store.events.find((e) => e.id === delivery.eventId)
  if (!endpoint || !event) return

  const attempt = simulateAttempt(
    endpoint,
    event,
    attemptNumber,
    new Date().toISOString(),
  )
  const attempts = [...delivery.attempts, attempt]

  if (attempt.status === 'succeeded') {
    updateDelivery(deliveryId, { attempts, status: 'delivered', nextRetryAt: null })
    return
  }

  if (attemptNumber >= MAX_ATTEMPTS) {
    updateDelivery(deliveryId, { attempts, status: 'failed', nextRetryAt: null })
    return
  }

  const delay = scheduledDelayMs(attemptNumber + 1)
  updateDelivery(deliveryId, {
    attempts,
    status: 'retrying',
    nextRetryAt: new Date(Date.now() + delay).toISOString(),
  })
  setTimeout(() => runAttempt(deliveryId, attemptNumber + 1), delay)
}

/** Kicks off (or resumes) the simulated attempt loop for a delivery. */
export function scheduleDelivery(deliveryId: string, startingAttempt = 1): void {
  const delay = scheduledDelayMs(startingAttempt)
  updateDelivery(deliveryId, {
    status: 'pending',
    nextRetryAt: new Date(Date.now() + delay).toISOString(),
  })
  setTimeout(() => runAttempt(deliveryId, startingAttempt), delay)
}

/** Manual replay: always allowed, appends a fresh attempt regardless of MAX_ATTEMPTS. */
export function replayDelivery(deliveryId: string): void {
  const delivery = store.deliveries.find((d) => d.id === deliveryId)
  if (!delivery) return
  const nextAttemptNumber = delivery.attempts.length + 1
  scheduleDelivery(deliveryId, nextAttemptNumber)
}

export function hasActiveDeliveries(deliveries: Delivery[]): boolean {
  return deliveries.some((d) => d.status === 'pending' || d.status === 'retrying')
}
