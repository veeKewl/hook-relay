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
import { createApplicationSchema, type CreateApplicationInput } from '@/lib/schemas'
import { useCreateApplication } from '@/hooks/use-applications'

export function CreateApplicationDialog() {
  const [open, setOpen] = useState(false)
  const createApplication = useCreateApplication()
  const form = useForm<CreateApplicationInput>({
    resolver: zodResolver(createApplicationSchema),
    defaultValues: { name: '', description: '' },
  })

  async function onSubmit(values: CreateApplicationInput) {
    await createApplication.mutateAsync(values)
    toast.success(`${values.name} registered.`)
    form.reset()
    setOpen(false)
  }

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button>
          <Plus className="size-4" />
          New application
        </Button>
      </DialogTrigger>
      <DialogContent className="max-w-md">
        <form onSubmit={form.handleSubmit(onSubmit)} className="space-y-4">
          <DialogHeader>
            <DialogTitle>Register application</DialogTitle>
            <DialogDescription>
              Applications group the endpoints and events for one system you publish webhooks for.
            </DialogDescription>
          </DialogHeader>
          <div className="space-y-1.5">
            <Label htmlFor="name">Name</Label>
            <Input id="name" placeholder="Storefront" {...form.register('name')} />
            {form.formState.errors.name && (
              <p className="text-xs text-destructive">{form.formState.errors.name.message}</p>
            )}
          </div>
          <div className="space-y-1.5">
            <Label htmlFor="description">Description</Label>
            <Input id="description" placeholder="Primary e-commerce storefront" {...form.register('description')} />
          </div>
          <DialogFooter>
            <Button type="submit" disabled={createApplication.isPending}>
              {createApplication.isPending ? 'Creating…' : 'Create application'}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  )
}
