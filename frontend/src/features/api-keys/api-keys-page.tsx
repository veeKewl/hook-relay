import { useState } from 'react'
import type { ColumnDef } from '@tanstack/react-table'
import { Eye, EyeOff, KeyRound } from 'lucide-react'
import { toast } from 'sonner'
import { PageHeader } from '@/components/page-header'
import { DataTable } from '@/components/data-table'
import { EmptyState } from '@/components/empty-state'
import { Button } from '@/components/ui/button'
import { CopyButton } from '@/components/copy-button'
import { CreateApiKeyDialog } from '@/features/api-keys/create-api-key-dialog'
import { useApiKeys, useRevokeApiKey } from '@/hooks/use-api-keys'
import type { ApiKey } from '@/lib/types'
import { relativeTime } from '@/lib/format'

function MaskedSecret({ apiKey }: { apiKey: ApiKey }) {
  const [revealed, setRevealed] = useState(false)
  return (
    <div className="flex items-center gap-1.5">
      <code className="font-mono text-xs text-muted-foreground">
        {revealed ? apiKey.secret : `${apiKey.prefix}${'•'.repeat(18)}`}
      </code>
      <Button
        type="button"
        variant="ghost"
        size="icon-sm"
        aria-label={revealed ? 'Hide secret' : 'Reveal secret'}
        onClick={() => setRevealed((v) => !v)}
      >
        {revealed ? <EyeOff className="size-3.5" /> : <Eye className="size-3.5" />}
      </Button>
      {revealed && <CopyButton value={apiKey.secret} />}
    </div>
  )
}

export function ApiKeysPage() {
  const { data: apiKeys, isLoading } = useApiKeys()
  const revoke = useRevokeApiKey()

  async function handleRevoke(key: ApiKey) {
    await revoke.mutateAsync(key.id)
    toast.success(`${key.label} revoked.`)
  }

  const columns: ColumnDef<ApiKey>[] = [
    {
      accessorKey: 'label',
      header: 'Label',
      cell: ({ row }) => (
        <span className="text-sm font-medium text-foreground">{row.original.label}</span>
      ),
    },
    {
      id: 'secret',
      header: 'Key',
      cell: ({ row }) => <MaskedSecret apiKey={row.original} />,
    },
    {
      accessorKey: 'createdAt',
      header: 'Created',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {relativeTime(row.original.createdAt)}
        </span>
      ),
    },
    {
      accessorKey: 'lastUsedAt',
      header: 'Last used',
      cell: ({ row }) => (
        <span className="text-sm text-muted-foreground">
          {row.original.lastUsedAt ? relativeTime(row.original.lastUsedAt) : 'Never'}
        </span>
      ),
    },
    {
      id: 'actions',
      header: '',
      cell: ({ row }) =>
        row.original.revoked ? (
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
        description="Mock credentials for authenticating API calls. No real access is granted."
        action={<CreateApiKeyDialog />}
      />
      <div className="px-6 py-6 sm:px-8">
        <div className="rounded-lg border border-border">
          <DataTable
            columns={columns}
            data={apiKeys ?? []}
            isLoading={isLoading}
            emptyState={
              <EmptyState
                icon={KeyRound}
                title="No API keys yet"
                description="Create a key to get started."
              />
            }
          />
        </div>
      </div>
    </div>
  )
}
