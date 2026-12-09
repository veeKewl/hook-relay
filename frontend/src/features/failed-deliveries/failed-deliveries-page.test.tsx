import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter } from 'react-router'
import { expect, it, vi } from 'vitest'
import * as applications from '@/lib/api/applications'
import * as endpoints from '@/lib/api/endpoints'
import * as eventTypes from '@/lib/api/event-types'
import * as failures from '@/lib/api/failed-deliveries'
import { FailedDeliveriesPage } from './failed-deliveries-page'

it('validates the exact search ID before applying it to persisted failures', async () => {
  const emptyPage = { data: [], meta: { next_cursor: null, limit: 25 } }
  vi.spyOn(applications, 'listApplications').mockResolvedValue(emptyPage)
  vi.spyOn(endpoints, 'listEndpoints').mockResolvedValue(emptyPage)
  vi.spyOn(eventTypes, 'getEventTypes').mockResolvedValue({ data: [] })
  const list = vi.spyOn(failures, 'listFailedDeliveries').mockResolvedValue(emptyPage)
  const client = new QueryClient()

  render(
    <QueryClientProvider client={client}>
      <MemoryRouter>
        <FailedDeliveriesPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
  await screen.findByText('No matching failed deliveries')
  const input = screen.getByRole('searchbox')
  const search = screen.getByRole('button', { name: 'Search' })
  fireEvent.change(input, { target: { value: 'invalid-id' } })
  fireEvent.click(search)
  expect(screen.getByRole('alert')).toHaveTextContent('Enter the exact UUID')
  expect(list).toHaveBeenCalledTimes(1)

  const id = 'c2a748d6-228c-4f2f-aed4-15e4139b56ae'
  fireEvent.change(input, { target: { value: id } })
  fireEvent.click(search)
  await waitFor(() =>
    expect(list).toHaveBeenLastCalledWith({ search: id, cursor: undefined }),
  )
})
