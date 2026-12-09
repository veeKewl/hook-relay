import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { createApiKey, listApiKeys, revokeApiKey } from '@/lib/api/application-api-keys'

function apiKeysKey(applicationId: string) {
  return ['real-api-keys', applicationId] as const
}

export function useApiKeys(applicationId: string | undefined) {
  return useQuery({
    queryKey: apiKeysKey(applicationId ?? ''),
    queryFn: () => listApiKeys(applicationId as string),
    select: (response) => response.data,
    enabled: Boolean(applicationId),
  })
}

export function useCreateApiKey(applicationId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (label: string) => createApiKey(applicationId as string, label),
    onSuccess: () => {
      if (applicationId)
        queryClient.invalidateQueries({ queryKey: apiKeysKey(applicationId) })
    },
  })
}

export function useRevokeApiKey(applicationId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (id: string) => revokeApiKey(applicationId as string, id),
    onSuccess: () => {
      if (applicationId)
        queryClient.invalidateQueries({ queryKey: apiKeysKey(applicationId) })
    },
  })
}
