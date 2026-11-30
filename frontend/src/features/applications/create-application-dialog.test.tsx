import { describe, expect, it, vi } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { CreateApplicationDialog } from '@/features/applications/create-application-dialog'
import { ApiError } from '@/lib/api/http-client'
import * as applicationsApi from '@/lib/api/applications'

function renderWithQueryClient(ui: React.ReactElement) {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(<QueryClientProvider client={queryClient}>{ui}</QueryClientProvider>)
}

describe('CreateApplicationDialog', () => {
  it('shows the server-returned field error on a duplicate name', async () => {
    vi.spyOn(applicationsApi, 'createApplication').mockRejectedValueOnce(
      new ApiError(422, {
        error: {
          code: 'validation_failed',
          message: 'Name has already been taken',
          details: { name: ['has already been taken'] },
        },
      }),
    )

    const user = userEvent.setup()
    renderWithQueryClient(<CreateApplicationDialog />)

    await user.click(screen.getByRole('button', { name: /new application/i }))
    await user.type(screen.getByLabelText(/name/i), 'Storefront')
    await user.click(screen.getByRole('button', { name: /create application/i }))

    await waitFor(() => {
      expect(screen.getByText(/has already been taken/i)).toBeInTheDocument()
    })
  })
})
