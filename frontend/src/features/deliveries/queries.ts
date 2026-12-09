import { useInfiniteQuery, useQuery } from '@tanstack/react-query'
import {
  getDelivery,
  listAttempts,
  listDeliveries,
  listReplayHistory,
  type ListDeliveriesParams,
} from '@/lib/api/deliveries'
import type { EffectiveStatus } from './schemas'

export function activeDelivery(status?: EffectiveStatus) {
  return status === 'pending' || status === 'processing' || status === 'scheduled'
}

export function useDeliveriesList(
  filters: Omit<ListDeliveriesParams, 'cursor' | 'limit'> = {},
) {
  return useInfiniteQuery({
    queryKey: ['real-deliveries', filters],
    queryFn: ({ pageParam }: { pageParam?: string }) =>
      listDeliveries({ ...filters, cursor: pageParam }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (lastPage) => lastPage.meta.next_cursor ?? undefined,
    refetchInterval: 2000,
  })
}

export function useDelivery(id: string | undefined) {
  return useQuery({
    queryKey: ['real-delivery', id],
    queryFn: () => getDelivery(id ?? ''),
    enabled: Boolean(id),
    refetchInterval: ({ state }) =>
      activeDelivery(state.data?.data.status) ||
      state.data?.data.replay_eligibility.reason?.code === 'unresolved_send'
        ? 2000
        : false,
  })
}

export function useAttempts(id: string | undefined, refresh: boolean) {
  return useInfiniteQuery({
    queryKey: ['real-attempts', id],
    queryFn: ({ pageParam }) => listAttempts(id ?? '', pageParam),
    enabled: Boolean(id),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (page) => page.meta.next_cursor ?? undefined,
    refetchInterval: refresh ? 2000 : false,
  })
}

export function useReplayHistory(id: string | undefined) {
  return useInfiniteQuery({
    queryKey: ['real-replay-history', id],
    queryFn: ({ pageParam }) => listReplayHistory(id ?? '', pageParam),
    enabled: Boolean(id),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (page) => page.meta.next_cursor ?? undefined,
  })
}
