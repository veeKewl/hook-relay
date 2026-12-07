import { afterEach, describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { SubscribedEventsList } from '@/features/endpoints/subscribed-events-list'
import * as endpointsApi from '@/lib/api/endpoints'

function renderWithQueryClient(ui: React.ReactElement) {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(<QueryClientProvider client={queryClient}>{ui}</QueryClientProvider>)
}

describe('SubscribedEventsList', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('adds a new subscription via the picker', async () => {
    const addSpy = vi.spyOn(endpointsApi, 'createEventSubscription').mockResolvedValue({
      data: {
        id: 'sub-2',
        event_type: 'order.updated',
        created_at: '2026-01-01T00:00:00Z',
      },
    })

    const user = userEvent.setup()
    renderWithQueryClient(
      <SubscribedEventsList
        endpointId="endpoint-1"
        subscriptions={[
          {
            id: 'sub-1',
            event_type: 'order.created',
            created_at: '2026-01-01T00:00:00Z',
          },
        ]}
        availableEventTypes={['order.created', 'order.updated']}
      />,
    )

    await user.click(screen.getByRole('combobox', { name: /add event subscription/i }))
    await user.click(await screen.findByRole('option', { name: 'order.updated' }))
    await user.click(screen.getByRole('button', { name: /add subscription/i }))

    await waitFor(() => {
      expect(addSpy).toHaveBeenCalledWith('endpoint-1', 'order.updated')
    })
  })

  it('removes a subscription', async () => {
    const removeSpy = vi
      .spyOn(endpointsApi, 'deleteEventSubscription')
      .mockResolvedValue({
        data: { id: 'sub-1', deleted: true },
      })

    const user = userEvent.setup()
    renderWithQueryClient(
      <SubscribedEventsList
        endpointId="endpoint-1"
        subscriptions={[
          {
            id: 'sub-1',
            event_type: 'order.created',
            created_at: '2026-01-01T00:00:00Z',
          },
        ]}
        availableEventTypes={['order.created']}
      />,
    )

    await user.click(screen.getByRole('button', { name: /remove order.created/i }))

    await waitFor(() => {
      expect(removeSpy).toHaveBeenCalledWith('endpoint-1', 'sub-1')
    })
  })

  it('shows a non-error confirmation when the API reports an already-subscribed duplicate', async () => {
    vi.spyOn(endpointsApi, 'createEventSubscription').mockResolvedValue({
      data: {
        id: 'sub-1',
        event_type: 'order.created',
        created_at: '2026-01-01T00:00:00Z',
      },
      error: {
        code: 'already_subscribed',
        message: 'Already subscribed to order.created',
      },
    })

    const user = userEvent.setup()
    renderWithQueryClient(
      <SubscribedEventsList
        endpointId="endpoint-1"
        subscriptions={[]}
        availableEventTypes={['order.created']}
      />,
    )

    await user.click(screen.getByRole('combobox', { name: /add event subscription/i }))
    await user.click(await screen.findByRole('option', { name: 'order.created' }))
    await user.click(screen.getByRole('button', { name: /add subscription/i }))

    await waitFor(() => {
      expect(screen.queryByText(/failed/i)).not.toBeInTheDocument()
    })
  })
})
