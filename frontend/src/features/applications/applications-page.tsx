import { useNavigate } from 'react-router'
import type { ColumnDef } from '@tanstack/react-table'
import { Boxes } from 'lucide-react'
import { PageHeader } from '@/components/page-header'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { CreateApplicationDialog } from '@/features/applications/create-application-dialog'
import { useApplications } from '@/hooks/use-applications'
import { useEndpoints } from '@/hooks/use-endpoints'
import { useEvents } from '@/hooks/use-events'
import type { Application } from '@/lib/types'
import { relativeTime } from '@/lib/format'
import { useUiStore } from '@/stores/ui-store'

export function ApplicationsPage() {
  const navigate = useNavigate()
  const { data: applications, isLoading } = useApplications()
  const { data: endpoints } = useEndpoints()
  const { data: events } = useEvents()
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)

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
      id: 'endpoints',
      header: 'Endpoints',
      cell: ({ row }) => (
        <span className="text-sm tabular-nums text-muted-foreground">
          {(endpoints ?? []).filter((e) => e.applicationId === row.original.id).length}
        </span>
      ),
    },
    {
      id: 'events',
      header: 'Events published',
      cell: ({ row }) => (
        <span className="text-sm tabular-nums text-muted-foreground">
          {(events ?? []).filter((e) => e.applicationId === row.original.id).length}
        </span>
      ),
    },
    {
      accessorKey: 'createdAt',
      header: 'Created',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">{relativeTime(row.original.createdAt)}</span>
      ),
    },
  ]

  function openApplication(application: Application) {
    setSelectedApplicationId(application.id)
    navigate('/endpoints')
  }

  return (
    <div className="pb-12">
      <PageHeader
        title="Applications"
        description="Systems that publish events through HookRelay."
        action={<CreateApplicationDialog />}
      />
      <div className="px-6 py-6 sm:px-8">
        <div className="rounded-lg border border-border">
          <DataTable
            columns={columns}
            data={applications ?? []}
            isLoading={isLoading}
            onRowClick={openApplication}
            emptyState={
              <EmptyState
                icon={Boxes}
                title="No applications yet"
                description="Register an application to start publishing events."
              />
            }
          />
        </div>
      </div>
    </div>
  )
}
