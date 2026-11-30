import { NavLink } from 'react-router'
import { cn } from '@/lib/utils'
import { primaryNav, secondaryNav, type NavItem } from '@/components/app-shell/nav-config'

function NavSection({
  items,
  onNavigate,
}: {
  items: NavItem[]
  onNavigate?: () => void
}) {
  return (
    <ul className="space-y-0.5">
      {items.map((item) => (
        <li key={item.to}>
          <NavLink
            to={item.to}
            end={item.to === '/'}
            onClick={onNavigate}
            className={({ isActive }) =>
              cn(
                'flex items-center gap-2.5 rounded-md px-2.5 py-1.5 text-sm font-medium transition-colors',
                isActive
                  ? 'bg-primary/10 text-primary'
                  : 'text-muted-foreground hover:bg-accent hover:text-foreground',
              )
            }
          >
            <item.icon className="size-4 shrink-0" aria-hidden="true" />
            <span className="truncate">{item.label}</span>
          </NavLink>
        </li>
      ))}
    </ul>
  )
}

export function NavList({ onNavigate }: { onNavigate?: () => void }) {
  return (
    <nav className="flex h-full flex-col justify-between" aria-label="Primary">
      <NavSection items={primaryNav} onNavigate={onNavigate} />
      <div className="mt-6 border-t border-border pt-3">
        <NavSection items={secondaryNav} onNavigate={onNavigate} />
      </div>
    </nav>
  )
}
