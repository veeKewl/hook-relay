import { useEffect } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useTheme } from 'next-themes'
import { Monitor, Moon, Sun } from 'lucide-react'
import { toast } from 'sonner'
import { useQueryClient } from '@tanstack/react-query'
import { PageHeader } from '@/components/page-header'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Separator } from '@/components/ui/separator'
import { cn } from '@/lib/utils'
import { workspaceSettingsSchema, type WorkspaceSettingsInput } from '@/lib/schemas'
import { useUpdateWorkspaceSettings, useWorkspaceSettings } from '@/hooks/use-settings'
import { store } from '@/lib/mock-engine/db'

const THEME_OPTIONS = [
  { value: 'light', label: 'Light', icon: Sun },
  { value: 'dark', label: 'Dark', icon: Moon },
  { value: 'system', label: 'System', icon: Monitor },
] as const

export function SettingsPage() {
  const { data: settings } = useWorkspaceSettings()
  const updateSettings = useUpdateWorkspaceSettings()
  const { theme, setTheme } = useTheme()
  const queryClient = useQueryClient()

  const form = useForm<WorkspaceSettingsInput>({
    resolver: zodResolver(workspaceSettingsSchema),
    values: settings,
  })

  useEffect(() => {
    if (settings) form.reset(settings)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settings])

  async function onSubmit(values: WorkspaceSettingsInput) {
    await updateSettings.mutateAsync(values)
    toast.success('Workspace settings saved.')
  }

  function handleResetData() {
    store.reset()
    queryClient.invalidateQueries()
    toast.success('Demo data reset to the seeded defaults.')
  }

  return (
    <div className="mx-auto max-w-2xl pb-16">
      <PageHeader title="Settings" description="Workspace and appearance preferences." />

      <section className="space-y-4 px-6 py-6 sm:px-8">
        <h2 className="text-sm font-medium text-foreground">Workspace</h2>
        <form onSubmit={form.handleSubmit(onSubmit)} className="flex items-end gap-3">
          <div className="flex-1 space-y-1.5">
            <Label htmlFor="workspaceName">Workspace name</Label>
            <Input id="workspaceName" {...form.register('workspaceName')} />
            {form.formState.errors.workspaceName && (
              <p className="text-xs text-destructive">
                {form.formState.errors.workspaceName.message}
              </p>
            )}
          </div>
          <Button type="submit" disabled={updateSettings.isPending}>
            {updateSettings.isPending ? 'Saving…' : 'Save'}
          </Button>
        </form>
      </section>

      <Separator className="mx-6 sm:mx-8" />

      <section className="space-y-4 px-6 py-6 sm:px-8">
        <h2 className="text-sm font-medium text-foreground">Appearance</h2>
        <div className="flex gap-2">
          {THEME_OPTIONS.map((opt) => (
            <button
              key={opt.value}
              type="button"
              onClick={() => setTheme(opt.value)}
              className={cn(
                'flex flex-1 flex-col items-center gap-2 rounded-md border px-4 py-3 text-sm transition-colors',
                theme === opt.value
                  ? 'border-primary bg-primary/10 text-primary'
                  : 'border-border text-muted-foreground hover:bg-accent',
              )}
            >
              <opt.icon className="size-4" />
              {opt.label}
            </button>
          ))}
        </div>
      </section>

      <Separator className="mx-6 sm:mx-8" />

      <section className="space-y-3 px-6 py-6 sm:px-8">
        <h2 className="text-sm font-medium text-foreground">Demo data</h2>
        <p className="text-sm text-muted-foreground">
          This preview runs entirely on seeded, local data. Reset it to restore the
          original applications, endpoints, and delivery history.
        </p>
        <Button variant="outline" onClick={handleResetData}>
          Reset demo data
        </Button>
      </section>
    </div>
  )
}
