import { afterEach, describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { EndpointFormSheet } from '@/features/endpoints/endpoint-form-sheet'
import * as applicationsApi from '@/lib/api/applications'
import * as eventTypesApi from '@/lib/api/event-types'
import * as endpointsApi from '@/lib/api/endpoints'

const APPLICATION = {
  id: 'app-1',
  name: 'Storefront',
  description: null,
  environment: 'development' as const,
  status: 'active' as const,
  supported_event_types: null,
  created_at: '2026-01-01T00:00:00Z',
  updated_at: '2026-01-01T00:00:00Z',
  archived_at: null,
}

function renderWithQueryClient(ui: React.ReactElement) {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(<QueryClientProvider client={queryClient}>{ui}</QueryClientProvider>)
}

describe('EndpointFormSheet', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('submits a valid registration and reveals the one-time secret', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [APPLICATION],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(eventTypesApi, 'getEventTypes').mockResolvedValue({
      data: ['order.created', 'order.updated'],
    })
    const createSpy = vi.spyOn(endpointsApi, 'createEndpoint').mockResolvedValue({
      data: {
        id: 'endpoint-1',
        application_id: 'app-1',
        name: 'Primary Webhook',
        destination_url: 'https://example.com/hook',
        description: null,
        status: 'active',
        signing_secret_prefix: 'whsec_abcd1234',
        signing_secret: 'whsec_abcd1234efgh5678',
        needs_secret_rotation: false,
        secret_rotated_at: '2026-01-01T00:00:00Z',
        subscribed_event_types: [],
        created_at: '2026-01-01T00:00:00Z',
        updated_at: '2026-01-01T00:00:00Z',
      },
    })

    const user = userEvent.setup()
    renderWithQueryClient(<EndpointFormSheet />)

    await user.click(screen.getByRole('button', { name: /new endpoint/i }))
    await user.click(screen.getByRole('combobox', { name: /application/i }))
    const option = await screen.findByRole('option', { name: 'Storefront' })
    await user.click(option)

    await user.type(screen.getByLabelText(/destination url/i), 'https://example.com/hook')
    await user.type(screen.getByLabelText(/^name$/i), 'Primary Webhook')
    await user.click(screen.getByRole('button', { name: /register endpoint/i }))

    await waitFor(() => expect(createSpy).toHaveBeenCalled())
    await waitFor(() => {
      expect(screen.getByText('whsec_abcd1234efgh5678')).toBeInTheDocument()
    })
  })

  it('shows a validation error for a non-HTTPS destination URL without calling the API', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [APPLICATION],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(eventTypesApi, 'getEventTypes').mockResolvedValue({
      data: ['order.created'],
    })
    const createSpy = vi.spyOn(endpointsApi, 'createEndpoint')

    const user = userEvent.setup()
    renderWithQueryClient(<EndpointFormSheet />)

    await user.click(screen.getByRole('button', { name: /new endpoint/i }))
    await user.click(screen.getByRole('combobox', { name: /application/i }))
    await user.click(await screen.findByRole('option', { name: 'Storefront' }))

    await user.type(screen.getByLabelText(/destination url/i), 'http://example.com/hook')
    await user.type(screen.getByLabelText(/^name$/i), 'Primary Webhook')
    await user.click(screen.getByRole('button', { name: /register endpoint/i }))

    await waitFor(() => {
      expect(screen.getByText(/https:\/\//i)).toBeInTheDocument()
    })
    expect(createSpy).not.toHaveBeenCalled()
  })
})
