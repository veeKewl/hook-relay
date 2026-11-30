import type { EventType } from '@/lib/types'
import { EventTypeBadge } from '@/features/events/event-type-badge'

export function SubscribedEventsList({
  events,
  max = 2,
}: {
  events: EventType[]
  max?: number
}) {
  const visible = events.slice(0, max)
  const remaining = events.length - visible.length

  return (
    <div className="flex flex-wrap items-center gap-1">
      {visible.map((type) => (
        <EventTypeBadge key={type} type={type} />
      ))}
      {remaining > 0 && (
        <span className="text-xs text-muted-foreground">+{remaining} more</span>
      )}
    </div>
  )
}
