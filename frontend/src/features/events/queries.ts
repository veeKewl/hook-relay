import {
  useInfiniteQuery,
  useMutation,
  useQuery,
  useQueryClient,
} from '@tanstack/react-query'
import {
  getEvent,
  listEvents,
  publishTestEvent,
  type ListEventsParams,
  type PublishEventPayload,
} from '@/lib/api/events'

import { activeDelivery } from '@/features/deliveries/queries'

function eventsKey(filters: Omit<ListEventsParams, 'cursor' | 'limit'>) {
  return ['real-events', filters] as const
}

export function useEventsList(filters: Omit<ListEventsParams, 'cursor' | 'limit'> = {}) {
  return useInfiniteQuery({
    queryKey: eventsKey(filters),
    queryFn: ({ pageParam }: { pageParam?: string }) =>
      listEvents({ ...filters, cursor: pageParam }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (lastPage) => lastPage.meta.next_cursor ?? undefined,
  })
}

export function useEvent(id: string | undefined) {
  return useQuery({
    queryKey: ['real-event', id],
    queryFn: () => getEvent(id as string),
    enabled: Boolean(id),
    refetchInterval: (query) =>
      query.state.data?.data.deliveries.some(({ status, effective_status }) =>
        activeDelivery(effective_status ?? status),
      )
        ? 2000
        : false,
  })
}

export function usePublishTestEvent() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({
      applicationId,
      payload,
    }: {
      applicationId: string
      payload: PublishEventPayload
    }) => publishTestEvent(applicationId, payload),
    onSuccess() {
      queryClient.invalidateQueries({ queryKey: ['real-events'] })
      queryClient.invalidateQueries({ queryKey: ['real-deliveries'] })
      queryClient.invalidateQueries({ queryKey: ['delivery-metrics'] })
    },
  })
}
