import {
  AlertCircle,
  Archive,
  CheckCircle2,
  CircleDashed,
  CircleOff,
  Loader2,
  type LucideIcon,
} from 'lucide-react'
import { cn } from '@/lib/utils'
import type { AttemptStatus, DeliveryStatus } from '@/lib/types'

type Tone = 'success' | 'destructive' | 'warning' | 'muted'

const toneClasses: Record<Tone, string> = {
  success: 'text-success bg-success/10',
  destructive: 'text-destructive bg-destructive/10',
  warning: 'text-warning bg-warning/15',
  muted: 'text-muted-foreground bg-muted',
}

function Badge({
  icon: Icon,
  label,
  tone,
  spin,
}: {
  icon: LucideIcon
  label: string
  tone: Tone
  spin?: boolean
}) {
  return (
    <span
      className={cn(
        'inline-flex items-center gap-1.5 rounded-md px-2 py-0.5 text-xs font-medium',
        toneClasses[tone],
      )}
    >
      <Icon className={cn('size-3.5', spin && 'animate-spin')} aria-hidden="true" />
      {label}
    </span>
  )
}

export function DeliveryStatusBadge({ status }: { status: DeliveryStatus }) {
  switch (status) {
    case 'delivered':
      return <Badge icon={CheckCircle2} label="Delivered" tone="success" />
    case 'failed':
      return <Badge icon={AlertCircle} label="Failed" tone="destructive" />
    case 'retrying':
      return <Badge icon={Loader2} label="Retrying" tone="warning" spin />
    case 'pending':
    default:
      return <Badge icon={CircleDashed} label="Pending" tone="muted" />
  }
}

export function AttemptStatusBadge({ status }: { status: AttemptStatus }) {
  switch (status) {
    case 'succeeded':
      return <Badge icon={CheckCircle2} label="Succeeded" tone="success" />
    case 'failed':
      return <Badge icon={AlertCircle} label="Failed" tone="destructive" />
    case 'pending':
    default:
      return <Badge icon={CircleDashed} label="Pending" tone="muted" />
  }
}

export function EndpointStatusBadge({ active }: { active: boolean }) {
  return active ? (
    <Badge icon={CheckCircle2} label="Active" tone="success" />
  ) : (
    <Badge icon={CircleOff} label="Disabled" tone="muted" />
  )
}

export function ApplicationStatusBadge({ status }: { status: 'active' | 'archived' }) {
  return status === 'active' ? (
    <Badge icon={CheckCircle2} label="Active" tone="success" />
  ) : (
    <Badge icon={Archive} label="Archived" tone="muted" />
  )
}
