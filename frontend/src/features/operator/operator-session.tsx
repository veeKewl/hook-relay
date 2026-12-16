import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useEffect, type FormEvent, type ReactNode } from 'react'
import { z } from 'zod'
import { Button } from '@/components/ui/button'
import { operatorSessionExpired } from '@/lib/api/runtime'
import { changeOperatorSession, readOperatorSession } from './operator-api'

const sessionKey = ['operator-session']
const credentials = z.object({ email: z.email(), password: z.string().min(1) })

export function OperatorSessionGate({ children }: { children: ReactNode }) {
  const client = useQueryClient()
  const session = useQuery({
    queryKey: sessionKey,
    queryFn: readOperatorSession,
    retry: false,
  })

  async function applySession(data: Awaited<ReturnType<typeof readOperatorSession>>) {
    const tenantQueries = {
      predicate: (query: { queryKey: readonly unknown[] }) =>
        query.queryKey[0] !== sessionKey[0],
    }
    await client.cancelQueries(tenantQueries)
    client.removeQueries(tenantQueries)
    client.setQueryData(sessionKey, data)
  }

  const change = useMutation({
    mutationFn: changeOperatorSession,
    onSuccess: applySession,
  })

  useEffect(
    function watchSessionExpiration() {
      function expireSession() {
        void client.cancelQueries({
          predicate: (query) => query.queryKey[0] !== sessionKey[0],
        })
        client.removeQueries({
          predicate: (query) => query.queryKey[0] !== sessionKey[0],
        })
        client.setQueryData(sessionKey, null)
      }
      window.addEventListener(operatorSessionExpired, expireSession)
      return function stopWatchingExpiration() {
        window.removeEventListener(operatorSessionExpired, expireSession)
      }
    },
    [client],
  )

  function signIn(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const data = new FormData(event.currentTarget)
    const input = credentials.safeParse({
      email: data.get('email'),
      password: data.get('password'),
    })
    if (input.success) change.mutate({ kind: 'sign-in', ...input.data })
  }

  if (session.isPending)
    return (
      <p className="p-6" role="status">
        Checking your session…
      </p>
    )
  if (session.isError)
    return (
      <main className="space-y-3 p-6">
        <p role="alert">The sign-in service is unavailable.</p>
        <Button onClick={() => void session.refetch()}>Try again</Button>
      </main>
    )
  if (!session.data)
    return (
      <main className="grid min-h-svh place-items-center p-4 text-foreground">
        <form
          className="w-full max-w-sm space-y-4 rounded-lg border bg-card p-6"
          onSubmit={signIn}
        >
          <h1 className="text-xl font-semibold">Sign in to HookRelay</h1>
          <label className="block text-sm">
            Email
            <input
              className="mt-1 h-9 w-full rounded-md border bg-background px-3"
              name="email"
              type="email"
              autoComplete="username"
              required
            />
          </label>
          <label className="block text-sm">
            Password
            <input
              className="mt-1 h-9 w-full rounded-md border bg-background px-3"
              name="password"
              type="password"
              autoComplete="current-password"
              required
            />
          </label>
          {change.error && (
            <p className="text-sm text-destructive" role="alert">
              {change.error.message}
            </p>
          )}
          <Button type="submit" disabled={change.isPending}>
            Sign in
          </Button>
        </form>
      </main>
    )

  const { workspaces, selected_workspace_id: selectedWorkspaceId } = session.data
  return (
    <div className="flex h-svh flex-col overflow-hidden [&>div:last-child]:min-h-0 [&>div:last-child]:flex-1">
      <header className="flex shrink-0 items-center justify-end gap-3 border-b px-4 py-2">
        {workspaces.length > 0 && (
          <label className="flex items-center gap-2 text-sm">
            Workspace
            <select
              className="max-w-40 rounded-md border bg-background p-1"
              disabled={change.isPending}
              value={selectedWorkspaceId ?? ''}
              onChange={(event) =>
                change.mutate({ kind: 'switch', workspaceId: event.target.value })
              }
            >
              <option value="" disabled>
                Select a workspace
              </option>
              {workspaces.map(({ id, name }) => (
                <option key={id} value={id}>
                  {name}
                </option>
              ))}
            </select>
          </label>
        )}
        <Button
          variant="outline"
          size="sm"
          disabled={change.isPending}
          onClick={() => change.mutate({ kind: 'sign-out' })}
        >
          Sign out
        </Button>
      </header>
      {change.error && (
        <p className="px-4 py-2 text-sm text-destructive" role="alert">
          {change.error.message}
        </p>
      )}
      {change.isPending ? (
        <p className="p-4" role="status">
          Updating your session…
        </p>
      ) : selectedWorkspaceId ? (
        <div className="overflow-hidden" key={selectedWorkspaceId}>
          {children}
        </div>
      ) : (
        <p className="p-4">
          {workspaces.length
            ? 'Select a workspace to continue.'
            : 'No workspace access is assigned.'}
        </p>
      )}
    </div>
  )
}
