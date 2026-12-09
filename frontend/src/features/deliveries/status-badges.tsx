import {
  AlertCircle,
  CheckCircle2,
  CircleDashed,
  Loader2,
  type LucideIcon,
} from 'lucide-react'
import { cn } from '@/lib/utils'
import type { EffectiveStatus } from './schemas'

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

export function DeliveryStatusBadge({ status }: { status: EffectiveStatus }) {
  switch (status) {
    case 'delivered':
      return <Badge icon={CheckCircle2} label="Delivered" tone="success" />
    case 'failed':
      return <Badge icon={AlertCircle} label="Failed" tone="destructive" />
    case 'processing':
      return <Badge icon={Loader2} label="Processing" tone="warning" spin />
    case 'scheduled':
      return <Badge icon={CircleDashed} label="Scheduled" tone="warning" />
    case 'pending':
    default:
      return <Badge icon={CircleDashed} label="Pending" tone="muted" />
  }
}
