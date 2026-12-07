import { afterEach, describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { ApplicationDetailSheet } from '@/features/applications/application-detail-sheet'
import * as applicationsApi from '@/lib/api/applications'
import * as endpointsApi from '@/lib/api/endpoints'
import * as eventTypesApi from '@/lib/api/event-types'

const APPLICATION = {
  id: 'app-1',
  name: 'Storefront',
  description: null,
  environment: 'development' as const,
  status: 'active' as const,
  supported_event_types: ['order.created', 'payment.succeeded'],
  created_at: '2026-01-01T00:00:00Z',
  updated_at: '2026-01-01T00:00:00Z',
  archived_at: null,
}

const ENDPOINT = {
  id: 'endpoint-1',
  application_id: 'app-1',
  name: 'Primary Webhook',
  destination_url: 'https://example.com/hook',
  description: null,
  status: 'active' as const,
  signing_secret_prefix: 'whsec_abcd1234',
  needs_secret_rotation: false,
  secret_rotated_at: '2026-01-01T00:00:00Z',
  subscribed_event_types: [],
  created_at: '2026-01-01T00:00:00Z',
  updated_at: '2026-01-01T00:00:00Z',
}

function renderWithQueryClient(ui: React.ReactElement) {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(<QueryClientProvider client={queryClient}>{ui}</QueryClientProvider>)
}

describe('ApplicationDetailSheet — supported event types', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('toggling an event type off calls useUpdateApplication with the narrowed array', async () => {
    vi.spyOn(applicationsApi, 'getApplication').mockResolvedValue({ data: APPLICATION })
    vi.spyOn(eventTypesApi, 'getEventTypes').mockResolvedValue({
      data: ['order.created', 'payment.succeeded'],
    })
    vi.spyOn(endpointsApi, 'listEndpoints').mockResolvedValue({
      data: [ENDPOINT],
      meta: { next_cursor: null, limit: 25 },
    })
    const updateSpy = vi
      .spyOn(applicationsApi, 'updateApplication')
      .mockResolvedValue({ data: APPLICATION })

    const user = userEvent.setup()
    renderWithQueryClient(
      <ApplicationDetailSheet applicationId="app-1" onOpenChange={() => {}} />,
    )

    await waitFor(() => expect(screen.getByText('order.created')).toBeInTheDocument())

    await user.click(screen.getByRole('checkbox', { name: 'order.created' }))

    await waitFor(() => {
      expect(updateSpy).toHaveBeenCalledWith('app-1', {
        supported_event_types: ['payment.succeeded'],
      })
    })
  })

  it("lists the application's endpoints", async () => {
    vi.spyOn(applicationsApi, 'getApplication').mockResolvedValue({ data: APPLICATION })
    vi.spyOn(eventTypesApi, 'getEventTypes').mockResolvedValue({
      data: ['order.created', 'payment.succeeded'],
    })
    vi.spyOn(endpointsApi, 'listEndpoints').mockResolvedValue({
      data: [ENDPOINT],
      meta: { next_cursor: null, limit: 25 },
    })

    renderWithQueryClient(
      <ApplicationDetailSheet applicationId="app-1" onOpenChange={() => {}} />,
    )

    await waitFor(() => {
      expect(screen.getByText('Primary Webhook')).toBeInTheDocument()
    })
  })
})
