import type { ColumnDef } from '@tanstack/react-table'
import { Send } from 'lucide-react'
import type { Delivery } from '@/lib/types'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { DeliveryStatusBadge } from '@/components/status-badge'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { useApplicationsMap } from '@/hooks/use-applications-map'
import { useEndpoints } from '@/hooks/use-endpoints'
import { useEvents } from '@/hooks/use-events'
import { relativeTime, truncateMiddle } from '@/lib/format'

export function DeliveriesTable({
  deliveries,
  isLoading,
  onRowClick,
  emptyTitle = 'No deliveries yet',
  emptyDescription = 'Publish a test event to generate delivery attempts.',
}: {
  deliveries: Delivery[]
  isLoading?: boolean
  onRowClick: (delivery: Delivery) => void
  emptyTitle?: string
  emptyDescription?: string
}) {
  const applicationsMap = useApplicationsMap()
  const { data: endpoints } = useEndpoints()
  const { data: events } = useEvents()
  const endpointsMap = new Map((endpoints ?? []).map((e) => [e.id, e]))
  const eventsMap = new Map((events ?? []).map((e) => [e.id, e]))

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
            {endpoint ? truncateMiddle(endpoint.url, 32) : '—'}
          </span>
        )
      },
    },
    {
      id: 'attempts',
      header: 'Attempts',
      cell: ({ row }) => (
        <span className="text-sm tabular-nums text-muted-foreground">
          {row.original.attempts.length}
        </span>
      ),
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
  ]

  return (
    <DataTable
      columns={columns}
      data={deliveries}
      isLoading={isLoading}
      onRowClick={onRowClick}
      emptyState={
        <EmptyState icon={Send} title={emptyTitle} description={emptyDescription} />
      }
    />
  )
}
