import { CheckCircle2, AlertCircle, CircleDashed } from 'lucide-react'
import { describeErrorCategory } from '@/features/deliveries/status-badges'
import { absoluteTime, durationMs } from '@/lib/format'
import type { DeliveryAttempt } from '@/lib/api/types'

function AttemptOutcomeBadge({ outcome }: { outcome: DeliveryAttempt['outcome'] }) {
  if (outcome === 'delivered') {
    return (
      <span className="inline-flex items-center gap-1.5 rounded-md bg-success/10 px-2 py-0.5 text-xs font-medium text-success">
        <CheckCircle2 className="size-3.5" aria-hidden="true" />
        Delivered
      </span>
    )
  }
  if (outcome === 'failed') {
    return (
      <span className="inline-flex items-center gap-1.5 rounded-md bg-destructive/10 px-2 py-0.5 text-xs font-medium text-destructive">
        <AlertCircle className="size-3.5" aria-hidden="true" />
        Failed
      </span>
    )
  }
  return (
    <span className="inline-flex items-center gap-1.5 rounded-md bg-muted px-2 py-0.5 text-xs font-medium text-muted-foreground">
      <CircleDashed className="size-3.5" aria-hidden="true" />
      In flight
    </span>
  )
}

export function AttemptTimeline({ attempts }: { attempts: DeliveryAttempt[] }) {
  if (attempts.length === 0) {
    return <p className="text-sm text-muted-foreground">No attempts yet.</p>
  }

  return (
    <ol className="space-y-4">
      {attempts.map((attempt) => (
        <li key={attempt.id} className="rounded-lg border border-border">
          <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-2.5">
            <div className="flex items-center gap-2.5">
              <span className="text-sm font-medium text-foreground">
                Attempt {attempt.attempt_number}
              </span>
              <AttemptOutcomeBadge outcome={attempt.outcome} />
            </div>
            <span className="text-xs text-muted-foreground">
              {absoluteTime(attempt.started_at)}
            </span>
          </div>
          <div className="grid grid-cols-1 gap-3 px-4 py-3 sm:grid-cols-3">
            <div>
              <p className="text-xs text-muted-foreground">HTTP status</p>
              <p className="font-mono text-sm text-foreground">{attempt.http_status ?? '—'}</p>
            </div>
            <div>
              <p className="text-xs text-muted-foreground">Latency</p>
              <p className="font-mono text-sm text-foreground">
                {durationMs(attempt.duration_ms)}
              </p>
            </div>
            <div>
              <p className="text-xs text-muted-foreground">Result</p>
              <p className="text-sm text-foreground">
                {describeErrorCategory(attempt.error_category) ?? 'Accepted'}
              </p>
            </div>
          </div>
          {attempt.response_excerpt && (
            <div className="space-y-1 border-t border-border px-4 py-3">
              <p className="text-xs text-muted-foreground">Response excerpt</p>
              <pre className="max-h-48 overflow-auto rounded-md bg-muted p-2 font-mono text-xs text-foreground">
                {attempt.response_excerpt}
              </pre>
            </div>
          )}
        </li>
      ))}
    </ol>
  )
}
