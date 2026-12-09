import { expect, it, vi } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { ReplayDialog } from './replay-dialog'
import * as applications from '@/lib/api/applications'
import * as replays from '@/lib/api/delivery-replays'

it('requires acknowledgment when the current destination differs from the original one', async () => {
  vi.spyOn(applications, 'listApplications').mockResolvedValue({
    data: [],
    meta: { next_cursor: null, limit: 25 },
  })
  const preview = {
    confirmation_id: 'review',
    confirmation_token: 'proof',
    items: [
      {
        delivery_id: 'Delivery',
        application_id: 'App',
        event_id: 'Event',
        event_type: 'task.completed',
        webhook_endpoint_id: 'Endpoint',
        endpoint_name: 'Receiver',
        destination_changed: true,
        original_origin: 'https://example.com',
        target_origin: 'https://example.com',
        eligibility: { eligible: true, reason: null },
      },
    ],
  }
  vi.spyOn(replays, 'previewReplay').mockResolvedValue(preview)
  const confirm = vi
    .spyOn(replays, 'confirmReplay')
    .mockResolvedValue({ confirmation_id: 'review', items: [] })
  const client = new QueryClient()
  render(
    <QueryClientProvider client={client}>
      <ReplayDialog ids={['Delivery']} onClose={() => {}} />
    </QueryClientProvider>,
  )
  fireEvent.click(screen.getByRole('button', { name: 'Review selected deliveries' }))
  const button = await screen.findByRole('button', { name: 'Confirm replay' })
  expect(button).toBeDisabled()
  fireEvent.click(screen.getByRole('checkbox'))
  fireEvent.click(button)
  await waitFor(() => expect(confirm).toHaveBeenCalledWith(preview, ['Delivery']))
})
