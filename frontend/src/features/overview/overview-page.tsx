import { useMemo } from 'react'
import { PageHeader } from '@/components/page-header'
import { useApplications } from '@/hooks/use-applications'
import { useEndpoints } from '@/hooks/use-endpoints'
import { useEvents } from '@/hooks/use-events'
import { useDeliveries } from '@/hooks/use-deliveries'
import {
  computeDeliveryVolume,
  computeEndpointHealth,
  computeOverviewStats,
} from '@/features/overview/stats'
import { StatRow } from '@/features/overview/stat-row'
import { DeliveryVolumeChart } from '@/features/overview/delivery-volume-chart'
import { EndpointHealthList } from '@/features/overview/endpoint-health-list'
import { MockEventsTable } from '@/features/overview/mock-events-table'
import { MockPublishEventButton } from '@/features/overview/mock-publish-event-dialog'

export function OverviewPage() {
  const { data: applications } = useApplications()
  const { data: endpoints, isLoading: endpointsLoading } = useEndpoints()
  const { data: events, isLoading: eventsLoading } = useEvents()
  const { data: deliveries, isLoading: deliveriesLoading } = useDeliveries()

  const isLoading = endpointsLoading || eventsLoading || deliveriesLoading

  const stats = useMemo(
    () => computeOverviewStats(events ?? [], deliveries ?? [], endpoints ?? []),
    [events, deliveries, endpoints],
  )
  const volume = useMemo(() => computeDeliveryVolume(deliveries ?? []), [deliveries])
  const endpointHealth = useMemo(
    () =>
      computeEndpointHealth(deliveries ?? [], endpoints ?? []).sort(
        (a, b) => b.total - a.total,
      ),
    [deliveries, endpoints],
  )

  return (
    <div className="pb-12">
      <PageHeader
        title="Overview"
        description="Delivery health across every application and endpoint."
        action={<MockPublishEventButton applications={applications ?? []} />}
      />
      <p className="px-6 pt-3 text-xs font-medium text-warning sm:px-8">
        Demo data — these figures are simulated, not your real Events and Deliveries. See
        Settings to reset it.
      </p>

      {!isLoading && <StatRow stats={stats} />}

      <div className="grid gap-6 px-6 py-6 sm:px-8 lg:grid-cols-5">
        <section className="space-y-3 lg:col-span-3">
          <h2 className="text-sm font-medium text-foreground">
            Delivery volume, last 14 days
          </h2>
          <div className="rounded-lg border border-border p-4">
            <DeliveryVolumeChart data={volume} />
          </div>
        </section>
        <section className="space-y-3 lg:col-span-2">
          <h2 className="text-sm font-medium text-foreground">Endpoint health</h2>
          <div className="rounded-lg border border-border">
            <EndpointHealthList items={endpointHealth.slice(0, 6)} />
          </div>
        </section>
      </div>

      <section className="space-y-3 px-6 sm:px-8">
        <h2 className="text-sm font-medium text-foreground">Recent events</h2>
        <div className="rounded-lg border border-border">
          <MockEventsTable events={(events ?? []).slice(0, 8)} isLoading={isLoading} />
        </div>
      </section>
    </div>
  )
}
