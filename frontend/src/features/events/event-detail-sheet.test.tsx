import { MemoryRouter } from 'react-router'
import { afterEach, expect, it, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { EventDetailSheet } from '@/features/events/event-detail-sheet'
import * as eventsApi from '@/lib/api/events'

afterEach(() => {
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
})

it('refreshes the status of a persisted event delivery until it reaches a terminal state', async () => {
  const event = {
    id: 'evt_1',
    application_id: 'app_1',
    event_type: 'task.completed',
    payload: { task_id: 123 },
    payload_json: '{"task_id":123}',
    idempotency_key: null,
    created_at: new Date().toISOString(),
  }
  const delivery = { id: 'delivery_1', webhook_endpoint_id: 'endpoint_1' }
  vi.spyOn(eventsApi, 'getEvent')
    .mockResolvedValueOnce({
      data: { ...event, deliveries: [{ ...delivery, status: 'processing' }] },
    })
    .mockResolvedValue({
      data: { ...event, deliveries: [{ ...delivery, status: 'failed' }] },
    })

  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <EventDetailSheet eventId={event.id} onOpenChange={() => {}} />
      </MemoryRouter>
    </QueryClientProvider>,
  )

  expect(await screen.findByText('processing')).toBeInTheDocument()
  expect(await screen.findByText('failed', {}, { timeout: 4000 })).toBeInTheDocument()
})

it('shows the exact stored numbers from the event detail response', async () => {
  const payload =
    '{"nearby":[0.123456789012345678901,0.123456789012345678902],"large":9007199254740993}'
  const event = {
    id: 'evt_exact',
    application_id: 'app_1',
    event_type: 'task.completed',
    idempotency_key: null,
    created_at: new Date().toISOString(),
    deliveries: [],
    payload_json: payload,
  }
  vi.stubGlobal(
    'fetch',
    vi
      .fn()
      .mockResolvedValue(
        new Response(
          '{"data":' +
            JSON.stringify(event).slice(0, -1) +
            ',"payload":' +
            payload +
            '}}',
        ),
      ),
  )
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <EventDetailSheet eventId={event.id} onOpenChange={() => {}} />
      </MemoryRouter>
    </QueryClientProvider>,
  )

  expect(
    await screen.findByText((_, element) =>
      element?.matches('pre') ? element.textContent === payload : false,
    ),
  ).toBeInTheDocument()
})

it('explains why an expired payload cannot be viewed or replayed', async () => {
  vi.spyOn(eventsApi, 'getEvent').mockResolvedValue({
    data: {
      id: 'evt_expired',
      application_id: 'app_1',
      event_type: 'task.completed',
      payload: {},
      payload_json: '{}',
      payload_expired_at: new Date().toISOString(),
      idempotency_key: null,
      created_at: new Date().toISOString(),
      deliveries: [],
    },
  })
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <EventDetailSheet eventId="evt_expired" onOpenChange={() => {}} />
      </MemoryRouter>
    </QueryClientProvider>,
  )

  expect(
    await screen.findByText(/payload expired under the retention policy/i),
  ).toBeInTheDocument()
  expect(screen.queryByText('{}')).toBeNull()
})
