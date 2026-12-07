import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
} from '@/components/ui/sheet'
import { DeliveryStatusBadge } from '@/features/deliveries/status-badges'
import { AttemptTimeline } from '@/features/deliveries/attempt-timeline'
import { useDelivery } from '@/features/deliveries/queries'
import { useApplicationsMap } from '@/features/applications/queries'
import { truncateMiddle } from '@/lib/format'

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
              <AttemptTimeline attempts={delivery.attempts} />
            </div>
          </>
        )}
      </SheetContent>
    </Sheet>
  )
}
