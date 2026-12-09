import { RetryPolicyEditor } from '@/features/applications/retry-policy-editor'
import { useEffect, useState } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { z } from 'zod'
import { KeyRound, TriangleAlert } from 'lucide-react'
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
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Switch } from '@/components/ui/switch'
import { ConfirmDialog } from '@/components/confirm-dialog'
import { EndpointStatusBadge } from '@/components/status-badge'
import { SubscribedEventsList } from '@/features/endpoints/subscribed-events-list'
import { SecretRevealDialog } from '@/features/endpoints/secret-reveal-dialog'
import {
  useEndpoint,
  useEventTypes,
  useRotateEndpointSecret,
  useUpdateEndpoint,
} from '@/features/endpoints/queries'
import { useApplication } from '@/features/applications/queries'
import { ApiError } from '@/lib/api/http-client'
import { relativeTime } from '@/lib/format'

const editSchema = z.object({
  name: z.string().trim().min(1, 'Name is required').max(100),
  destination_url: z
    .string()
    .trim()
    .url('Enter a valid URL')
    .refine((v) => v.startsWith('https://'), 'Must use https://'),
  description: z.string().trim().max(1000).optional(),
})
type EditInput = z.infer<typeof editSchema>

export function EndpointDetailSheet({
  endpointId,
  onOpenChange,
}: {
  endpointId: string | null
  onOpenChange: (open: boolean) => void
}) {
  const { data } = useEndpoint(endpointId ?? undefined)
  const endpoint = data?.data
  const { data: applicationData } = useApplication(endpoint?.application_id)
  const application = applicationData?.data
  const { data: eventTypesData } = useEventTypes()
  const catalog = eventTypesData?.data ?? []

  const updateEndpoint = useUpdateEndpoint()
  const rotateSecret = useRotateEndpointSecret()
  const [archiveConfirmOpen, setArchiveConfirmOpen] = useState(false)
  const [rotateConfirmOpen, setRotateConfirmOpen] = useState(false)
  const [revealedSecret, setRevealedSecret] = useState<string | null>(null)

  const form = useForm<EditInput>({
    resolver: zodResolver(editSchema),
    values: endpoint
      ? {
          name: endpoint.name,
          destination_url: endpoint.destination_url,
          description: endpoint.description ?? '',
        }
      : undefined,
  })

  useEffect(() => {
    if (endpoint)
      form.reset({
        name: endpoint.name,
        destination_url: endpoint.destination_url,
        description: endpoint.description ?? '',
      })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [endpoint?.id, endpoint?.updated_at])

  if (!endpoint) {
    return (
      <Sheet open={endpointId !== null} onOpenChange={onOpenChange}>
        <SheetContent className="w-full overflow-y-auto sm:max-w-md" />
      </Sheet>
    )
  }

  const availableEventTypes =
    application?.supported_event_types === null ||
    application?.supported_event_types === undefined
      ? catalog
      : application.supported_event_types

  async function onSubmit(values: EditInput) {
    try {
      await updateEndpoint.mutateAsync({ id: endpoint!.id, payload: values })
      toast.success('Endpoint updated.')
    } catch (error) {
      if (error instanceof ApiError && error.details) {
        const [field, messages] = Object.entries(error.details)[0] ?? []
        if (field === 'name' || field === 'destination_url') {
          form.setError(field, { message: messages?.[0] })
          return
        }
      }
      toast.error(error instanceof Error ? error.message : 'Failed to update endpoint.')
    }
  }

  async function handleToggleActive(checked: boolean) {
    await updateEndpoint.mutateAsync({
      id: endpoint!.id,
      payload: { status: checked ? 'active' : 'disabled' },
    })
    toast.success(checked ? 'Endpoint enabled.' : 'Endpoint disabled.')
  }

  async function handleArchive() {
    await updateEndpoint.mutateAsync({
      id: endpoint!.id,
      payload: { status: 'archived' },
    })
    toast.success('Endpoint archived.')
    setArchiveConfirmOpen(false)
  }

  async function handleRestore() {
    await updateEndpoint.mutateAsync({ id: endpoint!.id, payload: { status: 'active' } })
    toast.success('Endpoint restored.')
  }

  async function handleRotateSecret() {
    const result = await rotateSecret.mutateAsync(endpoint!.id)
    setRotateConfirmOpen(false)
    setRevealedSecret(result.data.signing_secret)
  }

  const isArchived = endpoint.status === 'archived'

  return (
    <>
      <Sheet open={endpointId !== null} onOpenChange={onOpenChange}>
        <SheetContent className="w-full overflow-y-auto sm:max-w-md">
          <SheetHeader>
            <SheetTitle className="flex items-center gap-2">
              {endpoint.name}
              <EndpointStatusBadge active={endpoint.status === 'active'} />
            </SheetTitle>
            <SheetDescription>
              Created {relativeTime(endpoint.created_at)} · Updated{' '}
              {relativeTime(endpoint.updated_at)}
            </SheetDescription>
          </SheetHeader>

          <form onSubmit={form.handleSubmit(onSubmit)} className="flex-1 space-y-4 px-4">
            {isArchived && (
              <p className="rounded-md border border-border bg-muted px-3 py-2 text-xs text-muted-foreground">
                This endpoint is archived and will not receive future deliveries. It can
                still be edited and restored at any time.
              </p>
            )}

            <div className="flex items-center justify-between rounded-md border border-border px-3 py-2">
              <Label htmlFor="endpoint-active">Active</Label>
              <Switch
                id="endpoint-active"
                checked={endpoint.status === 'active'}
                onCheckedChange={handleToggleActive}
              />
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="detail-name">Name</Label>
              <Input id="detail-name" {...form.register('name')} />
              {form.formState.errors.name && (
                <p className="text-xs text-destructive">
                  {form.formState.errors.name.message}
                </p>
              )}
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="detail-url">Destination URL</Label>
              <Input
                id="detail-url"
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
              <Label htmlFor="detail-description">Description</Label>
              <Input id="detail-description" {...form.register('description')} />
            </div>

            <div className="space-y-1.5">
              <Label>Subscribed events</Label>
              <SubscribedEventsList
                endpointId={endpoint.id}
                subscriptions={endpoint.subscribed_event_types}
                availableEventTypes={availableEventTypes}
              />
            </div>

            <div className="space-y-1.5 rounded-md border border-border px-3 py-2">
              <Label>Signing secret</Label>
              <p className="font-mono text-xs text-muted-foreground">
                {endpoint.signing_secret_prefix}… · rotated{' '}
                {relativeTime(endpoint.secret_rotated_at)}
              </p>
              {endpoint.needs_secret_rotation && (
                <p className="flex items-center gap-1.5 rounded-md bg-warning/15 px-2 py-1 text-xs font-medium text-warning">
                  <TriangleAlert className="size-3.5" aria-hidden="true" />
                  Secret needs rotation before this endpoint can receive deliveries
                </p>
              )}
              <Button
                type="button"
                variant="outline"
                size="sm"
                onClick={() => setRotateConfirmOpen(true)}
              >
                <KeyRound className="size-3.5" />
                Rotate secret
              </Button>
            </div>

            <Button type="submit" variant="outline" disabled={updateEndpoint.isPending}>
              {updateEndpoint.isPending ? 'Saving…' : 'Save changes'}
            </Button>
          </form>
          <RetryPolicyEditor application={false} id={endpoint.id} />

          <SheetFooter>
            {isArchived ? (
              <Button onClick={handleRestore} disabled={updateEndpoint.isPending}>
                Restore endpoint
              </Button>
            ) : (
              <Button
                variant="outline"
                onClick={() => setArchiveConfirmOpen(true)}
                disabled={updateEndpoint.isPending}
              >
                Archive endpoint
              </Button>
            )}
          </SheetFooter>
        </SheetContent>
      </Sheet>

      <ConfirmDialog
        open={archiveConfirmOpen}
        onOpenChange={setArchiveConfirmOpen}
        title="Archive this endpoint?"
        description="It will be excluded from active views and stop being eligible for future event delivery. You can restore it at any time."
        confirmLabel="Archive"
        onConfirm={handleArchive}
      />

      <ConfirmDialog
        open={rotateConfirmOpen}
        onOpenChange={setRotateConfirmOpen}
        title="Rotate signing secret?"
        description="The previous secret will stop working for verification immediately. Make sure you're ready to update the receiving system with the new one."
        confirmLabel="Rotate secret"
        onConfirm={handleRotateSecret}
      />

      <SecretRevealDialog
        secret={revealedSecret}
        onOpenChange={(o) => !o && setRevealedSecret(null)}
      />
    </>
  )
}
