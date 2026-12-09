import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Plus } from 'lucide-react'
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
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { CopyButton } from '@/components/copy-button'
import { createApiKeySchema, type CreateApiKeyInput } from '@/features/api-keys/schemas'
import { useCreateApiKey } from '@/features/api-keys/queries'

export function CreateApiKeyDialog({ applicationId }: { applicationId: string }) {
  const [open, setOpen] = useState(false)
  const [createdToken, setCreatedToken] = useState<string | null>(null)
  const createApiKey = useCreateApiKey(applicationId)
  const form = useForm<CreateApiKeyInput>({
    resolver: zodResolver(createApiKeySchema),
    defaultValues: { label: '' },
  })

  async function onSubmit(values: CreateApiKeyInput) {
    const result = await createApiKey.mutateAsync(values.label)
    setCreatedToken(result.data.api_key)
    form.reset()
  }

  function handleOpenChange(next: boolean) {
    setOpen(next)
    if (!next) setCreatedToken(null)
  }

  return (
    <Dialog open={open} onOpenChange={handleOpenChange}>
      <DialogTrigger asChild>
        <Button>
          <Plus className="size-4" />
          New key
        </Button>
      </DialogTrigger>
      <DialogContent className="max-w-md">
        {createdToken ? (
          <div className="space-y-4">
            <DialogHeader>
              <DialogTitle>Key created</DialogTitle>
              <DialogDescription>
                Copy this key now — it won't be shown again.
              </DialogDescription>
            </DialogHeader>
            <div className="flex items-center justify-between gap-2 rounded-md border border-border bg-muted px-3 py-2">
              <code className="truncate font-mono text-xs">{createdToken}</code>
              <CopyButton value={createdToken} label="Copy key" />
            </div>
            <DialogFooter>
              <Button
                onClick={function closeWithSuccess() {
                  toast.success('API key ready to use.')
                  handleOpenChange(false)
                }}
              >
                Done
              </Button>
            </DialogFooter>
          </div>
        ) : (
          <form onSubmit={form.handleSubmit(onSubmit)} className="space-y-4">
            <DialogHeader>
              <DialogTitle>Create API key</DialogTitle>
              <DialogDescription>
                Authenticates event-publishing requests on this application's behalf.
              </DialogDescription>
            </DialogHeader>
            <div className="space-y-1.5">
              <Label htmlFor="key-label">Label</Label>
              <Input
                id="key-label"
                placeholder="Production server"
                {...form.register('label')}
              />
              {form.formState.errors.label && (
                <p className="text-xs text-destructive">
                  {form.formState.errors.label.message}
                </p>
              )}
            </div>
            <DialogFooter>
              <Button type="submit" disabled={createApiKey.isPending}>
                {createApiKey.isPending ? 'Creating…' : 'Create key'}
              </Button>
            </DialogFooter>
          </form>
        )}
      </DialogContent>
    </Dialog>
  )
}
