import { z } from 'zod'

const sessionPath = '/api/v1/operator/session'
const operatorSchema = z.object({
  data: z.object({
    operator: z.object({
      id: z.string(),
      email: z.string(),
      operations_maintainer: z.boolean(),
    }),
    workspaces: z.array(z.object({ id: z.string(), name: z.string() })),
    selected_workspace_id: z.string().nullable(),
  }),
})

export type OperatorSession = z.infer<typeof operatorSchema>['data']
const csrfSchema = z.object({ data: z.object({ csrf_token: z.string().min(1) }) })

export async function operatorCsrfToken() {
  const response = await fetch('/api/v1/operator/csrf', { credentials: 'same-origin' })
  if (!response.ok) throw new Error('Could not prepare this action. Try again.')
  return csrfSchema.parse(await response.json()).data.csrf_token
}

export async function readOperatorSession() {
  const response = await fetch(sessionPath, { credentials: 'same-origin' })
  if (response.status === 401) return null
  if (!response.ok) throw new Error('The sign-in service is unavailable. Try again.')
  return operatorSchema.parse(await response.json()).data
}

export type SessionChange =
  | { kind: 'sign-in'; email: string; password: string }
  | { kind: 'switch'; workspaceId: string }
  | { kind: 'sign-out' }

export async function changeOperatorSession(change: SessionChange) {
  const token = await operatorCsrfToken()
  const signIn = change.kind === 'sign-in'
  const signOut = change.kind === 'sign-out'
  const path = change.kind === 'switch' ? sessionPath + '/workspace' : sessionPath
  const method = signIn ? 'POST' : signOut ? 'DELETE' : 'PATCH'
  const data = signIn
    ? { email: change.email, password: change.password }
    : change.kind === 'switch'
      ? { workspace_id: change.workspaceId }
      : undefined

  const response = await fetch(path, {
    method,
    credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': token },
    body: data === undefined ? undefined : JSON.stringify(data),
  })
  if (response.status === 401 && signIn)
    throw new Error('Email or password is incorrect.')
  if (response.status === 401 || response.status === 204) return null
  if (response.status === 429) throw new Error('Too many attempts. Wait and try again.')
  if (!response.ok) throw new Error('Could not complete the action. Try again.')
  return operatorSchema.parse(await response.json()).data
}
