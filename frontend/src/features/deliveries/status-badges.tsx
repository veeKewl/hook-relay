import {
  AlertCircle,
  CheckCircle2,
  CircleDashed,
  Loader2,
  type LucideIcon,
} from 'lucide-react'
import { cn } from '@/lib/utils'
import type { DeliveryStatus } from '@/lib/api/types'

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
    case 'processing':
      return <Badge icon={Loader2} label="Processing" tone="warning" spin />
    case 'pending':
    default:
      return <Badge icon={CircleDashed} label="Pending" tone="muted" />
  }
}

const ERROR_CATEGORY_LABELS: Record<string, string> = {
  invalid_response: 'Destination returned an invalid HTTP response',
  http_error: 'Destination returned an error response',
  redirect_not_followed: 'Destination returned a redirect (not followed)',
  timeout: 'Request timed out',
  connection_failed: 'Could not connect to the destination',
  dns_failure: "Couldn't resolve the destination's hostname",
  tls_error: 'TLS/SSL handshake failed',
  unsafe_destination: 'Destination failed safety checks at delivery time',
  secret_needs_rotation: 'Endpoint secret needs rotation',
  interrupted: 'Outcome unknown — interrupted before it could be recorded',
}

export function describeErrorCategory(category: string | null): string | null {
  if (!category) return null
  return ERROR_CATEGORY_LABELS[category] ?? 'Delivery failed'
}
