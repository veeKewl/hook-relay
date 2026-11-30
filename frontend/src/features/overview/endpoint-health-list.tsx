import { Link } from 'react-router'
import type { EndpointHealth } from '@/features/overview/stats'
import { EndpointStatusBadge } from '@/components/status-badge'
import { truncateMiddle } from '@/lib/format'

export function EndpointHealthList({ items }: { items: EndpointHealth[] }) {
  if (items.length === 0) {
    return (
      <p className="px-6 py-6 text-sm text-muted-foreground sm:px-8">
        No endpoints registered yet.
      </p>
    )
  }

  return (
    <ul className="divide-y divide-border">
      {items.map(({ endpoint, successRate, total }) => (
        <li key={endpoint.id}>
          <Link
            to={`/endpoints?id=${endpoint.id}`}
            className="flex items-center justify-between gap-4 px-6 py-3 hover:bg-accent sm:px-8"
          >
            <div className="min-w-0">
              <p className="truncate text-sm font-medium text-foreground">
                {endpoint.description}
              </p>
              <p className="truncate font-mono text-xs text-muted-foreground">
                {truncateMiddle(endpoint.url)}
              </p>
            </div>
            <div className="flex shrink-0 items-center gap-4">
              <span className="text-xs tabular-nums text-muted-foreground">
                {successRate === null
                  ? 'no deliveries'
                  : `${Math.round(successRate * 100)}% of ${total}`}
              </span>
              <EndpointStatusBadge active={endpoint.active} />
            </div>
          </Link>
        </li>
      ))}
    </ul>
  )
}
