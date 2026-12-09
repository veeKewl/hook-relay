import { describe, expect, it, vi } from 'vitest'
import { render, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { DeliveryDetailSheet } from '@/features/deliveries/delivery-detail-sheet'
import * as applicationsApi from '@/lib/api/applications'
import * as deliveriesApi from '@/lib/api/deliveries'

function renderSheet(queryClient: QueryClient) {
  return render(
    <QueryClientProvider client={queryClient}>
      <DeliveryDetailSheet deliveryId="del_1" onOpenChange={() => {}} />
    </QueryClientProvider>,
  )
}

const baseDelivery = {
  id: 'del_1',
  event_id: 'evt_1',
  webhook_endpoint_id: 'ep_1',
  application_id: 'app_1',
  destination_origin: 'https://example.com',
  attempts_count: 0,
  event_type: 'task.completed',
  next_retry_at: null,
  last_terminal_failed_at: null,
  last_failure_reason: null,
  replay_eligibility: { eligible: false, reason: null },
  latest_replay: null,
  created_at: new Date().toISOString(),
  updated_at: new Date().toISOString(),
}

describe('DeliveryDetailSheet', () => {
  it('re-fetches on an interval while the delivery is processing, and stops once terminal', async () => {
    vi.spyOn(applicationsApi, 'listApplications').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    vi.spyOn(deliveriesApi, 'listAttempts').mockResolvedValue({
      data: [],
      meta: { next_cursor: null, limit: 25 },
    })
    const getDelivery = vi
      .spyOn(deliveriesApi, 'getDelivery')
      .mockResolvedValueOnce({ data: { ...baseDelivery, status: 'processing' } })
      .mockResolvedValueOnce({ data: { ...baseDelivery, status: 'delivered' } })

    const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
    renderSheet(queryClient)

    await waitFor(() => expect(getDelivery).toHaveBeenCalledTimes(1))
    await waitFor(() => expect(getDelivery).toHaveBeenCalledTimes(2), { timeout: 3000 })

    // Once terminal ("delivered"), no further poll should occur.
    const callsAtTerminal = getDelivery.mock.calls.length
    await new Promise((resolve) => setTimeout(resolve, 2500))
    expect(getDelivery.mock.calls.length).toBe(callsAtTerminal)
  })
})
