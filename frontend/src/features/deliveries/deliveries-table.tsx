import type { ColumnDef } from '@tanstack/react-table'
import { Send } from 'lucide-react'
import type { DeliverySummary } from './schemas'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { DeliveryStatusBadge } from '@/features/deliveries/status-badges'
import { useApplicationsMap } from '@/features/applications/queries'
import { relativeTime, truncateMiddle } from '@/lib/format'

export function DeliveriesTable({
  deliveries,
  isLoading,
  onRowClick,
  emptyTitle = 'No deliveries yet',
  emptyDescription = 'Publish a test event to generate delivery attempts.',
}: {
  deliveries: DeliverySummary[]
  isLoading?: boolean
  onRowClick: (delivery: DeliverySummary) => void
  emptyTitle?: string
  emptyDescription?: string
}) {
  const applicationsMap = useApplicationsMap()

  const columns: ColumnDef<DeliverySummary>[] = [
    {
      id: 'application',
      header: 'Application',
      cell: ({ row }) => (
        <span className="text-sm text-foreground">
          {applicationsMap.get(row.original.application_id) ?? '—'}
        </span>
      ),
    },
    {
      id: 'destination',
      header: 'Destination',
      cell: ({ row }) => (
        <span className="font-mono text-xs text-muted-foreground">
          {truncateMiddle(row.original.destination_origin ?? 'Unavailable', 32)}
        </span>
      ),
    },
    {
      id: 'attempts',
      header: 'Attempts',
      cell: ({ row }) => (
        <span className="text-sm tabular-nums text-muted-foreground">
          {row.original.attempts_count}
        </span>
      ),
    },
    {
      accessorKey: 'status',
      header: 'Status',
      cell: ({ row }) => <DeliveryStatusBadge status={row.original.status} />,
    },
    {
      accessorKey: 'updated_at',
      header: 'Last activity',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {relativeTime(row.original.updated_at)}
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
