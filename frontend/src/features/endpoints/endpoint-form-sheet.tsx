import { useEffect, useState } from 'react'
import { useForm, Controller } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Plus } from 'lucide-react'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetFooter,
  SheetHeader,
  SheetTitle,
  SheetTrigger,
} from '@/components/ui/sheet'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Checkbox } from '@/components/ui/checkbox'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { createEndpointSchema, type CreateEndpointInput } from '@/lib/schemas'
import { EVENT_TYPES, type Application, type Endpoint } from '@/lib/types'
import { useCreateEndpoint, useUpdateEndpoint } from '@/hooks/use-endpoints'

const BEHAVIOR_LABELS: Record<CreateEndpointInput['simulatedBehavior'], string> = {
  reliable: 'Reliable — succeeds almost every time',
  flaky: 'Flaky — intermittent failures and retries',
  slow: 'Slow — high latency, occasional timeout',
  down: 'Down — every attempt fails',
}

function defaultValues(
  applications: Application[],
  endpoint?: Endpoint,
): CreateEndpointInput {
  if (endpoint) {
    return {
      applicationId: endpoint.applicationId,
      url: endpoint.url,
      description: endpoint.description,
      subscribedEvents: endpoint.subscribedEvents,
      simulatedBehavior: endpoint.simulatedBehavior,
    }
  }
  return {
    applicationId: applications[0]?.id ?? '',
    url: '',
    description: '',
    subscribedEvents: [],
    simulatedBehavior: 'reliable',
  }
}

export function EndpointFormSheet({
  applications,
  endpoint,
  defaultApplicationId,
  trigger,
}: {
  applications: Application[]
  endpoint?: Endpoint
  defaultApplicationId?: string
  trigger?: React.ReactNode
}) {
  const [open, setOpen] = useState(false)
  const createEndpoint = useCreateEndpoint()
  const updateEndpoint = useUpdateEndpoint()
  const isEditing = Boolean(endpoint)

  const form = useForm<CreateEndpointInput>({
    resolver: zodResolver(createEndpointSchema),
    defaultValues: endpoint
      ? defaultValues(applications, endpoint)
      : {
          ...defaultValues(applications),
          applicationId: defaultApplicationId ?? applications[0]?.id ?? '',
        },
  })

  useEffect(() => {
    if (open) form.reset(defaultValues(applications, endpoint))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  async function onSubmit(values: CreateEndpointInput) {
    if (endpoint) {
      await updateEndpoint.mutateAsync({ id: endpoint.id, input: values })
      toast.success('Endpoint updated.')
    } else {
      await createEndpoint.mutateAsync(values)
      toast.success('Endpoint registered.')
    }
    setOpen(false)
  }

  const isPending = createEndpoint.isPending || updateEndpoint.isPending

  return (
    <Sheet open={open} onOpenChange={setOpen}>
      <SheetTrigger asChild>
        {trigger ?? (
          <Button disabled={applications.length === 0}>
            <Plus className="size-4" />
            New endpoint
          </Button>
        )}
      </SheetTrigger>
      <SheetContent className="w-full overflow-y-auto sm:max-w-md">
        <form onSubmit={form.handleSubmit(onSubmit)} className="flex h-full flex-col">
          <SheetHeader>
            <SheetTitle>{isEditing ? 'Edit endpoint' : 'Register endpoint'}</SheetTitle>
            <SheetDescription>
              Configure where events are delivered and how this endpoint should behave in
              the simulation.
            </SheetDescription>
          </SheetHeader>

          <div className="flex-1 space-y-5 px-4">
            <div className="space-y-1.5">
              <Label htmlFor="endpoint-application">Application</Label>
              <Controller
                control={form.control}
                name="applicationId"
                render={({ field }) => (
                  <Select value={field.value} onValueChange={field.onChange}>
                    <SelectTrigger id="endpoint-application" className="w-full">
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
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="endpoint-url">Endpoint URL</Label>
              <Input
                id="endpoint-url"
                placeholder="https://example.com/webhooks/hookrelay"
                className="font-mono text-sm"
                {...form.register('url')}
              />
              {form.formState.errors.url && (
                <p className="text-xs text-destructive">
                  {form.formState.errors.url.message}
                </p>
              )}
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="endpoint-description">Description</Label>
              <Input
                id="endpoint-description"
                placeholder="Partner CRM sync"
                {...form.register('description')}
              />
            </div>

            <div className="space-y-1.5">
              <Label>Subscribed events</Label>
              <Controller
                control={form.control}
                name="subscribedEvents"
                render={({ field }) => (
                  <div className="grid grid-cols-2 gap-2 rounded-md border border-border p-3">
                    {EVENT_TYPES.map((type) => {
                      const checked = field.value.includes(type)
                      return (
                        <label key={type} className="flex items-center gap-2 text-sm">
                          <Checkbox
                            checked={checked}
                            onCheckedChange={(value) => {
                              if (value) field.onChange([...field.value, type])
                              else field.onChange(field.value.filter((t) => t !== type))
                            }}
                          />
                          <span className="font-mono text-xs">{type}</span>
                        </label>
                      )
                    })}
                  </div>
                )}
              />
              {form.formState.errors.subscribedEvents && (
                <p className="text-xs text-destructive">
                  {form.formState.errors.subscribedEvents.message}
                </p>
              )}
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="endpoint-behavior">Simulated behavior</Label>
              <Controller
                control={form.control}
                name="simulatedBehavior"
                render={({ field }) => (
                  <Select value={field.value} onValueChange={field.onChange}>
                    <SelectTrigger id="endpoint-behavior" className="w-full">
                      <SelectValue />
                    </SelectTrigger>
                    <SelectContent>
                      {Object.entries(BEHAVIOR_LABELS).map(([value, label]) => (
                        <SelectItem key={value} value={value}>
                          {label}
                        </SelectItem>
                      ))}
                    </SelectContent>
                  </Select>
                )}
              />
              <p className="text-xs text-muted-foreground">
                Stands in for how the real destination responds — HookRelay never makes a
                real request to it.
              </p>
            </div>
          </div>

          <SheetFooter>
            <Button type="submit" disabled={isPending}>
              {isPending ? 'Saving…' : isEditing ? 'Save changes' : 'Register endpoint'}
            </Button>
          </SheetFooter>
        </form>
      </SheetContent>
    </Sheet>
  )
}
