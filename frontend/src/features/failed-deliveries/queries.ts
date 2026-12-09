import { useInfiniteQuery } from '@tanstack/react-query'
import { listFailedDeliveries, type FailureFilters } from '@/lib/api/failed-deliveries'

export function useFailedDeliveries(filters: Omit<FailureFilters, 'cursor'>) {
  return useInfiniteQuery({
    queryKey: ['failed-deliveries', filters],
    queryFn: ({ pageParam }) => listFailedDeliveries({ ...filters, cursor: pageParam }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (page) => page.meta.next_cursor ?? undefined,
    refetchInterval: 2000,
  })
}
