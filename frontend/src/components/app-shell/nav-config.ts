import {
  AlertOctagon,
  BookOpen,
  Boxes,
  KeyRound,
  LayoutDashboard,
  Send,
  Settings,
  Webhook,
  Zap,
} from 'lucide-react'
import type { LucideIcon } from 'lucide-react'

export interface NavItem {
  label: string
  to: string
  icon: LucideIcon
}

export const primaryNav: NavItem[] = [
  { label: 'Overview', to: '/', icon: LayoutDashboard },
  { label: 'Applications', to: '/applications', icon: Boxes },
  { label: 'Endpoints', to: '/endpoints', icon: Webhook },
  { label: 'Events', to: '/events', icon: Zap },
  { label: 'Deliveries', to: '/deliveries', icon: Send },
  { label: 'Failed deliveries', to: '/failed-deliveries', icon: AlertOctagon },
  { label: 'API keys', to: '/api-keys', icon: KeyRound },
]

export const secondaryNav: NavItem[] = [
  { label: 'Documentation', to: '/docs', icon: BookOpen },
  { label: 'Settings', to: '/settings', icon: Settings },
]
