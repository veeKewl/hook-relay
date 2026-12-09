import { useMemo, useState } from 'react'
import { Button } from '@/components/ui/button'
import { PageHeader } from '@/components/page-header'
import { ApplicationSwitcher, ALL_APPLICATIONS } from '@/components/application-switcher'
import { ErrorState } from '@/components/error-state'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { DeliveriesTable } from '@/features/deliveries/deliveries-table'
import { DeliveryDetailSheet } from '@/features/deliveries/delivery-detail-sheet'
import { useApplicationsList } from '@/features/applications/queries'
import { useDeliveriesList } from '@/features/deliveries/queries'
import { useUiStore } from '@/stores/ui-store'
import type { EffectiveStatus } from './schemas'
import { useSearchParams } from 'react-router'

const STATUS_OPTIONS: { value: EffectiveStatus | 'all'; label: string }[] = [
  { value: 'all', label: 'All statuses' },
  { value: 'delivered', label: 'Delivered' },
  { value: 'processing', label: 'Processing' },
  { value: 'pending', label: 'Pending' },
  { value: 'scheduled', label: 'Scheduled' },
  { value: 'failed', label: 'Failed' },
]

export function DeliveriesPage() {
  const { data: applicationsPages } = useApplicationsList()
  const applications = useMemo(
    () => applicationsPages?.pages.flatMap((page) => page.data) ?? [],
    [applicationsPages],
  )
  const selectedApplicationId = useUiStore((s) => s.selectedApplicationId)
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)
  const [status, setStatus] = useState<EffectiveStatus | 'all'>('all')
  const [searchParams, setSearchParams] = useSearchParams()
  const openDeliveryId = searchParams.get('id')
  function setOpenDeliveryId(id: string | null) {
    const next = new URLSearchParams(searchParams)
    if (id) next.set('id', id)
    else next.delete('id')
    setSearchParams(next)
  }

  const applicationFilter = selectedApplicationId ?? ALL_APPLICATIONS
  const {
    data: deliveriesPages,
    isLoading,
    isError,
    refetch,
    hasNextPage,
    isFetchingNextPage,
    fetchNextPage,
  } = useDeliveriesList({
    application_id:
      applicationFilter === ALL_APPLICATIONS ? undefined : applicationFilter,
    status: status === 'all' ? undefined : status,
  })
  const deliveries = useMemo(
    () => deliveriesPages?.pages.flatMap((page) => page.data) ?? [],
    [deliveriesPages],
  )

  return (
    <div className="pb-12">
      <PageHeader
        title="Deliveries"
        description="Every delivery attempt, across every endpoint. Delivery is at-least-once — see Documentation for how to deduplicate."
      />
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <ApplicationSwitcher
          applications={applications}
          value={applicationFilter}
          onChange={function changeApplication(id) {
            setOpenDeliveryId(null)
            setSelectedApplicationId(id)
          }}
          allowAll
        />
        <Select
          value={status}
          onValueChange={(v) => setStatus(v as EffectiveStatus | 'all')}
        >
          <SelectTrigger className="w-40" aria-label="Filter by status">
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
        {isError ? (
          <ErrorState
            title="Couldn't load deliveries"
            description="Something went wrong fetching deliveries from the server."
            onRetry={() => refetch()}
          />
        ) : (
          <div className="rounded-lg border border-border">
            <DeliveriesTable
              deliveries={deliveries}
              isLoading={isLoading}
              onRowClick={(delivery) => setOpenDeliveryId(delivery.id)}
            />
          </div>
        )}
        {hasNextPage && (
          <Button
            className="mt-3"
            variant="outline"
            onClick={() => void fetchNextPage()}
            disabled={isFetchingNextPage}
          >
            {isFetchingNextPage ? 'Loading…' : 'Load more'}
          </Button>
        )}
      </div>
      <DeliveryDetailSheet
        deliveryId={openDeliveryId}
        onOpenChange={(open) => !open && setOpenDeliveryId(null)}
      />
    </div>
  )
}
