import { afterEach, expect, it, vi } from 'vitest'
import { apiRequest } from './http-client'

afterEach(() => vi.unstubAllGlobals())

it('keeps the existing versions and routes v3 delivery operations', async () => {
  const fetch = vi.fn().mockResolvedValue({ ok: true, json: async () => ({ data: [] }) })
  vi.stubGlobal('fetch', fetch)

  await apiRequest('/events')
  await apiRequest('/deliveries', { version: 'v2' })
  await apiRequest('/deliveries', { version: 'v3' })

  expect(fetch.mock.calls.map(([url]) => url)).toEqual([
    '/api/v1/events',
    '/api/v2/deliveries',
    '/api/v3/deliveries',
  ])
})
