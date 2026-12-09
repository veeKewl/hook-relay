import { MemoryRouter } from 'react-router'
import { expect, it, vi } from 'vitest'
import { render, screen, within } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { DeliveriesPage } from '@/features/deliveries/deliveries-page'
import * as applicationsApi from '@/lib/api/applications'
import * as deliveriesApi from '@/lib/api/deliveries'

it('refreshes real delivery records on the open list', async () => {
  const timestamp = new Date().toISOString()
  const delivery = {
    id: 'delivery_1',
    event_id: 'event_1',
    application_id: 'app_1',
    webhook_endpoint_id: 'endpoint_1',
    destination_origin: 'https://example.com',
    attempts_count: 0,
    event_type: 'task.completed',
    next_retry_at: null,
    last_terminal_failed_at: null,
    last_failure_reason: null,
    replay_eligibility: { eligible: false, reason: null },
    latest_replay: null,
    created_at: timestamp,
    updated_at: timestamp,
  }
  const meta = { next_cursor: null, limit: 25 }
  vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({ data: [], meta })
  vi.spyOn(deliveriesApi, 'listDeliveries')
    .mockResolvedValueOnce({ data: [{ ...delivery, status: 'processing' }], meta })
    .mockResolvedValue({ data: [{ ...delivery, status: 'failed' }], meta })

  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <DeliveriesPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )

  const table = await screen.findByRole('table')
  expect(await within(table).findByText('Processing')).toBeInTheDocument()
  expect(
    await within(table).findByText('Failed', {}, { timeout: 4000 }),
  ).toBeInTheDocument()
})
