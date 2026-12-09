import type { Counts } from './schemas'
import { formatResponseTime, formatSuccessRate } from './stats'

export function StatRow({ stats }: { stats: Counts }) {
  const items = [
    ['Total deliveries', stats.total_deliveries],
    ['Successful deliveries', stats.successful_deliveries],
    ['Failed deliveries', stats.failed_deliveries],
    ['Pending retries', stats.pending_retries],
    ['Delivery success rate', formatSuccessRate(stats.success_rate_percent)],
    ['Average response time', formatResponseTime(stats.average_response_time_ms)],
  ] as const

  return (
    <dl className="grid grid-cols-2 divide-y divide-border border-y sm:grid-cols-3 xl:grid-cols-6">
      {items.map(([label, value]) => (
        <div key={label} className="px-6 py-4">
          <dt className="text-xs text-muted-foreground">{label}</dt>
          <dd className="mt-1 text-xl font-semibold tabular-nums">{value}</dd>
          {label === 'Average response time' && (
            <dd className="text-xs text-muted-foreground">
              {stats.response_sample_count} measured attempts
            </dd>
          )}
        </div>
      ))}
    </dl>
  )
}
