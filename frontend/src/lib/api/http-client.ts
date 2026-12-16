import { z } from 'zod'
import { operatorCsrfToken } from '@/features/operator/operator-api'
import { isOperatorBuild, operatorSessionExpired } from './runtime'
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
  v4: '/api/v4',
}

const errorSchema = z.object({
  error: z.object({
    code: z.string(),
    message: z.string(),
    details: z.record(z.string(), z.array(z.string())).optional(),
  }),
})

export async function apiRequest<T>(
  path: string,
  options: { method?: string; version?: keyof typeof apiBaseUrls } & (
    { body?: unknown; jsonBody?: never } | { jsonBody: string; body?: never }
  ) = {},
): Promise<T> {
  const method = options.method ?? 'GET'
  const operator = isOperatorBuild()
  const headers = new Headers({ 'Content-Type': 'application/json' })
  if (operator && method !== 'GET' && method !== 'HEAD') {
    headers.set('X-CSRF-Token', await operatorCsrfToken())
  } else if (!operator && (import.meta.env.DEV || import.meta.env.MODE === 'test')) {
    headers.set('X-Workspace-Token', import.meta.env.VITE_WORKSPACE_TOKEN ?? '')
  }
  const version = options.version ?? 'v1'
  const response = await fetch(
    `${operator ? `/api/${version}` : apiBaseUrls[version]}${path}`,
    {
      method,
      headers,
      credentials: 'same-origin',
      body:
        options.jsonBody ??
        (options.body !== undefined ? JSON.stringify(options.body) : undefined),
    },
  )

  const body = await response.json().catch(() => ({}))

  if (!response.ok) {
    if (operator && response.status === 401) {
      window.dispatchEvent(new Event(operatorSessionExpired))
    }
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
