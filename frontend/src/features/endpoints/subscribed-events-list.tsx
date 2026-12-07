import { useState } from 'react'
import { Plus, X } from 'lucide-react'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import {
  useAddEventSubscription,
  useRemoveEventSubscription,
} from '@/features/endpoints/queries'
import type { EventSubscription } from '@/lib/api/types'

export function SubscribedEventsList({
  endpointId,
  subscriptions,
  availableEventTypes,
}: {
  endpointId: string
  subscriptions: EventSubscription[]
  availableEventTypes: string[]
}) {
  const [selected, setSelected] = useState('')
  const addSubscription = useAddEventSubscription()
  const removeSubscription = useRemoveEventSubscription()

  const subscribedTypes = new Set(subscriptions.map((s) => s.event_type))
  const addableTypes = availableEventTypes.filter((type) => !subscribedTypes.has(type))

  async function handleAdd() {
    if (!selected) return
    const result = await addSubscription.mutateAsync({ endpointId, eventType: selected })
    setSelected('')
    if (result.error?.code === 'already_subscribed') {
      toast.message('Already subscribed to this event.')
    } else {
      toast.success(`Subscribed to ${selected}.`)
    }
  }

  async function handleRemove(subscription: EventSubscription) {
    await removeSubscription.mutateAsync({ endpointId, subscriptionId: subscription.id })
    toast.success(`Removed ${subscription.event_type}.`)
  }

  return (
    <div className="space-y-2">
      <div className="flex flex-wrap items-center gap-1">
        {subscriptions.length === 0 && (
          <span className="text-xs text-muted-foreground">No subscriptions</span>
        )}
        {subscriptions.map((subscription) => (
          <span key={subscription.id} className="flex items-center gap-1">
            <EventTypeBadge type={subscription.event_type} />
            <button
              type="button"
              onClick={() => handleRemove(subscription)}
              aria-label={`Remove ${subscription.event_type}`}
              className="text-muted-foreground hover:text-destructive"
            >
              <X className="size-3" />
            </button>
          </span>
        ))}
      </div>
      {addableTypes.length > 0 && (
        <div className="flex items-center gap-2">
          <Select value={selected} onValueChange={setSelected}>
            <SelectTrigger
              className="h-8 w-48 text-xs"
              aria-label="Add event subscription"
            >
              <SelectValue placeholder="Add subscription…" />
            </SelectTrigger>
            <SelectContent>
              {addableTypes.map((type) => (
                <SelectItem key={type} value={type}>
                  {type}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
          <Button
            type="button"
            variant="ghost"
            size="icon-sm"
            disabled={!selected || addSubscription.isPending}
            onClick={handleAdd}
            aria-label="Add subscription"
          >
            <Plus className="size-3.5" />
          </Button>
        </div>
      )}
    </div>
  )
}
