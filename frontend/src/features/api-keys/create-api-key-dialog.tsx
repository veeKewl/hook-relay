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
import { createApiKeySchema, type CreateApiKeyInput } from '@/lib/schemas'
import { useCreateApiKey } from '@/hooks/use-api-keys'
import { CopyButton } from '@/components/copy-button'

export function CreateApiKeyDialog() {
  const [open, setOpen] = useState(false)
  const [createdSecret, setCreatedSecret] = useState<string | null>(null)
  const createApiKey = useCreateApiKey()
  const form = useForm<CreateApiKeyInput>({
    resolver: zodResolver(createApiKeySchema),
    defaultValues: { label: '' },
  })

  async function onSubmit(values: CreateApiKeyInput) {
    const key = await createApiKey.mutateAsync(values)
    setCreatedSecret(key.secret)
    form.reset()
  }

  function handleOpenChange(next: boolean) {
    setOpen(next)
    if (!next) setCreatedSecret(null)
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
        {createdSecret ? (
          <div className="space-y-4">
            <DialogHeader>
              <DialogTitle>Key created</DialogTitle>
              <DialogDescription>
                Copy this secret now — it won't be shown again.
              </DialogDescription>
            </DialogHeader>
            <div className="flex items-center justify-between gap-2 rounded-md border border-border bg-muted px-3 py-2">
              <code className="truncate font-mono text-xs">{createdSecret}</code>
              <CopyButton value={createdSecret} label="Copy secret" />
            </div>
            <DialogFooter>
              <Button
                onClick={() => {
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
                Mock credential for demoing authenticated API calls.
              </DialogDescription>
            </DialogHeader>
            <div className="space-y-1.5">
              <Label htmlFor="key-label">Label</Label>
              <Input
                id="key-label"
                placeholder="Production"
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
