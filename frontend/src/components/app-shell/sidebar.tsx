import { useTheme } from 'next-themes'
import { Moon, Sun } from 'lucide-react'
import { LogoMark } from '@/components/app-shell/logo-mark'
import { NavList } from '@/components/app-shell/nav-list'
import { Button } from '@/components/ui/button'
import { useWorkspaceSettings } from '@/hooks/use-settings'

export function Sidebar() {
  const { data: settings } = useWorkspaceSettings()
  const { resolvedTheme, setTheme } = useTheme()

  return (
    <aside className="hidden h-full w-60 shrink-0 flex-col border-r border-border bg-card lg:flex">
      <div className="flex h-14 items-center gap-2 border-b border-border px-4">
        <LogoMark className="size-6 text-foreground" />
        <span className="truncate text-sm font-semibold">
          {settings?.workspaceName ?? 'HookRelay'}
        </span>
      </div>
      <div className="flex-1 overflow-y-auto px-3 py-4">
        <NavList />
      </div>
      <div className="flex items-center justify-between border-t border-border px-4 py-3">
        <span className="text-xs text-muted-foreground">Theme</span>
        <Button
          variant="ghost"
          size="icon-sm"
          aria-label={
            resolvedTheme === 'dark' ? 'Switch to light theme' : 'Switch to dark theme'
          }
          onClick={() => setTheme(resolvedTheme === 'dark' ? 'light' : 'dark')}
        >
          {resolvedTheme === 'dark' ? (
            <Sun className="size-4" />
          ) : (
            <Moon className="size-4" />
          )}
        </Button>
      </div>
    </aside>
  )
}
