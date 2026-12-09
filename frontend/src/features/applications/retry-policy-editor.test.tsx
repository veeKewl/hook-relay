import { expect, it, vi } from 'vitest'
import { fireEvent, render, screen } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { RetryPolicyEditor } from './retry-policy-editor'
import * as policyApi from '@/lib/api/retry-policies'

it('shows an endpoint override and can restore application inheritance', async () => {
  const policy = {
    enabled: true,
    max_attempts: 5,
    initial_delay_seconds: 30,
    max_delay_seconds: 1800,
  }
  vi.spyOn(policyApi, 'readRetryPolicy').mockResolvedValue({ policy, source: 'endpoint' })
  const save = vi
    .spyOn(policyApi, 'saveRetryPolicy')
    .mockResolvedValue({ policy, source: 'application' })
  const client = new QueryClient()
  render(
    <QueryClientProvider client={client}>
      <RetryPolicyEditor application={false} id="endpoint" />
    </QueryClientProvider>,
  )
  expect(await screen.findByText(/^endpoint override\./i)).toBeInTheDocument()
  fireEvent.click(screen.getByRole('button', { name: 'Use application policy' }))
  expect(await screen.findByText(/inherited from the application/i)).toBeInTheDocument()
  expect(save).toHaveBeenCalledWith(false, 'endpoint', null)
})
