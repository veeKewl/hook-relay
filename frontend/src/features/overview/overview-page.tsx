import { useState } from 'react'
import { Link } from 'react-router'
import { PageHeader } from '@/components/page-header'
import { Button } from '@/components/ui/button'
import { ErrorState } from '@/components/error-state'
import { DeliveryReportFilters } from '@/components/delivery-report-filters'
import { useApplicationsList } from '@/features/applications/queries'
import { PublishEventButton } from '@/features/events/publish-event-dialog'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { absoluteTime } from '@/lib/format'
import type { ReportFilters } from '@/lib/api/failed-deliveries'
import { StatRow } from './stat-row'
import { DeliveryVolumeChart } from './delivery-volume-chart'
import { EndpointHealthList } from './endpoint-health-list'
import { useDeliveryMetrics, useEndpointMetrics } from './queries'

export function OverviewPage() {
  const [filters, setFilters] = useState<ReportFilters>({})
  const applications = useApplicationsList()
  const metrics = useDeliveryMetrics(filters)
  const endpoints = useEndpointMetrics(filters)
  const summary = metrics.data?.data

  return (
    <div className="pb-12">
      <PageHeader
        title="Overview"
        description="Delivery health across your applications and endpoints."
        action={
          <PublishEventButton
            applications={applications.data?.pages.flatMap((page) => page.data) ?? []}
            defaultApplicationId={filters.application_id}
          />
        }
      />
      <DeliveryReportFilters filters={filters} onChange={setFilters} />
      {metrics.isError && (
        <div className="px-6">
          <ErrorState
            title="Could not load delivery metrics"
            description={metrics.error.message}
            onRetry={() => metrics.refetch()}
          />
        </div>
      )}
      {metrics.isPending && (
        <p className="px-6 text-sm text-muted-foreground" role="status">
          Loading delivery metrics…
        </p>
      )}
      {summary && (
        <>
          <StatRow stats={summary.totals} />
          <div className="grid gap-6 px-6 py-6 sm:px-8 lg:grid-cols-5">
            <section className="space-y-3 lg:col-span-3">
              <h2 className="text-sm font-medium">Delivery volume and failures</h2>
              <p className="text-xs text-muted-foreground">
                Current outcomes grouped by original delivery date (UTC). Success rate
                uses terminal outcomes.
              </p>
              <div className="rounded-lg border p-4">
                {summary.totals.total_deliveries ? (
                  <DeliveryVolumeChart data={summary.daily} />
                ) : (
                  <p className="text-sm text-muted-foreground">
                    No deliveries in this period.
                  </p>
                )}
              </div>
            </section>
            <section className="space-y-3 lg:col-span-2">
              <h2 className="text-sm font-medium">Endpoint health</h2>
              <div className="rounded-lg border">
                {endpoints.isError ? (
                  <ErrorState
                    title="Could not load endpoints"
                    description={endpoints.error.message}
                    onRetry={() => endpoints.refetch()}
                  />
                ) : endpoints.isPending ? (
                  <p className="px-4 py-3 text-sm" role="status">
                    Loading endpoint health…
                  </p>
                ) : (
                  <EndpointHealthList
                    items={endpoints.data?.pages.flatMap((page) => page.data) ?? []}
                  />
                )}
              </div>
              {endpoints.hasNextPage && (
                <Button
                  variant="outline"
                  onClick={() => void endpoints.fetchNextPage()}
                  disabled={endpoints.isFetchingNextPage}
                >
                  Load more endpoints
                </Button>
              )}
            </section>
          </div>
          <section className="space-y-3 px-6 sm:px-8">
            <h2 className="text-sm font-medium">Recent events</h2>
            {summary.recent_events.length ? (
              <ul className="divide-y rounded-lg border">
                {summary.recent_events.map((event) => (
                  <li key={event.id} className="px-4 py-3">
                    <Link
                      className="flex flex-wrap items-center justify-between gap-2 text-xs"
                      to={`/events?id=${event.id}`}
                    >
                      <EventTypeBadge type={event.event_type} />
                      <span className="break-all font-mono underline">{event.id}</span>
                      <span>{absoluteTime(event.created_at)}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            ) : (
              <p className="text-sm text-muted-foreground">No events in this period.</p>
            )}
          </section>
        </>
      )}
    </div>
  )
}
