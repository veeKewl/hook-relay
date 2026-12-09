import { absoluteTime, durationMs } from '@/lib/format'
import type { HistoryAttempt } from './schemas'

const originLabels = {
  initial: 'Initial attempt',
  automatic_retry: 'Automatic retry',
  manual_replay: 'Manual replay',
}

export function AttemptTimeline({ attempts }: { attempts: HistoryAttempt[] }) {
  if (attempts.length === 0) {
    return <p className="text-sm text-muted-foreground">No attempts yet.</p>
  }

  return (
    <ol className="space-y-4">
      {attempts.map((attempt) => (
        <li key={attempt.id} className="rounded-lg border border-border">
          <header className="flex flex-wrap items-center gap-x-3 gap-y-1 border-b px-4 py-2.5 text-sm">
            <span className="font-medium">Attempt {attempt.attempt_number}</span>
            <span className="text-muted-foreground">
              {attempt.interruption_recovery
                ? 'Interruption recovery'
                : originLabels[attempt.origin]}
            </span>
            <span className="capitalize">{attempt.status}</span>
          </header>
          <dl className="grid grid-cols-1 gap-3 px-4 py-3 text-sm sm:grid-cols-3">
            <div>
              <dt className="text-xs text-muted-foreground">HTTP status</dt>
              <dd>{attempt.http_status ?? 'Unavailable'}</dd>
            </div>
            <div>
              <dt className="text-xs text-muted-foreground">Latency</dt>
              <dd>
                {attempt.duration_ms === null
                  ? 'Unavailable'
                  : durationMs(attempt.duration_ms)}
              </dd>
            </div>
            <div>
              <dt className="text-xs text-muted-foreground">Result</dt>
              <dd>
                {attempt.error_detail ??
                  (attempt.status === 'delivered' ? 'Accepted' : 'Awaiting outcome')}
              </dd>
            </div>
          </dl>
          <details className="border-t px-4 py-2 text-xs">
            <summary className="cursor-pointer">Attempt details</summary>
            <dl className="mt-2 space-y-1">
              <div>
                <dt className="inline text-muted-foreground">Destination </dt>
                <dd className="inline">{attempt.destination_origin ?? 'Unavailable'}</dd>
              </div>
              <div>
                <dt className="inline text-muted-foreground">Started </dt>
                <dd className="inline">{absoluteTime(attempt.started_at)}</dd>
              </div>
              <div>
                <dt className="inline text-muted-foreground">Request sent </dt>
                <dd className="inline">
                  {attempt.request_started_at
                    ? absoluteTime(attempt.request_started_at)
                    : 'Unavailable'}
                </dd>
              </div>
              <div>
                <dt className="inline text-muted-foreground">Completed </dt>
                <dd className="inline">
                  {attempt.completed_at
                    ? absoluteTime(attempt.completed_at)
                    : 'Unavailable'}
                </dd>
              </div>
              {attempt.scheduled_retry_at && (
                <div>
                  <dt className="inline text-muted-foreground">Retry booked for </dt>
                  <dd className="inline">{absoluteTime(attempt.scheduled_retry_at)}</dd>
                </div>
              )}
            </dl>
          </details>
        </li>
      ))}
    </ol>
  )
}
