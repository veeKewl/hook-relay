import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  getDelivery,
  listDeliveries,
  replayDelivery,
  type DeliveryFilters,
} from '@/lib/mock-engine/api'
import { hasActiveDeliveries } from '@/lib/mock-engine/scheduler'
import type { Delivery } from '@/lib/types'

export function deliveriesKey(filters: DeliveryFilters = {}) {
  return ['deliveries', filters] as const
}

/** Polls while any delivery in the result set is still pending/retrying, so the
 * UI reflects the simulated retry loop without a custom event bus. */
export function useDeliveries(filters: DeliveryFilters = {}) {
  return useQuery({
    queryKey: deliveriesKey(filters),
    queryFn: () => listDeliveries(filters),
    refetchInterval: (query) =>
      hasActiveDeliveries(query.state.data ?? []) ? 1000 : false,
  })
}

export function useDelivery(id: string | undefined) {
  return useQuery({
    queryKey: ['delivery', id],
    queryFn: () => getDelivery(id as string),
    enabled: Boolean(id),
    refetchInterval: (query) => {
      const d = query.state.data as Delivery | undefined
      return d && (d.status === 'pending' || d.status === 'retrying') ? 1000 : false
    },
  })
}

export function useReplayDelivery() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (id: string) => replayDelivery(id),
    onSuccess: (_data, id) => {
      queryClient.invalidateQueries({ queryKey: ['deliveries'] })
      queryClient.invalidateQueries({ queryKey: ['delivery', id] })
    },
  })
}
