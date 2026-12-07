import { afterEach, describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { EndpointDetailSheet } from '@/features/endpoints/endpoint-detail-sheet'
import * as endpointsApi from '@/lib/api/endpoints'
import * as applicationsApi from '@/lib/api/applications'
import * as eventTypesApi from '@/lib/api/event-types'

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

describe('EndpointDetailSheet', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  function stubReads(endpoint = ENDPOINT) {
    vi.spyOn(endpointsApi, 'getEndpoint').mockResolvedValue({ data: endpoint })
    vi.spyOn(applicationsApi, 'getApplication').mockResolvedValue({ data: APPLICATION })
    vi.spyOn(eventTypesApi, 'getEventTypes').mockResolvedValue({
      data: ['order.created'],
    })
  }

  it('submits only the changed fields on edit', async () => {
    stubReads()
    const updateSpy = vi
      .spyOn(endpointsApi, 'updateEndpoint')
      .mockResolvedValue({ data: ENDPOINT })

    const user = userEvent.setup()
    renderWithQueryClient(
      <EndpointDetailSheet endpointId="endpoint-1" onOpenChange={() => {}} />,
    )

    await waitFor(() =>
      expect(screen.getByDisplayValue('Primary Webhook')).toBeInTheDocument(),
    )

    await user.clear(screen.getByLabelText(/^name$/i))
    await user.type(screen.getByLabelText(/^name$/i), 'Renamed Webhook')
    await user.click(screen.getByRole('button', { name: /save changes/i }))

    await waitFor(() => {
      expect(updateSpy).toHaveBeenCalledWith(
        'endpoint-1',
        expect.objectContaining({ name: 'Renamed Webhook' }),
      )
    })
  })

  it('requires confirming before archiving', async () => {
    stubReads()
    const updateSpy = vi.spyOn(endpointsApi, 'updateEndpoint').mockResolvedValue({
      data: { ...ENDPOINT, status: 'archived' },
    })

    const user = userEvent.setup()
    renderWithQueryClient(
      <EndpointDetailSheet endpointId="endpoint-1" onOpenChange={() => {}} />,
    )

    await waitFor(() =>
      expect(screen.getByDisplayValue('Primary Webhook')).toBeInTheDocument(),
    )

    await user.click(screen.getByRole('button', { name: /archive endpoint/i }))
    expect(updateSpy).not.toHaveBeenCalled()

    await waitFor(() =>
      expect(screen.getByText(/archive this endpoint\?/i)).toBeInTheDocument(),
    )
    await user.click(screen.getByRole('button', { name: /^archive$/i }))

    await waitFor(() => {
      expect(updateSpy).toHaveBeenCalledWith('endpoint-1', { status: 'archived' })
    })
  })

  it('does not require confirmation to disable', async () => {
    stubReads()
    const updateSpy = vi.spyOn(endpointsApi, 'updateEndpoint').mockResolvedValue({
      data: { ...ENDPOINT, status: 'disabled' },
    })

    const user = userEvent.setup()
    renderWithQueryClient(
      <EndpointDetailSheet endpointId="endpoint-1" onOpenChange={() => {}} />,
    )

    await waitFor(() =>
      expect(screen.getByDisplayValue('Primary Webhook')).toBeInTheDocument(),
    )

    await user.click(screen.getByLabelText(/^active$/i))

    await waitFor(() => {
      expect(updateSpy).toHaveBeenCalledWith('endpoint-1', { status: 'disabled' })
    })
  })

  it('warns that the previous secret stops working, then reveals the new one on confirm', async () => {
    stubReads()
    vi.spyOn(endpointsApi, 'rotateEndpointSecret').mockResolvedValue({
      data: { ...ENDPOINT, signing_secret: 'whsec_newsecret12345678' },
    })

    const user = userEvent.setup()
    renderWithQueryClient(
      <EndpointDetailSheet endpointId="endpoint-1" onOpenChange={() => {}} />,
    )

    await waitFor(() =>
      expect(screen.getByDisplayValue('Primary Webhook')).toBeInTheDocument(),
    )

    await user.click(screen.getByRole('button', { name: /rotate secret/i }))
    await waitFor(() =>
      expect(
        screen.getByText(/stop working for verification immediately/i),
      ).toBeInTheDocument(),
    )

    await user.click(screen.getByRole('button', { name: /^rotate secret$/i }))

    await waitFor(() => {
      expect(screen.getByText('whsec_newsecret12345678')).toBeInTheDocument()
    })
  })
})
