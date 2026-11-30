import { describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router'
import { ApplicationsPage } from '@/features/applications/applications-page'
import * as applicationsApi from '@/lib/api/applications'

function renderPage() {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter>
        <ApplicationsPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('ApplicationsPage', () => {
  it('renders an empty state, not an error, when no applications match', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })

    renderPage()

    await waitFor(() => {
      expect(screen.getByText(/no applications yet/i)).toBeInTheDocument()
    })
  })
})
