import { useEffect, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Button } from '@/components/ui/button'
import { ReplayAction } from './replay-action'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
} from '@/components/ui/sheet'
import { DeliveryStatusBadge } from '@/features/deliveries/status-badges'
import { AttemptTimeline } from '@/features/deliveries/attempt-timeline'
import {
  activeDelivery,
  useAttempts,
  useDelivery,
  useReplayHistory,
} from '@/features/deliveries/queries'
import { useApplicationsMap } from '@/features/applications/queries'
import { absoluteTime, truncateMiddle } from '@/lib/format'

export function DeliveryDetailSheet({
  deliveryId,
  onOpenChange,
}: {
  deliveryId: string | null
  onOpenChange: (open: boolean) => void
}) {
  const { data, isLoading, isError, refetch } = useDelivery(deliveryId ?? undefined)
  const delivery = data?.data
  const applicationsMap = useApplicationsMap()
  const queryClient = useQueryClient()
  const attempts = useAttempts(deliveryId ?? undefined, activeDelivery(delivery?.status))
  const [historyId, setHistoryId] = useState<string | null>(null)
  const history = useReplayHistory(
    historyId === deliveryId ? (historyId ?? undefined) : undefined,
  )

  useEffect(
    function resetDeliveryState() {
      if (!deliveryId) return
      void queryClient.invalidateQueries({ queryKey: ['real-attempts', deliveryId] })
      void queryClient.invalidateQueries({
        queryKey: ['real-replay-history', deliveryId],
      })
    },
    [deliveryId, delivery?.updated_at, delivery?.status, queryClient],
  )

  return (
    <Sheet open={deliveryId !== null} onOpenChange={onOpenChange}>
      <SheetContent className="w-full overflow-y-auto sm:max-w-xl">
        {!delivery && (
          <SheetHeader>
            <SheetTitle>Delivery details</SheetTitle>
            <SheetDescription>
              {isLoading ? 'Loading delivery…' : 'Delivery history'}
            </SheetDescription>
            {isError && (
              <button className="text-sm underline" onClick={() => void refetch()}>
                Could not load delivery. Retry
              </button>
            )}
          </SheetHeader>
        )}
        {delivery && (
          <>
            <SheetHeader>
              <SheetTitle className="flex items-center gap-2">
                <DeliveryStatusBadge status={delivery.status} />
              </SheetTitle>
              <SheetDescription>
                {applicationsMap.get(delivery.application_id) ?? 'Unknown application'} →{' '}
                {truncateMiddle(delivery.destination_origin ?? 'Unavailable', 36)}
              </SheetDescription>
            </SheetHeader>
            <div className="flex-1 space-y-4 px-4">
              {delivery.next_retry_at && (
                <p className="text-sm" role="status">
                  Next retry {absoluteTime(delivery.next_retry_at)}
                </p>
              )}
              {delivery.last_failure_reason && (
                <p className="text-sm text-muted-foreground">
                  {delivery.last_failure_reason.message}
                </p>
              )}
              {delivery.latest_replay && (
                <p className="text-sm">
                  Replay {delivery.latest_replay.execution_status ?? 'queued'}
                  {delivery.latest_replay.execution_failure_reason
                    ? ` · ${delivery.latest_replay.execution_failure_reason.message}`
                    : ''}
                </p>
              )}
              <ReplayAction delivery={delivery} />
              {attempts.isPending && <p className="text-sm">Loading attempts…</p>}
              {attempts.isError && (
                <Button variant="outline" onClick={() => void attempts.refetch()}>
                  Retry attempt history
                </Button>
              )}
              {attempts.data && (
                <AttemptTimeline
                  attempts={attempts.data.pages.flatMap((page) => page.data)}
                />
              )}
              {attempts.hasNextPage && (
                <Button
                  variant="outline"
                  onClick={() => void attempts.fetchNextPage()}
                  disabled={attempts.isFetchingNextPage}
                >
                  Load more attempts
                </Button>
              )}
              <Button
                variant="ghost"
                onClick={() => setHistoryId(historyId === deliveryId ? null : deliveryId)}
              >
                {historyId === deliveryId ? 'Hide replay history' : 'Show replay history'}
              </Button>
              {historyId === deliveryId && history.isError && (
                <Button variant="outline" onClick={() => void history.refetch()}>
                  Retry replay history
                </Button>
              )}
              {history.data && historyId === deliveryId && (
                <ul className="space-y-2 text-sm" aria-label="Replay history">
                  {history.data.pages
                    .flatMap((page) => page.data)
                    .map((receipt) => (
                      <li key={receipt.id}>
                        {absoluteTime(receipt.result_at)} ·{' '}
                        {receipt.execution_status ?? receipt.admission_status}
                        {receipt.initiator_workspace_id && (
                          <span className="block text-xs text-muted-foreground">
                            Workspace {receipt.initiator_workspace_id}
                          </span>
                        )}
                        {
                          (receipt.execution_failure_reason ?? receipt.refusal_reason)
                            ?.message
                        }
                      </li>
                    ))}
                  {history.data.pages.every((page) => page.data.length === 0) && (
                    <li>No replay requests.</li>
                  )}
                </ul>
              )}
              {historyId === deliveryId && history.hasNextPage && (
                <Button variant="outline" onClick={() => void history.fetchNextPage()}>
                  Load more replay requests
                </Button>
              )}
            </div>
          </>
        )}
      </SheetContent>
    </Sheet>
  )
}
