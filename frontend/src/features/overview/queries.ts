import { useInfiniteQuery, useQuery } from '@tanstack/react-query'
import { getDeliveryMetrics, listEndpointMetrics } from '@/lib/api/delivery-metrics'
import type { ReportFilters } from '@/lib/api/failed-deliveries'

export function useDeliveryMetrics(filters: ReportFilters) {
  return useQuery({
    queryKey: ['delivery-metrics', 'summary', filters],
    queryFn: () => getDeliveryMetrics(filters),
    refetchInterval: 5000,
  })
}

export function useEndpointMetrics(filters: ReportFilters) {
  return useInfiniteQuery({
    queryKey: ['delivery-metrics', 'endpoints', filters],
    queryFn: ({ pageParam }) => listEndpointMetrics(filters, pageParam),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (page) => page.meta.next_cursor ?? undefined,
    refetchInterval: 5000,
  })
}
