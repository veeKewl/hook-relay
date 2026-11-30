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
import { ApplicationStatusBadge } from '@/components/status-badge'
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
