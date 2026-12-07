import { RotateCw } from 'lucide-react'
import { toast } from 'sonner'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetFooter,
  SheetHeader,
  SheetTitle,
} from '@/components/ui/sheet'
import { Button } from '@/components/ui/button'
import { DeliveryStatusBadge } from '@/components/status-badge'
import { AttemptTimeline } from '@/features/failed-deliveries/mock-attempt-timeline'
import { useDelivery, useReplayDelivery } from '@/hooks/use-deliveries'
import { useApplicationsMap } from '@/hooks/use-applications-map'
import { useEndpoints } from '@/hooks/use-endpoints'
import { useEvents } from '@/hooks/use-events'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { truncateMiddle } from '@/lib/format'

// Kept entirely on the mock engine, same as the rest of this page (FR-042)
// — a self-contained fork of the now-real features/deliveries/delivery-detail-sheet.tsx,
// which this page must NOT share, since that one now fetches by id from the
// real API and this page's delivery ids are simulated, not real.
export function MockDeliveryDetailSheet({
  deliveryId,
  onOpenChange,
}: {
  deliveryId: string | null
  onOpenChange: (open: boolean) => void
}) {
  const { data: delivery } = useDelivery(deliveryId ?? undefined)
  const replay = useReplayDelivery()
  const applicationsMap = useApplicationsMap()
  const { data: endpoints } = useEndpoints()
  const { data: events } = useEvents()

  const endpoint = endpoints?.find((e) => e.id === delivery?.endpointId)
  const event = events?.find((e) => e.id === delivery?.eventId)

  async function handleReplay() {
    if (!delivery) return
    await replay.mutateAsync(delivery.id)
    toast.info('Replay dispatched — watch the new attempt below.')
  }

  return (
    <Sheet open={deliveryId !== null} onOpenChange={onOpenChange}>
      <SheetContent className="w-full overflow-y-auto sm:max-w-xl">
        {delivery && (
          <>
            <SheetHeader>
              <SheetTitle className="flex items-center gap-2">
                {event && <EventTypeBadge type={event.type} />}
                <DeliveryStatusBadge status={delivery.status} />
              </SheetTitle>
              <SheetDescription>
                {applicationsMap.get(delivery.applicationId) ?? 'Unknown application'} →{' '}
                {endpoint ? truncateMiddle(endpoint.url, 36) : 'Unknown endpoint'}
              </SheetDescription>
            </SheetHeader>
            <div className="flex-1 space-y-4 px-4">
              <AttemptTimeline attempts={delivery.attempts} />
            </div>
            <SheetFooter>
              <Button
                variant={delivery.status === 'failed' ? 'default' : 'outline'}
                onClick={handleReplay}
                disabled={
                  replay.isPending ||
                  delivery.status === 'pending' ||
                  delivery.status === 'retrying'
                }
              >
                <RotateCw className="size-4" />
                {replay.isPending ? 'Replaying…' : 'Replay delivery'}
              </Button>
            </SheetFooter>
          </>
        )}
      </SheetContent>
    </Sheet>
  )
}
