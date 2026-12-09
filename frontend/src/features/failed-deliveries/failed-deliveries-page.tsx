import { z } from 'zod'
import { useState, type FormEvent } from 'react'
import { Link } from 'react-router'
import type { ColumnDef } from '@tanstack/react-table'
import { AlertOctagon } from 'lucide-react'
import { PageHeader } from '@/components/page-header'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { ErrorState } from '@/components/error-state'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { DeliveryReportFilters } from '@/components/delivery-report-filters'
import { DeliveryDetailSheet } from '@/features/deliveries/delivery-detail-sheet'
import { ReplayDialog } from '@/features/deliveries/replay-dialog'
import { DeliveryStatusBadge } from '@/features/deliveries/status-badges'
import type { DeliverySummary } from '@/features/deliveries/schemas'
import { useEventTypes } from '@/features/endpoints/queries'
import { absoluteTime } from '@/lib/format'
import type { FailureFilters } from '@/lib/api/failed-deliveries'
import { useFailedDeliveries } from './queries'

export function FailedDeliveriesPage() {
  const [filters, setFilters] = useState<FailureFilters>({})
  const [detail, setDetail] = useState<string | null>(null)
  const [selected, setSelected] = useState<string[]>([])
  const [searchError, setSearchError] = useState('')
  const [confirmation, setConfirmation] = useState<string[] | null>(null)
  const rows = useFailedDeliveries(filters)
  const eventTypes = useEventTypes()

  function applyFilters(next: FailureFilters) {
    setSelected([])
    setFilters(next)
  }

  function applySearch(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const value = new FormData(event.currentTarget).get('search')
    if (typeof value !== 'string') return
    const search = value.trim()
    if (search && !z.uuid().safeParse(search).success) {
      setSearchError('Enter the exact UUID of a delivery or event.')
      return
    }
    setSearchError('')
    applyFilters({ ...filters, search: search || undefined })
  }

  const columns: ColumnDef<DeliverySummary>[] = [
    {
      id: 'select',
      header: 'Select',
      cell: ({ row: { original: delivery } }) => (
        <input
          type="checkbox"
          aria-label={`Select delivery ${delivery.id}`}
          checked={selected.includes(delivery.id)}
          disabled={
            !selected.includes(delivery.id) &&
            (!delivery.replay_eligibility.eligible || selected.length === 50)
          }
          onChange={(e) =>
            setSelected((prior) =>
              e.target.checked
                ? [...prior, delivery.id]
                : prior.filter((id) => id !== delivery.id),
            )
          }
        />
      ),
    },
    {
      id: 'event',
      header: 'Event',
      cell: ({ row: { original: delivery } }) => (
        <Link className="underline" to={`/events?id=${delivery.event_id}`}>
          {delivery.event_type}
        </Link>
      ),
    },
    {
      id: 'endpoint',
      header: 'Endpoint',
      cell: ({ row: { original: delivery } }) => (
        <Link className="underline" to={`/endpoints?id=${delivery.webhook_endpoint_id}`}>
          {delivery.endpoint_name ?? 'Endpoint'}
        </Link>
      ),
    },
    {
      id: 'reason',
      header: 'Last failure',
      cell: ({ row: { original: delivery } }) => (
        <div className="max-w-sm text-sm">
          {delivery.last_failure_reason?.message ?? 'Unavailable'}
          {delivery.last_terminal_failed_at && (
            <div className="text-xs text-muted-foreground">
              {absoluteTime(delivery.last_terminal_failed_at)}
            </div>
          )}
        </div>
      ),
    },
    { accessorKey: 'attempts_count', header: 'Attempts' },
    {
      accessorKey: 'status',
      header: 'Status',
      cell: ({ row }) => <DeliveryStatusBadge status={row.original.status} />,
    },
    {
      id: 'inspect',
      header: 'Delivery',
      cell: ({ row }) => (
        <Button size="sm" variant="outline" onClick={() => setDetail(row.original.id)}>
          Inspect
        </Button>
      ),
    },
  ]

  return (
    <div className="pb-12">
      <PageHeader
        title="Failed deliveries"
        description="Inspect terminal failures and follow replay progress."
      />
      <DeliveryReportFilters
        filters={filters}
        onChange={(next) => applyFilters({ ...filters, ...next })}
      >
        <label className="grid gap-1 text-sm">
          Event type
          <select
            className="h-9 rounded-md border bg-background px-2"
            value={filters.event_type ?? ''}
            onChange={(e) =>
              applyFilters({ ...filters, event_type: e.target.value || undefined })
            }
          >
            <option value="">All event types</option>
            {eventTypes.data?.data.map((type) => (
              <option value={type} key={type}>
                {type}
              </option>
            ))}
          </select>
        </label>
        <label className="grid gap-1 text-sm">
          Status
          <select
            className="h-9 rounded-md border bg-background px-2"
            value={filters.status ?? ''}
            onChange={(e) =>
              applyFilters({
                ...filters,
                status:
                  e.target.value === 'failed' || e.target.value === 'replay_in_progress'
                    ? e.target.value
                    : undefined,
              })
            }
          >
            <option value="">All failure states</option>
            <option value="failed">Failed</option>
            <option value="replay_in_progress">Replay in progress</option>
          </select>
        </label>
      </DeliveryReportFilters>
      <div className="space-y-3 px-6 sm:px-8">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <form className="flex gap-2" onSubmit={applySearch}>
            <Input
              type="search"
              aria-label="Delivery or event ID"
              placeholder="Exact delivery or event ID"
              name="search"
            />
            <Button type="submit" variant="outline">
              Search
            </Button>
          </form>
          <Button
            onClick={() => setConfirmation([...selected])}
            disabled={!selected.length}
          >
            Replay selected{selected.length ? ` (${selected.length})` : ''}
          </Button>
        </div>
        {searchError && (
          <p className="text-sm text-destructive" role="alert">
            {searchError}
          </p>
        )}
        {rows.isError ? (
          <ErrorState
            title="Could not load failed deliveries"
            description={rows.error.message}
            onRetry={() => rows.refetch()}
          />
        ) : (
          <div className="rounded-lg border">
            <DataTable
              columns={columns}
              data={rows.data?.pages.flatMap((page) => page.data) ?? []}
              isLoading={rows.isLoading}
              emptyState={
                <EmptyState
                  icon={AlertOctagon}
                  title="No matching failed deliveries"
                  description="Change your filters or check back after new delivery activity."
                />
              }
            />
          </div>
        )}
        {rows.hasNextPage && (
          <Button
            variant="outline"
            onClick={() => void rows.fetchNextPage()}
            disabled={rows.isFetchingNextPage}
          >
            Load more
          </Button>
        )}
      </div>
      <DeliveryDetailSheet
        deliveryId={detail}
        onOpenChange={(open) => {
          if (!open) setDetail(null)
        }}
      />
      {confirmation && (
        <ReplayDialog
          ids={confirmation}
          onClose={function closeReplay() {
            setConfirmation(null)
            setSelected([])
          }}
        />
      )}
    </div>
  )
}
