import { useEffect, useState } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Zap } from 'lucide-react'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from '@/components/ui/dialog'
import { Label } from '@/components/ui/label'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { Textarea } from '@/components/ui/textarea'
import { publishEventSchema, type PublishEventInput } from '@/lib/schemas'
import { EVENT_TYPES, type Application } from '@/lib/types'
import { samplePayload } from '@/lib/sample-payloads'
import { usePublishEvent } from '@/hooks/use-events'
import { useEndpoints } from '@/hooks/use-endpoints'

// Kept entirely on the mock engine (FR-042) — a self-contained fork of the
// now-real features/events/publish-event-dialog.tsx, which this
// (still-simulated) Overview page must not share.
export function MockPublishEventButton({
  applications,
  defaultApplicationId,
}: {
  applications: Application[]
  defaultApplicationId?: string
}) {
  const [open, setOpen] = useState(false)

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button disabled={applications.length === 0}>
          <Zap className="size-4" />
          Publish test event
        </Button>
      </DialogTrigger>
      <DialogContent className="max-w-lg">
        <MockPublishEventForm
          applications={applications}
          defaultApplicationId={defaultApplicationId}
          onDone={() => setOpen(false)}
        />
      </DialogContent>
    </Dialog>
  )
}

function MockPublishEventForm({
  applications,
  defaultApplicationId,
  onDone,
}: {
  applications: Application[]
  defaultApplicationId?: string
  onDone: () => void
}) {
  const publishEvent = usePublishEvent()
  const form = useForm<PublishEventInput>({
    resolver: zodResolver(publishEventSchema),
    defaultValues: {
      applicationId: defaultApplicationId ?? applications[0]?.id ?? '',
      type: EVENT_TYPES[0],
      payload: JSON.stringify(samplePayload(EVENT_TYPES[0]), null, 2),
    },
  })

  const applicationId = form.watch('applicationId')
  const type = form.watch('type')
  const { data: endpoints } = useEndpoints(applicationId)
  const matchingEndpoints = (endpoints ?? []).filter(
    (e) => e.active && e.subscribedEvents.includes(type),
  )

  useEffect(() => {
    form.setValue('payload', JSON.stringify(samplePayload(type), null, 2))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [type])

  async function onSubmit(values: PublishEventInput) {
    const result = await publishEvent.mutateAsync(values)
    if (result.deliveries.length === 0) {
      toast.warning('Event published, but no active endpoint is subscribed to it.')
    } else {
      toast.success(
        `Event published — ${result.deliveries.length} delivery attempt(s) dispatched.`,
      )
    }
    onDone()
  }

  return (
    <form onSubmit={form.handleSubmit(onSubmit)} className="space-y-4">
      <DialogHeader>
        <DialogTitle>Publish test event</DialogTitle>
        <DialogDescription>
          Simulates publishing an event from this application. No real network requests
          are made.
        </DialogDescription>
      </DialogHeader>

      <div className="grid grid-cols-2 gap-3">
        <div className="space-y-1.5">
          <Label htmlFor="applicationId">Application</Label>
          <Select
            value={applicationId}
            onValueChange={(v) => form.setValue('applicationId', v)}
          >
            <SelectTrigger id="applicationId" className="w-full">
              <SelectValue placeholder="Select application" />
            </SelectTrigger>
            <SelectContent>
              {applications.map((app) => (
                <SelectItem key={app.id} value={app.id}>
                  {app.name}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
          {form.formState.errors.applicationId && (
            <p className="text-xs text-destructive">
              {form.formState.errors.applicationId.message}
            </p>
          )}
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="type">Event type</Label>
          <Select
            value={type}
            onValueChange={(v) => form.setValue('type', v as PublishEventInput['type'])}
          >
            <SelectTrigger id="type" className="w-full">
              <SelectValue placeholder="Select event" />
            </SelectTrigger>
            <SelectContent>
              {EVENT_TYPES.map((t) => (
                <SelectItem key={t} value={t}>
                  {t}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
      </div>

      <p className="text-xs text-muted-foreground">
        {matchingEndpoints.length === 0
          ? 'No active endpoint is subscribed to this event — publishing will record the event with no deliveries.'
          : `Will dispatch to ${matchingEndpoints.length} subscribed endpoint${matchingEndpoints.length === 1 ? '' : 's'}.`}
      </p>

      <div className="space-y-1.5">
        <Label htmlFor="payload">Payload (JSON)</Label>
        <Textarea
          id="payload"
          rows={8}
          className="font-mono text-xs"
          {...form.register('payload')}
        />
        {form.formState.errors.payload && (
          <p className="text-xs text-destructive">
            {form.formState.errors.payload.message}
          </p>
        )}
      </div>

      <DialogFooter>
        <Button type="submit" disabled={publishEvent.isPending}>
          {publishEvent.isPending ? 'Publishing…' : 'Publish event'}
        </Button>
      </DialogFooter>
    </form>
  )
}
