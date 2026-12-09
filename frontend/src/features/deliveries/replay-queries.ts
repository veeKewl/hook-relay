import { useMutation, useQueryClient } from '@tanstack/react-query'
import {
  confirmReplay,
  previewReplay,
  type ReplayPreview,
} from '@/lib/api/delivery-replays'

export function useReplayPreview() {
  return useMutation({ mutationFn: previewReplay })
}

export function useConfirmReplay() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({
      preview,
      acknowledged,
    }: {
      preview: ReplayPreview
      acknowledged: string[]
    }) => confirmReplay(preview, acknowledged),
    onSuccess: () => {
      for (const key of [
        'real-delivery',
        'real-deliveries',
        'real-attempts',
        'real-replay-history',
        'real-event',
        'real-events',
        'failed-deliveries',
        'delivery-metrics',
      ]) {
        void queryClient.invalidateQueries({ queryKey: [key] })
      }
    },
  })
}
