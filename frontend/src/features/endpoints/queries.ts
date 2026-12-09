import {
  useInfiniteQuery,
  useMutation,
  useQuery,
  useQueryClient,
} from '@tanstack/react-query'
import {
  createEndpoint,
  createEventSubscription,
  deleteEventSubscription,
  getEndpoint,
  listEndpoints,
  rotateEndpointSecret,
  updateEndpoint,
  type CreateEndpointPayload,
  type ListEndpointsParams,
  type UpdateEndpointPayload,
} from '@/lib/api/endpoints'
import { getEventTypes } from '@/lib/api/event-types'

function endpointsKey(filters: Omit<ListEndpointsParams, 'cursor'>) {
  return ['real-endpoints', filters] as const
}

function invalidateEndpoints(
  queryClient: ReturnType<typeof useQueryClient>,
  id?: string,
) {
  queryClient.invalidateQueries({ queryKey: ['real-endpoints'] })
  if (id) queryClient.invalidateQueries({ queryKey: ['real-endpoint', id] })
}

export function useEventTypes() {
  return useQuery({
    queryKey: ['event-types'],
    queryFn: getEventTypes,
    staleTime: Infinity,
  })
}

export function useEndpointsList(
  filters: Omit<ListEndpointsParams, 'cursor' | 'limit'> = {},
) {
  return useInfiniteQuery({
    queryKey: endpointsKey(filters),
    queryFn: ({ pageParam }: { pageParam?: string }) =>
      listEndpoints({ ...filters, cursor: pageParam }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (lastPage) => lastPage.meta.next_cursor ?? undefined,
  })
}

export function useEndpoint(id: string | undefined) {
  return useQuery({
    queryKey: ['real-endpoint', id],
    queryFn: () => getEndpoint(id as string),
    enabled: Boolean(id),
  })
}

export function useCreateEndpoint() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (payload: CreateEndpointPayload) => createEndpoint(payload),
    onSuccess: () => invalidateEndpoints(queryClient),
  })
}

export function useUpdateEndpoint() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({ id, payload }: { id: string; payload: UpdateEndpointPayload }) =>
      updateEndpoint(id, payload),
    onSuccess: (_result, { id }) => invalidateEndpoints(queryClient, id),
  })
}

export function useRotateEndpointSecret() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (id: string) => rotateEndpointSecret(id),
    onSuccess: (_result, id) => invalidateEndpoints(queryClient, id),
  })
}

export function useAddEventSubscription() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({ endpointId, eventType }: { endpointId: string; eventType: string }) =>
      createEventSubscription(endpointId, eventType),
    onSuccess: (_result, { endpointId }) => invalidateEndpoints(queryClient, endpointId),
  })
}

export function useRemoveEventSubscription() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({
      endpointId,
      subscriptionId,
    }: {
      endpointId: string
      subscriptionId: string
    }) => deleteEventSubscription(endpointId, subscriptionId),
    onSuccess: (_result, { endpointId }) => invalidateEndpoints(queryClient, endpointId),
  })
}
