import { useSearchParams } from 'react-router'
import { useEffect, useRef, useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { Loader2, Webhook } from 'lucide-react'
import { PageHeader } from '@/components/page-header'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { Input } from '@/components/ui/input'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { EndpointStatusBadge } from '@/components/status-badge'
import { EndpointFormSheet } from '@/features/endpoints/endpoint-form-sheet'
import { EndpointDetailSheet } from '@/features/endpoints/endpoint-detail-sheet'
import { SubscribedEventsList } from '@/features/endpoints/subscribed-events-list'
import { useEndpointsList, useEventTypes } from '@/features/endpoints/queries'
import { useApplicationsList } from '@/features/applications/queries'
import type { WebhookEndpoint } from '@/lib/api/types'
import { truncateMiddle } from '@/lib/format'

const STATUS_OPTIONS = [
  { value: 'active', label: 'Active' },
  { value: 'disabled', label: 'Disabled' },
  { value: 'archived', label: 'Archived' },
] as const

export function EndpointsPage() {
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<'active' | 'disabled' | 'archived'>('active')
  const [applicationId, setApplicationId] = useState<string>('all')
  const [params, setParams] = useSearchParams()
  const [selectedEndpointId, setOpenEndpointId] = useState<string | null>(null)
  const openEndpointId = selectedEndpointId ?? params.get('id')
  const sentinelRef = useRef<HTMLDivElement | null>(null)

  const { data: applicationsPages } = useApplicationsList()
  const applications = applicationsPages?.pages.flatMap((page) => page.data) ?? []
  const { data: eventTypesData } = useEventTypes()
  const catalog = eventTypesData?.data ?? []

  const { data, isLoading, fetchNextPage, hasNextPage, isFetchingNextPage } =
    useEndpointsList({
      q: search || undefined,
      status,
      application_id: applicationId === 'all' ? undefined : applicationId,
    })

  const endpoints = data?.pages.flatMap((page) => page.data) ?? []

  useEffect(
    function observeNextPage() {
      if (typeof IntersectionObserver === 'undefined') return
      const sentinel = sentinelRef.current
      if (!sentinel) return

      const observer = new IntersectionObserver((entries) => {
        if (entries[0]?.isIntersecting && hasNextPage && !isFetchingNextPage) {
          fetchNextPage()
        }
      })
      observer.observe(sentinel)
      return () => observer.disconnect()
    },
    [fetchNextPage, hasNextPage, isFetchingNextPage],
  )

  function applicationFor(endpoint: WebhookEndpoint) {
    return applications.find((a) => a.id === endpoint.application_id)
  }

  const columns: ColumnDef<WebhookEndpoint>[] = [
    {
      accessorKey: 'name',
      header: 'Endpoint',
      cell: ({ row }) => (
        <div>
          <p className="text-sm font-medium text-foreground">{row.original.name}</p>
          <p className="font-mono text-xs text-muted-foreground">
            {truncateMiddle(row.original.destination_url)}
          </p>
        </div>
      ),
    },
    {
      id: 'application',
      header: 'Application',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {applicationFor(row.original)?.name ?? '—'}
        </span>
      ),
    },
    {
      id: 'subscribed_event_types',
      header: 'Subscribed events',
      cell: ({ row }) => (
        <div onClick={(e) => e.stopPropagation()}>
          <SubscribedEventsList
            endpointId={row.original.id}
            subscriptions={row.original.subscribed_event_types}
            availableEventTypes={
              applicationFor(row.original)?.supported_event_types ?? catalog
            }
          />
        </div>
      ),
    },
    {
      accessorKey: 'status',
      header: 'Status',
      cell: ({ row }) => (
        <EndpointStatusBadge active={row.original.status === 'active'} />
      ),
    },
  ]

  return (
    <div className="pb-12">
      <PageHeader
        title="Endpoints"
        description="Where HookRelay will send each application's events."
        action={
          <EndpointFormSheet
            defaultApplicationId={applicationId === 'all' ? undefined : applicationId}
          />
        }
      />
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <Input
          placeholder="Search by name"
          className="w-full max-w-xs sm:w-56"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />
        <Select value={applicationId} onValueChange={setApplicationId}>
          <SelectTrigger className="w-48" aria-label="Filter by application">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="all">All applications</SelectItem>
            {applications.map((app) => (
              <SelectItem key={app.id} value={app.id}>
                {app.name}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
        <Select value={status} onValueChange={(v) => setStatus(v as typeof status)}>
          <SelectTrigger className="w-36" aria-label="Filter by status">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            {STATUS_OPTIONS.map((opt) => (
              <SelectItem key={opt.value} value={opt.value}>
                {opt.label}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
      </div>
      <div className="px-6 pb-6 sm:px-8">
        <div className="rounded-lg border border-border">
          <DataTable
            columns={columns}
            data={endpoints}
            isLoading={isLoading}
            onRowClick={(endpoint) => setOpenEndpointId(endpoint.id)}
            emptyState={
              <EmptyState
                icon={Webhook}
                title="No endpoints match"
                description="Register an endpoint to start receiving events, or adjust your search and filters."
              />
            }
          />
          {hasNextPage && (
            <div ref={sentinelRef} className="flex items-center justify-center py-4">
              {isFetchingNextPage && (
                <Loader2 className="size-4 animate-spin text-muted-foreground" />
              )}
            </div>
          )}
        </div>
      </div>
      <EndpointDetailSheet
        endpointId={openEndpointId}
        onOpenChange={(open) => {
          if (!open) {
            setOpenEndpointId(null)
            if (params.has('id')) setParams({})
          }
        }}
      />
    </div>
  )
}
