import { useInfiniteQuery, useQuery } from '@tanstack/react-query'
import {
  getDelivery,
  listDeliveries,
  type ListDeliveriesParams,
} from '@/lib/api/deliveries'
import type { DeliveryStatus } from '@/lib/api/types'

const deliveriesKey = (filters: Omit<ListDeliveriesParams, 'cursor'>) =>
  ['real-deliveries', filters] as const

export function useDeliveriesList(
  filters: Omit<ListDeliveriesParams, 'cursor' | 'limit'> = {},
) {
  return useInfiniteQuery({
    queryKey: deliveriesKey(filters),
    queryFn: ({ pageParam }: { pageParam?: string }) =>
      listDeliveries({ ...filters, cursor: pageParam }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (lastPage) => lastPage.meta.next_cursor ?? undefined,
    refetchInterval: 2000,
  })
}

const TERMINAL_STATUSES: DeliveryStatus[] = ['delivered', 'failed']

// Polls while a delivery's own status is still pending/processing (SC-008:
// reflect a destination's response within 5s of it actually responding,
// without a manual page refresh) and stops once it reaches a terminal
// status.
export function useDelivery(id: string | undefined) {
  return useQuery({
    queryKey: ['real-delivery', id],
    queryFn: () => getDelivery(id as string),
    enabled: Boolean(id),
    refetchInterval: (query) => {
      const status = query.state.data?.data.status
      if (!status || TERMINAL_STATUSES.includes(status)) return false
      return 2000
    },
  })
}
