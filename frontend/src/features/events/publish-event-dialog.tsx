import { useEffect, useState } from 'react'
import { useForm, Controller } from 'react-hook-form'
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
import {
  publishTestEventSchema,
  type PublishTestEventInput,
} from '@/features/events/schemas'
import { usePublishTestEvent } from '@/features/events/queries'
import { useEventTypes } from '@/features/endpoints/queries'
import { samplePayload } from '@/lib/sample-payloads'
import { ApiError } from '@/lib/api/http-client'
import type { Application } from '@/lib/api/types'
import type { EventType } from '@/lib/types'

function testPayload(type: string) {
  return type === 'task.completed'
    ? { task_id: 123, title: 'Synthetic delivery check', status: 'DONE' }
    : samplePayload(type as EventType)
}

function supportedEventTypes(
  application: Application | undefined,
  catalog: string[],
): string[] {
  if (!application || application.supported_event_types === null) return catalog
  return application.supported_event_types
}

export function PublishEventButton({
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
        <PublishEventForm
          applications={applications}
          defaultApplicationId={defaultApplicationId}
          onDone={() => setOpen(false)}
        />
      </DialogContent>
    </Dialog>
  )
}

function PublishEventForm({
  applications,
  defaultApplicationId,
  onDone,
}: {
  applications: Application[]
  defaultApplicationId?: string
  onDone: () => void
}) {
  const publishEvent = usePublishTestEvent()
  const { data: eventTypesData } = useEventTypes()
  const catalog = eventTypesData?.data ?? []

  const form = useForm<PublishTestEventInput>({
    resolver: zodResolver(publishTestEventSchema),
    defaultValues: {
      application_id: defaultApplicationId ?? applications[0]?.id ?? '',
      type: catalog[0] ?? '',
      payload: JSON.stringify(testPayload(catalog[0] ?? 'order.created'), null, 2),
    },
  })

  const applicationId = form.watch('application_id')
  const type = form.watch('type')
  const selectedApplication = applications.find((a) => a.id === applicationId)
  const availableEventTypes = supportedEventTypes(selectedApplication, catalog)

  useEffect(() => {
    if (type) form.setValue('payload', JSON.stringify(testPayload(type), null, 2))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [type])

  async function onSubmit(values: PublishTestEventInput) {
    try {
      const result = await publishEvent.mutateAsync({
        applicationId: values.application_id,
        payload: { type: values.type, dataJson: values.payload },
      })
      const deliveryCount = result.data.deliveries.length
      if (deliveryCount === 0) {
        toast.warning('Event published, but no active endpoint is subscribed to it.')
      } else {
        toast.success(`Event accepted. ${deliveryCount} matching delivery record(s).`)
      }
      onDone()
    } catch (error) {
      toast.error(error instanceof ApiError ? error.message : 'Failed to publish event.')
    }
  }

  return (
    <form onSubmit={form.handleSubmit(onSubmit)} className="space-y-4">
      <DialogHeader>
        <DialogTitle>Publish test event</DialogTitle>
        <DialogDescription>
          Publishes a real event from this application through the live API.
        </DialogDescription>
      </DialogHeader>

      <div className="grid grid-cols-2 gap-3">
        <div className="space-y-1.5">
          <Label htmlFor="application_id">Application</Label>
          <Controller
            control={form.control}
            name="application_id"
            render={({ field }) => (
              <Select value={field.value} onValueChange={field.onChange}>
                <SelectTrigger id="application_id" className="w-full">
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
            )}
          />
          {form.formState.errors.application_id && (
            <p className="text-xs text-destructive">
              {form.formState.errors.application_id.message}
            </p>
          )}
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="type">Event type</Label>
          <Controller
            control={form.control}
            name="type"
            render={({ field }) => (
              <Select value={field.value} onValueChange={field.onChange}>
                <SelectTrigger id="type" className="w-full">
                  <SelectValue placeholder="Select event" />
                </SelectTrigger>
                <SelectContent>
                  {availableEventTypes.map((t) => (
                    <SelectItem key={t} value={t}>
                      {t}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            )}
          />
        </div>
      </div>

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
