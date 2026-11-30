import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  createEndpoint,
  listEndpoints,
  setEndpointActive,
  updateEndpoint,
} from '@/lib/mock-engine/api'
import type { CreateEndpointInput } from '@/lib/schemas'

export function endpointsKey(applicationId?: string) {
  return ['endpoints', applicationId ?? 'all'] as const
}

export function useEndpoints(applicationId?: string) {
  return useQuery({
    queryKey: endpointsKey(applicationId),
    queryFn: () => listEndpoints(applicationId),
  })
}

export function useCreateEndpoint() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: CreateEndpointInput) => createEndpoint(input),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['endpoints'] })
    },
  })
}

export function useUpdateEndpoint() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({ id, input }: { id: string; input: CreateEndpointInput }) =>
      updateEndpoint(id, input),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['endpoints'] })
    },
  })
}

export function useSetEndpointActive() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({ id, active }: { id: string; active: boolean }) =>
      setEndpointActive(id, active),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['endpoints'] })
    },
  })
}
