import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, expect, it, vi } from 'vitest'
import { OperatorSessionGate } from './operator-session'

afterEach(() => vi.unstubAllGlobals())

it('requires sign-in and clears tenant data when switching workspace and signing out', async () => {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  const operator = {
    id: 'operator',
    email: 'operator@example.test',
    operations_maintainer: false,
  }
  const workspaces = [
    { id: 'one', name: 'One' },
    { id: 'two', name: 'Two' },
  ]
  function context(selected_workspace_id: string) {
    return Response.json({ data: { operator, workspaces, selected_workspace_id } })
  }
  const fetchMock = vi.fn(async (input: string, init?: RequestInit) => {
    if (input.endsWith('/csrf')) return Response.json({ data: { csrf_token: 'fixture' } })
    if (init?.method === 'POST') return context('one')
    if (init?.method === 'PATCH') return context('two')
    if (init?.method === 'DELETE') return new Response(null, { status: 204 })
    return new Response(null, { status: 401 })
  })
  vi.stubGlobal('fetch', fetchMock)
  render(
    <QueryClientProvider client={client}>
      <OperatorSessionGate>Workspace dashboard</OperatorSessionGate>
    </QueryClientProvider>,
  )
  const user = userEvent.setup()
  await user.type(await screen.findByLabelText('Email'), operator.email)
  await user.type(screen.getByLabelText('Password'), 'test-password')
  await user.click(screen.getByRole('button', { name: 'Sign in' }))
  expect(await screen.findByText('Workspace dashboard')).toBeVisible()

  client.setQueryData(['deliveries'], ['tenant-only record'])
  await user.selectOptions(screen.getByLabelText('Workspace'), 'two')
  await waitFor(() => expect(client.getQueryData(['deliveries'])).toBeUndefined())
  expect(screen.getByLabelText('Workspace')).toHaveValue('two')

  await user.click(screen.getByRole('button', { name: 'Sign out' }))
  expect(
    await screen.findByRole('heading', { name: 'Sign in to HookRelay' }),
  ).toBeVisible()
  expect(screen.queryByText('Workspace dashboard')).not.toBeInTheDocument()
  for (const method of ['POST', 'PATCH', 'DELETE']) {
    const request = fetchMock.mock.calls.find(([, init]) => init?.method === method)
    expect(new Headers(request?.[1]?.headers).get('X-CSRF-Token')).toBe('fixture')
  }
})
