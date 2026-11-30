import type { ApiErrorShape } from '@/lib/api/types'

export class ApiError extends Error {
  code: string
  details?: Record<string, string[]>
  status: number

  constructor(status: number, body: ApiErrorShape) {
    super(body.error.message)
    this.name = 'ApiError'
    this.status = status
    this.code = body.error.code
    this.details = body.error.details
  }
}

const API_BASE_URL = import.meta.env.VITE_API_BASE_URL ?? '/api/v1'

/**
 * Interim auth seam (specs/001-application-management/research.md §2): a
 * single workspace-scoped token read from the environment, standing in for
 * real session/user authentication until that prerequisite feature ships.
 */
function workspaceToken(): string {
  return import.meta.env.VITE_WORKSPACE_TOKEN ?? ''
}

export async function apiRequest<T>(
  path: string,
  options: { method?: string; body?: unknown } = {},
): Promise<T> {
  const response = await fetch(`${API_BASE_URL}${path}`, {
    method: options.method ?? 'GET',
    headers: {
      'Content-Type': 'application/json',
      'X-Workspace-Token': workspaceToken(),
    },
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  })

  const body = await response.json().catch(() => ({}))

  if (!response.ok) {
    throw new ApiError(response.status, body as ApiErrorShape)
  }

  return body as T
}
