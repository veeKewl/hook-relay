import type {
  AttemptStatus,
  DeliveryAttempt,
  Endpoint,
  HookEvent,
  SimulatedBehavior,
} from '@/lib/types'
import { generateId } from '@/lib/mock-engine/id'

export const MAX_ATTEMPTS = 5

/** Exponential backoff, in ms, before a given attempt number is retried. */
export function retryDelayMs(attemptNumber: number): number {
  return Math.min(2 ** attemptNumber * 1000, 30_000)
}

interface Outcome {
  status: AttemptStatus
  httpStatus: number | null
  latencyMs: number | null
  responseBody: string | null
  errorReason: string | null
}

const FAILURE_RESPONSES: Record<number, string> = {
  429: '{"error":"rate_limited","message":"Too many requests"}',
  500: '{"error":"internal_error","message":"Unexpected error processing webhook"}',
  502: 'Bad Gateway',
  503: '{"error":"unavailable","message":"Service temporarily unavailable"}',
}

function rollOutcome(behavior: SimulatedBehavior, attemptNumber: number): Outcome {
  const r = Math.random()

  switch (behavior) {
    case 'reliable': {
      const succeeds = r < (attemptNumber === 1 ? 0.95 : 0.9)
      if (succeeds) {
        return {
          status: 'succeeded',
          httpStatus: 200,
          latencyMs: Math.round(80 + Math.random() * 220),
          responseBody: '{"received":true}',
          errorReason: null,
        }
      }
      return {
        status: 'failed',
        httpStatus: 500,
        latencyMs: Math.round(100 + Math.random() * 200),
        responseBody: FAILURE_RESPONSES[500],
        errorReason: 'Endpoint returned a server error',
      }
    }
    case 'flaky': {
      const succeeds = r < 0.45 + attemptNumber * 0.1
      if (succeeds) {
        return {
          status: 'succeeded',
          httpStatus: 200,
          latencyMs: Math.round(150 + Math.random() * 400),
          responseBody: '{"ok":true}',
          errorReason: null,
        }
      }
      const code = [429, 500, 502, 503][Math.floor(Math.random() * 4)]
      return {
        status: 'failed',
        httpStatus: code,
        latencyMs: Math.round(150 + Math.random() * 500),
        responseBody: FAILURE_RESPONSES[code],
        errorReason:
          code === 429 ? 'Rate limited by endpoint' : `Endpoint returned HTTP ${code}`,
      }
    }
    case 'slow': {
      const timesOut = r < 0.15
      if (timesOut) {
        return {
          status: 'failed',
          httpStatus: null,
          latencyMs: 10_000,
          responseBody: null,
          errorReason: 'Connection timed out after 10000ms',
        }
      }
      return {
        status: 'succeeded',
        httpStatus: 200,
        latencyMs: Math.round(1500 + Math.random() * 2500),
        responseBody: '{"received":true}',
        errorReason: null,
      }
    }
    case 'down':
    default:
      return {
        status: 'failed',
        httpStatus: null,
        latencyMs: Math.round(2000 + Math.random() * 3000),
        responseBody: null,
        errorReason: 'Connection refused',
      }
  }
}

/**
 * Simulated delivery only — never performs a real network request. Outcomes are
 * derived from the endpoint's configured simulatedBehavior so the UI can exercise
 * success, retry, and failure/replay flows deterministically-enough to demo.
 */
export function simulateAttempt(
  endpoint: Endpoint,
  event: HookEvent,
  attemptNumber: number,
  attemptedAt: string,
): DeliveryAttempt {
  const outcome = rollOutcome(endpoint.simulatedBehavior, attemptNumber)

  return {
    id: generateId('att'),
    attemptNumber,
    status: outcome.status,
    httpStatus: outcome.httpStatus,
    requestHeaders: {
      'Content-Type': 'application/json',
      'User-Agent': 'HookRelay/1.0 (+simulated)',
      'X-HookRelay-Event': event.type,
      'X-HookRelay-Delivery-Attempt': String(attemptNumber),
    },
    requestBody: event.payload,
    responseBody: outcome.responseBody,
    latencyMs: outcome.latencyMs,
    errorReason: outcome.errorReason,
    attemptedAt,
  }
}
