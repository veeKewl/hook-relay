import { apiRequest } from '@/lib/api/http-client'
import type {
  ApplicationApiKey,
  ApplicationApiKeyWithToken,
  ItemResponse,
} from '@/lib/api/types'

// Not paginated (contracts/application-api-keys-api.md): an application's
// key count is expected to stay small.
export function listApiKeys(
  applicationId: string,
): Promise<{ data: ApplicationApiKey[] }> {
  return apiRequest<{ data: ApplicationApiKey[] }>(
    `/applications/${applicationId}/api_keys`,
  )
}

export function createApiKey(
  applicationId: string,
  label: string,
): Promise<ItemResponse<ApplicationApiKeyWithToken>> {
  return apiRequest<ItemResponse<ApplicationApiKeyWithToken>>(
    `/applications/${applicationId}/api_keys`,
    { method: 'POST', body: { label } },
  )
}

export function revokeApiKey(
  applicationId: string,
  id: string,
): Promise<ItemResponse<ApplicationApiKey>> {
  return apiRequest<ItemResponse<ApplicationApiKey>>(
    `/applications/${applicationId}/api_keys/${id}`,
    { method: 'DELETE' },
  )
}
