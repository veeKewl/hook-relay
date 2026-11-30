import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { listEvents, publishEvent } from '@/lib/mock-engine/api'
import type { PublishEventInput } from '@/lib/schemas'
import { deliveriesKey } from '@/hooks/use-deliveries'

export function eventsKey(applicationId?: string) {
  return ['events', applicationId ?? 'all'] as const
}

export function useEvents(applicationId?: string) {
  return useQuery({
    queryKey: eventsKey(applicationId),
    queryFn: () => listEvents(applicationId),
  })
}

export function usePublishEvent() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: PublishEventInput) => publishEvent(input),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['events'] })
      queryClient.invalidateQueries({ queryKey: deliveriesKey() })
    },
  })
}
