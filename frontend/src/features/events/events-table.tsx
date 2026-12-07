import { useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { Zap } from 'lucide-react'
import type { Event } from '@/lib/api/types'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { EventDetailSheet } from '@/features/events/event-detail-sheet'
import { useApplicationsMap } from '@/features/applications/queries'
import { relativeTime } from '@/lib/format'

export function EventsTable({
  events,
  isLoading,
}: {
  events: Event[]
  isLoading?: boolean
}) {
  const applicationsMap = useApplicationsMap()
  const [selectedId, setSelectedId] = useState<string | null>(null)

  const columns: ColumnDef<Event>[] = [
    {
      accessorKey: 'event_type',
      header: 'Event',
      cell: ({ row }) => <EventTypeBadge type={row.original.event_type} />,
    },
    {
      accessorKey: 'application_id',
      header: 'Application',
      cell: ({ row }) => (
        <span className="text-sm text-foreground">
          {applicationsMap.get(row.original.application_id) ?? '—'}
        </span>
      ),
    },
    {
      accessorKey: 'id',
      header: 'Event ID',
      cell: ({ row }) => (
        <span className="font-mono text-xs text-muted-foreground">{row.original.id}</span>
      ),
    },
    {
      accessorKey: 'created_at',
      header: 'Published',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {relativeTime(row.original.created_at)}
        </span>
      ),
    },
  ]

  return (
    <>
      <DataTable
        columns={columns}
        data={events}
        isLoading={isLoading}
        onRowClick={(event) => setSelectedId(event.id)}
        emptyState={
          <EmptyState
            icon={Zap}
            title="No events yet"
            description="Publish a test event to see it appear here."
          />
        }
      />
      <EventDetailSheet
        eventId={selectedId}
        onOpenChange={(open) => !open && setSelectedId(null)}
      />
    </>
  )
}
