import type { OverviewStats } from '@/features/overview/stats'

function formatPercent(value: number | null): string {
  if (value === null) return '—'
  return `${Math.round(value * 100)}%`
}

export function StatRow({ stats }: { stats: OverviewStats }) {
  const items: { label: string; value: string; tone?: 'destructive' }[] = [
    { label: 'Events, 24h', value: String(stats.eventsLast24h) },
    { label: 'Deliveries, 24h', value: String(stats.deliveriesLast24h) },
    { label: 'Delivery success rate', value: formatPercent(stats.successRate) },
    {
      label: 'Active endpoints',
      value: `${stats.activeEndpoints}/${stats.endpointsTotal}`,
    },
    {
      label: 'Needs attention',
      value: String(stats.failedNeedingAttention),
      tone: stats.failedNeedingAttention > 0 ? 'destructive' : undefined,
    },
  ]

  return (
    <dl className="grid grid-cols-2 divide-y divide-border border-y border-border sm:grid-cols-5 sm:divide-x sm:divide-y-0">
      {items.map((item) => (
        <div key={item.label} className="px-4 py-4 first:pl-0 sm:px-6">
          <dt className="text-xs text-muted-foreground">{item.label}</dt>
          <dd
            className={`mt-1 text-2xl font-semibold tabular-nums tracking-tight ${
              item.tone === 'destructive' && Number(item.value) > 0
                ? 'text-destructive'
                : 'text-foreground'
            }`}
          >
            {item.value}
          </dd>
        </div>
      ))}
    </dl>
  )
}
