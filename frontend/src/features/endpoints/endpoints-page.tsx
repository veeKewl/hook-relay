import { useEffect } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { Pencil, Webhook } from 'lucide-react'
import { toast } from 'sonner'
import { PageHeader } from '@/components/page-header'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { ApplicationSwitcher } from '@/components/application-switcher'
import { Button } from '@/components/ui/button'
import { Switch } from '@/components/ui/switch'
import { EndpointStatusBadge } from '@/components/status-badge'
import { EndpointFormSheet } from '@/features/endpoints/endpoint-form-sheet'
import { SubscribedEventsList } from '@/features/endpoints/subscribed-events-list'
import { useApplications } from '@/hooks/use-applications'
import { useEndpoints, useSetEndpointActive } from '@/hooks/use-endpoints'
import { useUiStore } from '@/stores/ui-store'
import type { Endpoint } from '@/lib/types'
import { truncateMiddle } from '@/lib/format'

const BEHAVIOR_LABELS: Record<Endpoint['simulatedBehavior'], string> = {
  reliable: 'Reliable',
  flaky: 'Flaky',
  slow: 'Slow',
  down: 'Down',
}

export function EndpointsPage() {
  const { data: applications } = useApplications()
  const selectedApplicationId = useUiStore((s) => s.selectedApplicationId)
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)

  useEffect(() => {
    if (!selectedApplicationId && applications && applications.length > 0) {
      setSelectedApplicationId(applications[0].id)
    }
  }, [applications, selectedApplicationId, setSelectedApplicationId])

  const applicationId = selectedApplicationId ?? applications?.[0]?.id
  const { data: endpoints, isLoading } = useEndpoints(applicationId)
  const setActive = useSetEndpointActive()

  async function toggleActive(endpoint: Endpoint, active: boolean) {
    await setActive.mutateAsync({ id: endpoint.id, active })
    toast.success(active ? 'Endpoint enabled.' : 'Endpoint disabled.')
  }

  const columns: ColumnDef<Endpoint>[] = [
    {
      accessorKey: 'description',
      header: 'Endpoint',
      cell: ({ row }) => (
        <div>
          <p className="text-sm font-medium text-foreground">
            {row.original.description}
          </p>
          <p className="font-mono text-xs text-muted-foreground">
            {truncateMiddle(row.original.url)}
          </p>
        </div>
      ),
    },
    {
      accessorKey: 'subscribedEvents',
      header: 'Subscribed events',
      cell: ({ row }) => <SubscribedEventsList events={row.original.subscribedEvents} />,
    },
    {
      accessorKey: 'simulatedBehavior',
      header: 'Simulated behavior',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {BEHAVIOR_LABELS[row.original.simulatedBehavior]}
        </span>
      ),
    },
    {
      accessorKey: 'active',
      header: 'Status',
      cell: ({ row }) => <EndpointStatusBadge active={row.original.active} />,
    },
    {
      id: 'actions',
      header: '',
      cell: ({ row }) => (
        <div
          className="flex items-center justify-end gap-2"
          onClick={(e) => e.stopPropagation()}
        >
          <Switch
            checked={row.original.active}
            onCheckedChange={(checked) => toggleActive(row.original, checked)}
            aria-label={row.original.active ? 'Disable endpoint' : 'Enable endpoint'}
          />
          <EndpointFormSheet
            applications={applications ?? []}
            endpoint={row.original}
            trigger={
              <Button variant="ghost" size="icon-sm" aria-label="Edit endpoint">
                <Pencil className="size-3.5" />
              </Button>
            }
          />
        </div>
      ),
    },
  ]

  return (
    <div className="pb-12">
      <PageHeader
        title="Endpoints"
        description="Where events are delivered, and how each one behaves in the simulation."
        action={
          <EndpointFormSheet
            applications={applications ?? []}
            defaultApplicationId={applicationId}
          />
        }
      />
      <div className="flex items-center justify-between px-6 py-4 sm:px-8">
        <ApplicationSwitcher
          applications={applications ?? []}
          value={applicationId ?? null}
          onChange={setSelectedApplicationId}
        />
      </div>
      <div className="px-6 pb-6 sm:px-8">
        <div className="rounded-lg border border-border">
          <DataTable
            columns={columns}
            data={endpoints ?? []}
            isLoading={isLoading}
            emptyState={
              <EmptyState
                icon={Webhook}
                title="No endpoints for this application"
                description="Register an endpoint to start receiving events."
              />
            }
          />
        </div>
      </div>
    </div>
  )
}
