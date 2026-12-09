import { expect, it } from 'vitest'
import { retryPolicySchema } from './retry-policy-schemas'

it('accepts the existing policy bounds and rejects an inverted delay range', () => {
  const policy = {
    enabled: true,
    max_attempts: 5,
    initial_delay_seconds: 30,
    max_delay_seconds: 1800,
  }
  expect(retryPolicySchema.safeParse(policy).success).toBe(true)
  expect(retryPolicySchema.safeParse({ ...policy, max_delay_seconds: 15 }).success).toBe(
    false,
  )
})
