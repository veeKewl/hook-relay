import { z } from 'zod'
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

const API_BASE_URL = (import.meta.env.VITE_API_BASE_URL ?? '/api/v1').replace(/\/$/, '')
const deliveryBaseUrl =
  import.meta.env.VITE_DELIVERY_API_BASE_URL ??
  (API_BASE_URL.endsWith('/v1') ? API_BASE_URL.replace(/\/v1$/, '/v2') : '/api/v2')

const deliveryOperationsBaseUrl =
  import.meta.env.VITE_DELIVERY_OPERATIONS_API_BASE_URL ??
  (deliveryBaseUrl.endsWith('/v2') ? deliveryBaseUrl.replace(/\/v2$/, '/v3') : '/api/v3')
const apiBaseUrls = {
  v1: API_BASE_URL,
  v2: deliveryBaseUrl,
  v3: deliveryOperationsBaseUrl,
}

const errorSchema = z.object({
  error: z.object({
    code: z.string(),
    message: z.string(),
    details: z.record(z.string(), z.array(z.string())).optional(),
  }),
})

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
  options: { method?: string; version?: keyof typeof apiBaseUrls } & (
    { body?: unknown; jsonBody?: never } | { jsonBody: string; body?: never }
  ) = {},
): Promise<T> {
  const response = await fetch(`${apiBaseUrls[options.version ?? 'v1']}${path}`, {
    method: options.method ?? 'GET',
    headers: {
      'Content-Type': 'application/json',
      'X-Workspace-Token': workspaceToken(),
    },
    body:
      options.jsonBody ??
      (options.body !== undefined ? JSON.stringify(options.body) : undefined),
  })

  const body = await response.json().catch(() => ({}))

  if (!response.ok) {
    const parsed = errorSchema.safeParse(body)
    throw new ApiError(
      response.status,
      parsed.success
        ? parsed.data
        : {
            error: {
              code: 'request_failed',
              message: 'The server could not complete the request.',
            },
          },
    )
  }

  return body as T
}
