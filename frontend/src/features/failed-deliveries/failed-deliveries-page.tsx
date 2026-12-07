import { useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { AlertOctagon, RotateCw } from 'lucide-react'
import { toast } from 'sonner'
import { PageHeader } from '@/components/page-header'
import { ApplicationSwitcher, ALL_APPLICATIONS } from '@/components/application-switcher'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { Button } from '@/components/ui/button'
import { DeliveryStatusBadge } from '@/components/status-badge'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { MockDeliveryDetailSheet } from '@/features/failed-deliveries/mock-delivery-detail-sheet'
import { useApplications } from '@/hooks/use-applications'
import { useDeliveries, useReplayDelivery } from '@/hooks/use-deliveries'
import { useApplicationsMap } from '@/hooks/use-applications-map'
import { useEndpoints } from '@/hooks/use-endpoints'
import { useEvents } from '@/hooks/use-events'
import { useUiStore } from '@/stores/ui-store'
import type { Delivery } from '@/lib/types'
import { relativeTime, truncateMiddle } from '@/lib/format'

export function FailedDeliveriesPage() {
  const { data: applications } = useApplications()
  const selectedApplicationId = useUiStore((s) => s.selectedApplicationId)
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)
  const [openDeliveryId, setOpenDeliveryId] = useState<string | null>(null)
  const replay = useReplayDelivery()

  const applicationFilter = selectedApplicationId ?? ALL_APPLICATIONS
  const { data: allDeliveries, isLoading } = useDeliveries({
    applicationId: applicationFilter === ALL_APPLICATIONS ? undefined : applicationFilter,
  })
  // Keep a delivery visible through a replay in progress — it only drops off
  // this list once it resolves to delivered, not the instant retrying begins.
  const deliveries = (allDeliveries ?? []).filter((d) => d.status !== 'delivered')

  const applicationsMap = useApplicationsMap()
  const { data: endpoints } = useEndpoints()
  const { data: events } = useEvents()
  const endpointsMap = new Map((endpoints ?? []).map((e) => [e.id, e]))
  const eventsMap = new Map((events ?? []).map((e) => [e.id, e]))

  async function handleReplay(delivery: Delivery) {
    await replay.mutateAsync(delivery.id)
    toast.info('Replay dispatched — watch the new attempt in the delivery detail.')
  }

  const columns: ColumnDef<Delivery>[] = [
    {
      id: 'event',
      header: 'Event',
      cell: ({ row }) => {
        const event = eventsMap.get(row.original.eventId)
        return event ? (
          <EventTypeBadge type={event.type} />
        ) : (
          <span className="text-muted-foreground">—</span>
        )
      },
    },
    {
      id: 'application',
      header: 'Application',
      cell: ({ row }) => (
        <span className="text-sm text-foreground">
          {applicationsMap.get(row.original.applicationId) ?? '—'}
        </span>
      ),
    },
    {
      id: 'endpoint',
      header: 'Endpoint',
      cell: ({ row }) => {
        const endpoint = endpointsMap.get(row.original.endpointId)
        return (
          <span className="font-mono text-xs text-muted-foreground">
            {endpoint ? truncateMiddle(endpoint.url, 30) : '—'}
          </span>
        )
      },
    },
    {
      id: 'reason',
      header: 'Last error',
      cell: ({ row }) => {
        const lastAttempt = row.original.attempts[row.original.attempts.length - 1]
        return (
          <span className="text-sm text-muted-foreground">
            {lastAttempt?.errorReason ?? '—'}
          </span>
        )
      },
    },
    {
      accessorKey: 'status',
      header: 'Status',
      cell: ({ row }) => <DeliveryStatusBadge status={row.original.status} />,
    },
    {
      accessorKey: 'updatedAt',
      header: 'Last activity',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {relativeTime(row.original.updatedAt)}
        </span>
      ),
    },
    {
      id: 'actions',
      header: '',
      cell: ({ row }) => (
        <div onClick={(e) => e.stopPropagation()}>
          <Button
            variant="outline"
            size="sm"
            disabled={
              replay.isPending ||
              row.original.status === 'pending' ||
              row.original.status === 'retrying'
            }
            onClick={() => handleReplay(row.original)}
          >
            <RotateCw className="size-3.5" />
            Replay
          </Button>
        </div>
      ),
    },
  ]

  return (
    <div className="pb-12">
      <PageHeader
        title="Failed deliveries"
        description="Deliveries that exhausted their retries. Inspect and replay them here."
      />
      <p className="px-6 pt-3 text-xs font-medium text-warning sm:px-8">
        Demo data — this page is simulated, not your real Deliveries.
      </p>
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <ApplicationSwitcher
          applications={applications ?? []}
          value={applicationFilter}
          onChange={setSelectedApplicationId}
          allowAll
        />
      </div>
      <div className="px-6 pb-6 sm:px-8">
        <div className="rounded-lg border border-border">
          <DataTable
            columns={columns}
            data={deliveries ?? []}
            isLoading={isLoading}
            onRowClick={(d) => setOpenDeliveryId(d.id)}
            emptyState={
              <EmptyState
                icon={AlertOctagon}
                title="No failed deliveries"
                description="Everything is delivering successfully right now."
              />
            }
          />
        </div>
      </div>
      <MockDeliveryDetailSheet
        deliveryId={openDeliveryId}
        onOpenChange={(open) => !open && setOpenDeliveryId(null)}
      />
    </div>
  )
}
