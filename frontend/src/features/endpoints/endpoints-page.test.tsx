import { afterEach, describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router'
import { EndpointsPage } from '@/features/endpoints/endpoints-page'
import * as applicationsApi from '@/lib/api/applications'
import * as endpointsApi from '@/lib/api/endpoints'
import * as eventTypesApi from '@/lib/api/event-types'

function renderPage() {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter>
        <EndpointsPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('EndpointsPage', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('renders an empty state, not an error, when no endpoints match', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(endpointsApi, 'listEndpoints').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(eventTypesApi, 'getEventTypes').mockResolvedValue({ data: [] })

    renderPage()

    await waitFor(() => {
      expect(screen.getByText(/no endpoints match/i)).toBeInTheDocument()
    })
  })
})
