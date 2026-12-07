import { describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router'
import { EventsPage } from '@/features/events/events-page'
import * as applicationsApi from '@/lib/api/applications'
import * as eventsApi from '@/lib/api/events'

function renderPage() {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter>
        <EventsPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('EventsPage', () => {
  it('shows an empty state, not an error, when there are no events yet', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(eventsApi, 'listEvents').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })

    renderPage()

    await waitFor(() => {
      expect(screen.getByText(/no events yet/i)).toBeInTheDocument()
    })
  })

  it('renders real published events, not simulated demo data', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(eventsApi, 'listEvents').mockResolvedValue({
      data: [
        {
          id: 'evt_1',
          application_id: 'app_1',
          event_type: 'order.created',
          payload: { order_id: 'ord_1' },
          idempotency_key: null,
          created_at: new Date().toISOString(),
          deliveries: [],
        },
      ],
      meta: { next_cursor: null, limit: 25 },
    })

    renderPage()

    await waitFor(() => {
      expect(screen.getByText('order.created')).toBeInTheDocument()
    })
  })

  it('shows an error state with a retry option when the events request fails' , async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(eventsApi, 'listEvents').mockRejectedValue(new Error('network error'))

    renderPage()

    await waitFor(() => {
      expect(screen.getByText(/couldn't load events/i)).toBeInTheDocument()
    })
  })
})
