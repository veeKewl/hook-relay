import { useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { Zap } from 'lucide-react'
import type { HookEvent } from '@/lib/types'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { EventTypeBadge } from '@/features/events/event-type-badge'
import { useApplicationsMap } from '@/hooks/use-applications-map'
import { relativeTime } from '@/lib/format'
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from '@/components/ui/dialog'
import { JsonViewer } from '@/components/json-viewer'

// Kept entirely on the mock engine (FR-042) — a self-contained fork of the
// now-real features/events/events-table.tsx, which this (still-simulated)
// Overview page must not share.
export function MockEventsTable({
  events,
  isLoading,
}: {
  events: HookEvent[]
  isLoading?: boolean
}) {
  const applicationsMap = useApplicationsMap()
  const [selected, setSelected] = useState<HookEvent | null>(null)

  const columns: ColumnDef<HookEvent>[] = [
    {
      accessorKey: 'type',
      header: 'Event',
      cell: ({ row }) => <EventTypeBadge type={row.original.type} />,
    },
    {
      accessorKey: 'applicationId',
      header: 'Application',
      cell: ({ row }) => (
        <span className="text-sm text-foreground">
          {applicationsMap.get(row.original.applicationId) ?? '—'}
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
      accessorKey: 'createdAt',
      header: 'Published',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {relativeTime(row.original.createdAt)}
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
        onRowClick={setSelected}
        emptyState={
          <EmptyState
            icon={Zap}
            title="No events yet"
            description="Publish a test event to see it appear here."
          />
        }
      />
      <Dialog
        open={selected !== null}
        onOpenChange={(open) => !open && setSelected(null)}
      >
        <DialogContent className="max-w-xl">
          {selected && (
            <>
              <DialogHeader>
                <DialogTitle className="flex items-center gap-2 font-mono text-sm font-normal">
                  <EventTypeBadge type={selected.type} />
                </DialogTitle>
                <DialogDescription>
                  {applicationsMap.get(selected.applicationId) ?? 'Unknown application'} ·{' '}
                  {selected.id}
                </DialogDescription>
              </DialogHeader>
              <JsonViewer value={selected.payload} className="max-h-96" />
            </>
          )}
        </DialogContent>
      </Dialog>
    </>
  )
}
