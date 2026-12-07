import { useMemo, useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { KeyRound } from 'lucide-react'
import { toast } from 'sonner'
import { PageHeader } from '@/components/page-header'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { Button } from '@/components/ui/button'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { CreateApiKeyDialog } from '@/features/api-keys/create-api-key-dialog'
import { useApiKeys, useRevokeApiKey } from '@/features/api-keys/queries'
import { useApplicationsList } from '@/features/applications/queries'
import type { ApplicationApiKey } from '@/lib/api/types'
import { relativeTime } from '@/lib/format'

export function ApiKeysPage() {
  const { data: applicationsPages } = useApplicationsList()
  const applications = useMemo(
    () => applicationsPages?.pages.flatMap((page) => page.data) ?? [],
    [applicationsPages],
  )
  const [applicationId, setApplicationId] = useState<string | undefined>(undefined)
  const selectedApplicationId = applicationId ?? applications[0]?.id

  const { data: apiKeys, isLoading } = useApiKeys(selectedApplicationId)
  const revoke = useRevokeApiKey(selectedApplicationId)

  async function handleRevoke(key: ApplicationApiKey) {
    await revoke.mutateAsync(key.id)
    toast.success(`${key.label} revoked.`)
  }

  const columns: ColumnDef<ApplicationApiKey>[] = [
    {
      accessorKey: 'label',
      header: 'Label',
      cell: ({ row }) => (
        <span className="text-sm font-medium text-foreground">{row.original.label}</span>
      ),
    },
    {
      id: 'prefix',
      header: 'Key',
      cell: ({ row }) => (
        <code className="font-mono text-xs text-muted-foreground">
          {row.original.display_prefix}…
        </code>
      ),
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
    {
      id: 'actions',
      header: '',
      cell: ({ row }) =>
        row.original.revoked_at ? (
          <span className="text-xs text-muted-foreground">Revoked</span>
        ) : (
          <div onClick={(e) => e.stopPropagation()}>
            <Button variant="ghost" size="sm" onClick={() => handleRevoke(row.original)}>
              Revoke
            </Button>
          </div>
        ),
    },
  ]

  return (
    <div className="pb-12">
      <PageHeader
        title="API keys"
        description="Application-scoped credentials that authenticate event-publishing requests."
        action={
          selectedApplicationId ? (
            <CreateApiKeyDialog applicationId={selectedApplicationId} />
          ) : undefined
        }
      />
      <div className="space-y-4 px-6 py-6 sm:px-8">
        <div className="max-w-xs space-y-1.5">
          <Select value={selectedApplicationId} onValueChange={setApplicationId}>
            <SelectTrigger className="w-full">
              <SelectValue placeholder="Select application" />
            </SelectTrigger>
            <SelectContent>
              {applications.map((app) => (
                <SelectItem key={app.id} value={app.id}>
                  {app.name}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
        {selectedApplicationId ? (
          <div className="rounded-lg border border-border">
            <DataTable
              columns={columns}
              data={apiKeys ?? []}
              isLoading={isLoading}
              emptyState={
                <EmptyState
                  icon={KeyRound}
                  title="No API keys yet"
                  description="Create a key to let this application publish events."
                />
              }
            />
          </div>
        ) : (
          <EmptyState
            icon={KeyRound}
            title="No applications yet"
            description="Register an application first, then create an API key for it."
          />
        )}
      </div>
    </div>
  )
}
