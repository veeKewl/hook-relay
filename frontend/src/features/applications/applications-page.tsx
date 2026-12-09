import { useEffect, useRef, useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { Boxes, Loader2 } from 'lucide-react'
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
import { ApplicationStatusBadge } from '@/components/status-badge'
import { CreateApplicationDialog } from '@/features/applications/create-application-dialog'
import { ApplicationDetailSheet } from '@/features/applications/application-detail-sheet'
import { useApplicationsList } from '@/features/applications/queries'
import type { Application } from '@/lib/api/types'
import { relativeTime } from '@/lib/format'

const STATUS_OPTIONS = [
  { value: 'active', label: 'Active' },
  { value: 'archived', label: 'Archived' },
] as const

const ENVIRONMENT_OPTIONS = [
  { value: 'all', label: 'All environments' },
  { value: 'development', label: 'development' },
  { value: 'staging', label: 'staging' },
  { value: 'production', label: 'production' },
] as const

export function ApplicationsPage() {
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<'active' | 'archived'>('active')
  const [environment, setEnvironment] = useState<string>('all')
  const [openApplicationId, setOpenApplicationId] = useState<string | null>(null)
  const sentinelRef = useRef<HTMLDivElement | null>(null)

  const { data, isLoading, fetchNextPage, hasNextPage, isFetchingNextPage } =
    useApplicationsList({
      q: search || undefined,
      status,
      environment:
        environment === 'all' ? undefined : (environment as Application['environment']),
    })

  const applications = data?.pages.flatMap((page) => page.data) ?? []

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

  const columns: ColumnDef<Application>[] = [
    {
      accessorKey: 'name',
      header: 'Name',
      cell: ({ row }) => (
        <div>
          <p className="text-sm font-medium text-foreground">{row.original.name}</p>
          {row.original.description && (
            <p className="text-xs text-muted-foreground">{row.original.description}</p>
          )}
        </div>
      ),
    },
    {
      accessorKey: 'environment',
      header: 'Environment',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">{row.original.environment}</span>
      ),
    },
    {
      accessorKey: 'status',
      header: 'Status',
      cell: ({ row }) => <ApplicationStatusBadge status={row.original.status} />,
    },
    {
      accessorKey: 'created_at',
      header: 'Created',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {relativeTime(row.original.created_at)}
        </span>
      ),
    },
  ]

  return (
    <div className="pb-12">
      <PageHeader
        title="Applications"
        description="Systems that publish events through HookRelay."
        action={<CreateApplicationDialog />}
      />
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <Input
          placeholder="Search by name"
          className="w-full max-w-xs sm:w-56"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />
        <Select
          value={status}
          onValueChange={(v) => setStatus(v as 'active' | 'archived')}
        >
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
        <Select value={environment} onValueChange={setEnvironment}>
          <SelectTrigger className="w-44" aria-label="Filter by environment">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            {ENVIRONMENT_OPTIONS.map((opt) => (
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
            data={applications}
            isLoading={isLoading}
            onRowClick={(application) => setOpenApplicationId(application.id)}
            emptyState={
              <EmptyState
                icon={Boxes}
                title="No applications yet"
                description="Register an application to start publishing events."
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
      <ApplicationDetailSheet
        applicationId={openApplicationId}
        onOpenChange={(open) => !open && setOpenApplicationId(null)}
      />
    </div>
  )
}
