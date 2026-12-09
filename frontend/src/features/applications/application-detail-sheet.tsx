import { RetryPolicyEditor } from '@/features/applications/retry-policy-editor'
import { useEffect } from 'react'
import { useForm, Controller } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Archive, ArchiveRestore } from 'lucide-react'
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
import { Textarea } from '@/components/ui/textarea'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { Checkbox } from '@/components/ui/checkbox'
import { ApplicationStatusBadge, EndpointStatusBadge } from '@/components/status-badge'
import {
  applicationFormSchema,
  APPLICATION_ENVIRONMENTS,
  type ApplicationFormInput,
} from '@/features/applications/schemas'
import {
  useApplication,
  useArchiveApplication,
  useRestoreApplication,
  useUpdateApplication,
} from '@/features/applications/queries'
import { useEndpointsList, useEventTypes } from '@/features/endpoints/queries'
import { ApiError } from '@/lib/api/http-client'
import { relativeTime } from '@/lib/format'

export function ApplicationDetailSheet({
  applicationId,
  onOpenChange,
}: {
  applicationId: string | null
  onOpenChange: (open: boolean) => void
}) {
  const { data } = useApplication(applicationId ?? undefined)
  const application = data?.data
  const updateApplication = useUpdateApplication()
  const archiveApplication = useArchiveApplication()
  const restoreApplication = useRestoreApplication()
  const { data: eventTypesData } = useEventTypes()
  const catalog = eventTypesData?.data ?? []
  const { data: endpointsPages } = useEndpointsList({
    application_id: applicationId ?? undefined,
  })
  const endpoints = endpointsPages?.pages.flatMap((page) => page.data) ?? []

  const form = useForm<ApplicationFormInput>({
    resolver: zodResolver(applicationFormSchema),
    values: application
      ? {
          name: application.name,
          description: application.description ?? '',
          environment: application.environment,
        }
      : undefined,
  })

  useEffect(() => {
    if (application)
      form.reset({
        name: application.name,
        description: application.description ?? '',
        environment: application.environment,
      })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [application?.id, application?.updated_at])

  if (!application) {
    return (
      <Sheet open={applicationId !== null} onOpenChange={onOpenChange}>
        <SheetContent className="w-full overflow-y-auto sm:max-w-md" />
      </Sheet>
    )
  }

  const isArchived = application.status === 'archived'

  async function onSubmit(values: ApplicationFormInput) {
    try {
      await updateApplication.mutateAsync({ id: application!.id, payload: values })
      toast.success('Application updated.')
    } catch (error) {
      if (error instanceof ApiError && error.details?.name) {
        form.setError('name', { message: error.details.name[0] })
      } else {
        toast.error(
          error instanceof Error ? error.message : 'Failed to update application.',
        )
      }
    }
  }

  async function handleArchive() {
    const result = await archiveApplication.mutateAsync(application!.id)
    toast.success(
      result.error?.code === 'already_archived'
        ? 'Already archived.'
        : 'Application archived.',
    )
  }

  async function handleToggleEventType(type: string, enabled: boolean) {
    const current = application!.supported_event_types ?? catalog
    const next = enabled ? [...current, type] : current.filter((t) => t !== type)
    await updateApplication.mutateAsync({
      id: application!.id,
      payload: { supported_event_types: next },
    })
  }

  async function handleStartRestricting() {
    await updateApplication.mutateAsync({
      id: application!.id,
      payload: { supported_event_types: catalog },
    })
  }

  async function handleSupportAll() {
    await updateApplication.mutateAsync({
      id: application!.id,
      payload: { supported_event_types: null },
    })
  }

  async function handleRestore() {
    try {
      const result = await restoreApplication.mutateAsync(application!.id)
      toast.success(
        result.error?.code === 'already_active'
          ? 'Already active.'
          : 'Application restored.',
      )
    } catch (error) {
      toast.error(
        error instanceof ApiError ? error.message : 'Failed to restore application.',
      )
    }
  }

  return (
    <Sheet open={applicationId !== null} onOpenChange={onOpenChange}>
      <SheetContent className="w-full overflow-y-auto sm:max-w-md">
        <SheetHeader>
          <SheetTitle className="flex items-center gap-2">
            {application.name}
            <ApplicationStatusBadge status={application.status} />
          </SheetTitle>
          <SheetDescription>
            Created {relativeTime(application.created_at)} · Updated{' '}
            {relativeTime(application.updated_at)}
          </SheetDescription>
        </SheetHeader>

        <form onSubmit={form.handleSubmit(onSubmit)} className="flex-1 space-y-4 px-4">
          {isArchived && (
            <p className="rounded-md border border-border bg-muted px-3 py-2 text-xs text-muted-foreground">
              This application is archived. Restore it before editing.
            </p>
          )}

          <div className="space-y-1.5">
            <Label htmlFor="detail-name">Name</Label>
            <Input id="detail-name" disabled={isArchived} {...form.register('name')} />
            {form.formState.errors.name && (
              <p className="text-xs text-destructive">
                {form.formState.errors.name.message}
              </p>
            )}
          </div>

          <div className="space-y-1.5">
            <Label htmlFor="detail-description">Description</Label>
            <Textarea
              id="detail-description"
              disabled={isArchived}
              {...form.register('description')}
            />
          </div>

          <div className="space-y-1.5">
            <Label htmlFor="detail-environment">Environment</Label>
            <Controller
              control={form.control}
              name="environment"
              render={({ field }) => (
                <Select
                  value={field.value}
                  onValueChange={field.onChange}
                  disabled={isArchived}
                >
                  <SelectTrigger id="detail-environment" className="w-full">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    {APPLICATION_ENVIRONMENTS.map((env) => (
                      <SelectItem key={env} value={env}>
                        {env}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              )}
            />
          </div>

          {!isArchived && (
            <Button
              type="submit"
              variant="outline"
              disabled={updateApplication.isPending}
            >
              {updateApplication.isPending ? 'Saving…' : 'Save changes'}
            </Button>
          )}
        </form>
        <RetryPolicyEditor application={true} id={application.id} disabled={isArchived} />

        <div className="space-y-2 px-4 pt-4">
          <Label>Supported event types</Label>
          {application.supported_event_types === null ? (
            <p className="text-xs text-muted-foreground">
              All event types are supported.{' '}
              <button
                type="button"
                className="underline"
                onClick={handleStartRestricting}
              >
                Restrict…
              </button>
            </p>
          ) : (
            <>
              <div className="grid grid-cols-2 gap-2 rounded-md border border-border p-3">
                {catalog.map((type) => (
                  <label key={type} className="flex items-center gap-2 text-sm">
                    <Checkbox
                      checked={application.supported_event_types!.includes(type)}
                      onCheckedChange={(checked) =>
                        handleToggleEventType(type, Boolean(checked))
                      }
                    />
                    <span className="font-mono text-xs">{type}</span>
                  </label>
                ))}
              </div>
              <button
                type="button"
                className="text-xs text-muted-foreground underline"
                onClick={handleSupportAll}
              >
                Support all event types
              </button>
            </>
          )}
        </div>

        <div className="space-y-2 px-4 pt-4">
          <Label>Endpoints</Label>
          {endpoints.length === 0 ? (
            <p className="text-xs text-muted-foreground">No endpoints registered yet.</p>
          ) : (
            <ul className="space-y-2">
              {endpoints.map((endpoint) => (
                <li
                  key={endpoint.id}
                  className="flex items-center justify-between rounded-md border border-border px-3 py-2"
                >
                  <span className="text-sm text-foreground">{endpoint.name}</span>
                  <EndpointStatusBadge active={endpoint.status === 'active'} />
                </li>
              ))}
            </ul>
          )}
        </div>

        <SheetFooter>
          {isArchived ? (
            <Button onClick={handleRestore} disabled={restoreApplication.isPending}>
              <ArchiveRestore className="size-4" />
              {restoreApplication.isPending ? 'Restoring…' : 'Restore application'}
            </Button>
          ) : (
            <Button
              variant="outline"
              onClick={handleArchive}
              disabled={archiveApplication.isPending}
            >
              <Archive className="size-4" />
              {archiveApplication.isPending ? 'Archiving…' : 'Archive application'}
            </Button>
          )}
        </SheetFooter>
      </SheetContent>
    </Sheet>
  )
}
