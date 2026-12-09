import { expect, it } from 'vitest'
import { formatResponseTime, formatSuccessRate } from './stats'

it('uses the reported percentage and distinguishes absent response samples from zero', () => {
  expect(formatSuccessRate(66.666)).toBe('66.7%')
  expect(formatSuccessRate(0)).toBe('0%')
  expect(formatSuccessRate(null)).toBe('Unavailable')
  expect(formatResponseTime(0)).toBe('0 ms')
  expect(formatResponseTime(null)).toBe('Unavailable')
})
