import { useMemo, useState } from 'react'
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
import { endpointFormSchema, type EndpointFormInput } from '@/features/endpoints/schemas'
import { useCreateEndpoint, useEventTypes } from '@/features/endpoints/queries'
import { useApplicationsList } from '@/features/applications/queries'
import { SecretRevealDialog } from '@/features/endpoints/secret-reveal-dialog'
import { ApiError } from '@/lib/api/http-client'
import type { Application } from '@/lib/api/types'

function supportedEventTypes(
  application: Application | undefined,
  catalog: string[],
): string[] {
  if (!application || application.supported_event_types === null) return catalog
  return application.supported_event_types
}

export function EndpointFormSheet({
  defaultApplicationId,
}: {
  defaultApplicationId?: string
}) {
  const [open, setOpen] = useState(false)
  const [revealedSecret, setRevealedSecret] = useState<string | null>(null)
  const createEndpoint = useCreateEndpoint()
  const { data: applicationsPages } = useApplicationsList()
  const { data: eventTypesData } = useEventTypes()
  const applications = useMemo(
    () => applicationsPages?.pages.flatMap((page) => page.data) ?? [],
    [applicationsPages],
  )
  const catalog = eventTypesData?.data ?? []

  const form = useForm<EndpointFormInput>({
    resolver: zodResolver(endpointFormSchema),
    defaultValues: {
      application_id: defaultApplicationId ?? '',
      name: '',
      destination_url: '',
      description: '',
      status: 'active',
      event_types: [],
    },
  })

  const selectedApplication = applications.find(
    (a) => a.id === form.watch('application_id'),
  )
  const availableEventTypes = supportedEventTypes(selectedApplication, catalog)

  async function onSubmit(values: EndpointFormInput) {
    try {
      const result = await createEndpoint.mutateAsync(values)
      toast.success(`${values.name} registered.`)
      form.reset()
      setOpen(false)
      setRevealedSecret(result.data.signing_secret)
    } catch (error) {
      if (error instanceof ApiError && error.details) {
        const [field, messages] = Object.entries(error.details)[0] ?? []
        if (field === 'name' || field === 'destination_url') {
          form.setError(field, { message: messages?.[0] })
          return
        }
      }
      toast.error(error instanceof Error ? error.message : 'Failed to register endpoint.')
    }
  }

  return (
    <>
      <Sheet open={open} onOpenChange={setOpen}>
        <SheetTrigger asChild>
          <Button disabled={applications.length === 0}>
            <Plus className="size-4" />
            New endpoint
          </Button>
        </SheetTrigger>
        <SheetContent className="w-full overflow-y-auto sm:max-w-md">
          <form onSubmit={form.handleSubmit(onSubmit)} className="flex h-full flex-col">
            <SheetHeader>
              <SheetTitle>Register endpoint</SheetTitle>
              <SheetDescription>
                Configure a destination URL and which events it should receive.
              </SheetDescription>
            </SheetHeader>

            <div className="flex-1 space-y-5 px-4">
              <div className="space-y-1.5">
                <Label htmlFor="endpoint-application">Application</Label>
                <Controller
                  control={form.control}
                  name="application_id"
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
                {form.formState.errors.application_id && (
                  <p className="text-xs text-destructive">
                    {form.formState.errors.application_id.message}
                  </p>
                )}
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="endpoint-url">Destination URL</Label>
                <Input
                  id="endpoint-url"
                  placeholder="https://example.com/webhooks/hookrelay"
                  className="font-mono text-sm"
                  {...form.register('destination_url')}
                />
                {form.formState.errors.destination_url && (
                  <p className="text-xs text-destructive">
                    {form.formState.errors.destination_url.message}
                  </p>
                )}
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="endpoint-name">Name</Label>
                <Input
                  id="endpoint-name"
                  placeholder="Primary webhook"
                  {...form.register('name')}
                />
                {form.formState.errors.name && (
                  <p className="text-xs text-destructive">
                    {form.formState.errors.name.message}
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
                  name="event_types"
                  render={({ field }) => (
                    <div className="grid grid-cols-2 gap-2 rounded-md border border-border p-3">
                      {availableEventTypes.map(function renderEventType(type) {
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
              </div>
            </div>

            <SheetFooter>
              <Button type="submit" disabled={createEndpoint.isPending}>
                {createEndpoint.isPending ? 'Registering…' : 'Register endpoint'}
              </Button>
            </SheetFooter>
          </form>
        </SheetContent>
      </Sheet>
      <SecretRevealDialog
        secret={revealedSecret}
        onOpenChange={(o) => !o && setRevealedSecret(null)}
      />
    </>
  )
}
