import { Link } from 'react-router'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
} from '@/components/ui/sheet'
import { EmptyState } from '@/components/empty-state'
import { JsonViewer } from '@/components/json-viewer'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { useEvent } from '@/features/events/queries'
import { Inbox } from 'lucide-react'

export function EventDetailSheet({
  eventId,
  onOpenChange,
}: {
  eventId: string | null
  onOpenChange: (open: boolean) => void
}) {
  const { data, isLoading, isError, refetch } = useEvent(eventId ?? undefined)
  const event = data?.data

  return (
    <Sheet open={eventId !== null} onOpenChange={onOpenChange}>
      <SheetContent className="w-full overflow-y-auto sm:max-w-xl">
        {!event && (
          <SheetHeader>
            <SheetTitle>Event details</SheetTitle>
            <SheetDescription>
              {isLoading ? 'Loading event…' : 'Event history'}
            </SheetDescription>
            {isError && (
              <button className="text-sm underline" onClick={() => void refetch()}>
                Could not load event. Retry
              </button>
            )}
          </SheetHeader>
        )}
        {event && (
          <>
            <SheetHeader>
              <SheetTitle className="flex items-center gap-2 font-mono text-sm font-normal">
                <EventTypeBadge type={event.event_type} />
              </SheetTitle>
              <SheetDescription>{event.id}</SheetDescription>
            </SheetHeader>
            <div className="flex-1 space-y-5 px-4">
              <div>
                <p className="mb-1.5 text-xs text-muted-foreground">Payload</p>
                {event.payload_expired_at ? (
                  <p className="text-sm text-muted-foreground">
                    This payload expired under the retention policy. Replay is
                    unavailable.
                  </p>
                ) : (
                  <JsonViewer value={event.payload_json} className="max-h-96" />
                )}
              </div>
              <div>
                <p className="mb-1.5 text-xs text-muted-foreground">
                  Resulting deliveries ({event.deliveries.length})
                </p>
                {event.deliveries.length === 0 ? (
                  <EmptyState
                    icon={Inbox}
                    title="No matching endpoints"
                    description="No webhook endpoint was subscribed to this event type when it was published."
                  />
                ) : (
                  <ul className="space-y-1.5">
                    {event.deliveries.map((delivery) => (
                      <li
                        key={delivery.id}
                        className="flex items-center justify-between rounded-md border border-border px-3 py-2 text-sm"
                      >
                        <span className="font-mono text-xs text-muted-foreground">
                          {delivery.webhook_endpoint_id}
                        </span>
                        <Link
                          className="text-xs font-medium capitalize underline"
                          to={`/deliveries?id=${delivery.id}`}
                        >
                          {delivery.effective_status ?? delivery.status}
                        </Link>
                      </li>
                    ))}
                  </ul>
                )}
              </div>
            </div>
          </>
        )}
      </SheetContent>
    </Sheet>
  )
}
