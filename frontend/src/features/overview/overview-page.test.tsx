import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router'
import { expect, it, vi } from 'vitest'
import * as applications from '@/lib/api/applications'
import * as endpoints from '@/lib/api/endpoints'
import * as deliveryMetrics from '@/lib/api/delivery-metrics'
import { OverviewPage } from './overview-page'

it('shows an empty persisted cohort and requests metrics again when the date filter changes', async () => {
  const emptyPage = { data: [], meta: { next_cursor: null, limit: 25 } }
  vi.spyOn(applications, 'listApplications').mockResolvedValue(emptyPage)
  vi.spyOn(endpoints, 'listEndpoints').mockResolvedValue(emptyPage)
  vi.spyOn(deliveryMetrics, 'listEndpointMetrics').mockResolvedValue(emptyPage)
  const metrics = vi.spyOn(deliveryMetrics, 'getDeliveryMetrics').mockResolvedValue({
    data: {
      start_date: '2026-12-01',
      end_date: '2026-12-02',
      totals: {
        total_deliveries: 0,
        successful_deliveries: 0,
        failed_deliveries: 0,
        pending_retries: 0,
        success_rate_percent: null,
        average_response_time_ms: null,
        response_sample_count: 0,
      },
      daily: [],
      recent_events: [],
    },
  })
  const client = new QueryClient()
  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <OverviewPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
  expect(await screen.findByText('No deliveries in this period.')).toBeInTheDocument()
  fireEvent.change(screen.getByLabelText('From (UTC)'), {
    target: { value: '2026-12-01' },
  })
  fireEvent.change(screen.getByLabelText('To (UTC)'), { target: { value: '2026-12-02' } })
  fireEvent.click(screen.getByRole('button', { name: 'Apply dates' }))
  await waitFor(() =>
    expect(metrics).toHaveBeenLastCalledWith({
      start_date: '2026-12-01',
      end_date: '2026-12-02',
    }),
  )
})
