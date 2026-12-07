import { AttemptStatusBadge } from '@/components/status-badge'
import { JsonViewer } from '@/components/json-viewer'
import { absoluteTime, durationMs } from '@/lib/format'
import type { DeliveryAttempt } from '@/lib/types'

// Kept on the mock engine, same as the rest of this page (FR-042) — a
// self-contained fork of the now-real features/deliveries/attempt-timeline.tsx.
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
                Attempt {attempt.attemptNumber}
              </span>
              <AttemptStatusBadge status={attempt.status} />
            </div>
            <span className="text-xs text-muted-foreground">
              {absoluteTime(attempt.attemptedAt)}
            </span>
          </div>
          <div className="grid grid-cols-1 gap-3 px-4 py-3 sm:grid-cols-3">
            <div>
              <p className="text-xs text-muted-foreground">HTTP status</p>
              <p className="font-mono text-sm text-foreground">
                {attempt.httpStatus ?? '—'}
              </p>
            </div>
            <div>
              <p className="text-xs text-muted-foreground">Latency</p>
              <p className="font-mono text-sm text-foreground">
                {durationMs(attempt.latencyMs)}
              </p>
            </div>
            <div>
              <p className="text-xs text-muted-foreground">Result</p>
              <p className="text-sm text-foreground">
                {attempt.errorReason ?? 'Accepted'}
              </p>
            </div>
          </div>
          <div className="space-y-3 border-t border-border px-4 py-3">
            <div>
              <p className="mb-1 text-xs text-muted-foreground">Request headers</p>
              <JsonViewer value={attempt.requestHeaders} />
            </div>
            <div>
              <p className="mb-1 text-xs text-muted-foreground">Request body</p>
              <JsonViewer value={attempt.requestBody} className="max-h-48" />
            </div>
            {attempt.responseBody && (
              <div>
                <p className="mb-1 text-xs text-muted-foreground">Response body</p>
                <JsonViewer value={attempt.responseBody} className="max-h-48" />
              </div>
            )}
          </div>
        </li>
      ))}
    </ol>
  )
}
