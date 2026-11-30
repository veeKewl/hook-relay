import { useState } from 'react'
import { useForm, Controller } from 'react-hook-form'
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
import { Textarea } from '@/components/ui/textarea'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import {
  applicationFormSchema,
  APPLICATION_ENVIRONMENTS,
  type ApplicationFormInput,
} from '@/features/applications/schemas'
import { useCreateApplication } from '@/features/applications/queries'
import { ApiError } from '@/lib/api/http-client'

export function CreateApplicationDialog() {
  const [open, setOpen] = useState(false)
  const createApplication = useCreateApplication()
  const form = useForm<ApplicationFormInput>({
    resolver: zodResolver(applicationFormSchema),
    defaultValues: { name: '', description: '', environment: 'development' },
  })

  async function onSubmit(values: ApplicationFormInput) {
    try {
      await createApplication.mutateAsync(values)
      toast.success(`${values.name} registered.`)
      form.reset()
      setOpen(false)
    } catch (error) {
      if (error instanceof ApiError && error.details?.name) {
        form.setError('name', { message: error.details.name[0] })
      } else {
        toast.error(
          error instanceof Error ? error.message : 'Failed to create application.',
        )
      }
    }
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
              Applications group the endpoints and events for one system you publish
              webhooks for.
            </DialogDescription>
          </DialogHeader>
          <div className="space-y-1.5">
            <Label htmlFor="name">Name</Label>
            <Input id="name" placeholder="Storefront" {...form.register('name')} />
            {form.formState.errors.name && (
              <p className="text-xs text-destructive">
                {form.formState.errors.name.message}
              </p>
            )}
          </div>
          <div className="space-y-1.5">
            <Label htmlFor="description">Description</Label>
            <Textarea
              id="description"
              placeholder="Primary e-commerce storefront"
              {...form.register('description')}
            />
          </div>
          <div className="space-y-1.5">
            <Label htmlFor="environment">Environment</Label>
            <Controller
              control={form.control}
              name="environment"
              render={({ field }) => (
                <Select value={field.value} onValueChange={field.onChange}>
                  <SelectTrigger id="environment" className="w-full">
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
