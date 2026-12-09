import { Link } from 'react-router'
import { EndpointStatusBadge } from '@/components/status-badge'
import type { EndpointMetrics } from './schemas'
import { formatResponseTime, formatSuccessRate } from './stats'

export function EndpointHealthList({ items }: { items: EndpointMetrics[] }) {
  if (items.length === 0) {
    return (
      <p className="px-6 py-6 text-sm text-muted-foreground">
        No endpoint activity in this period.
      </p>
    )
  }

  return (
    <ul className="divide-y divide-border">
      {items.map((endpoint) => (
        <li key={endpoint.webhook_endpoint_id} className="space-y-1 px-4 py-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Link
              to={`/endpoints?id=${endpoint.webhook_endpoint_id}`}
              className="text-sm font-medium underline"
            >
              {endpoint.endpoint_name}
            </Link>
            <EndpointStatusBadge active={endpoint.endpoint_status === 'active'} />
          </div>
          <p className="text-xs text-muted-foreground">
            {endpoint.total_deliveries} total · {endpoint.successful_deliveries} delivered
            · {endpoint.failed_deliveries} failed · {endpoint.pending_retries} scheduled
          </p>
          <p className="text-xs text-muted-foreground">
            {formatSuccessRate(endpoint.success_rate_percent)} success ·{' '}
            {formatResponseTime(endpoint.average_response_time_ms)} average (
            {endpoint.response_sample_count} attempts)
          </p>
        </li>
      ))}
    </ul>
  )
}
