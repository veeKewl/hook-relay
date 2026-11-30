import { Outlet } from 'react-router'
import { Toaster } from '@/components/ui/sonner'
import { TooltipProvider } from '@/components/ui/tooltip'
import { Sidebar } from '@/components/app-shell/sidebar'
import { MobileNav } from '@/components/app-shell/mobile-nav'
import { LogoMark } from '@/components/app-shell/logo-mark'

export function RootLayout() {
  return (
    <TooltipProvider>
      <div className="flex h-svh bg-background text-foreground">
        <Sidebar />
        <div className="flex min-w-0 flex-1 flex-col">
          <div className="flex h-14 items-center gap-2 border-b border-border px-4 lg:hidden">
            <MobileNav />
            <LogoMark className="size-5 text-foreground" />
            <span className="text-sm font-semibold">HookRelay</span>
          </div>
          <main className="min-w-0 flex-1 overflow-y-auto">
            <Outlet />
          </main>
        </div>
      </div>
      <Toaster />
    </TooltipProvider>
  )
}
