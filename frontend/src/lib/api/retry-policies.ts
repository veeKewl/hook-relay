import { z } from 'zod'
import { apiRequest } from './http-client'
import {
  retryPolicySchema,
  type RetryPolicy,
} from '@/features/applications/retry-policy-schemas'

const appEnvelope = z.object({ data: z.object({ policy: retryPolicySchema }) })
const endpointEnvelope = z.object({
  data: z.object({
    override: retryPolicySchema.nullable(),
    effective_policy: retryPolicySchema,
    source: z.enum(['application', 'endpoint']),
  }),
})

function route(application: boolean, id: string) {
  return `/${application ? 'applications' : 'endpoints'}/${encodeURIComponent(id)}/retry_policy`
}

export async function readRetryPolicy(application: boolean, id: string) {
  return parsePolicy(application, await apiRequest<unknown>(route(application, id)))
}

export async function saveRetryPolicy(
  application: boolean,
  id: string,
  policy: RetryPolicy | null,
) {
  const body = application ? { policy } : { override: policy }
  return parsePolicy(
    application,
    await apiRequest<unknown>(route(application, id), { method: 'PUT', body }),
  )
}

function parsePolicy(application: boolean, response: unknown) {
  if (application) {
    return { policy: appEnvelope.parse(response).data.policy, source: null }
  }
  const { effective_policy, source } = endpointEnvelope.parse(response).data
  return { policy: effective_policy, source }
}
