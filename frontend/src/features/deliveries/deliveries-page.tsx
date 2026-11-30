import { useState } from 'react'
import { PageHeader } from '@/components/page-header'
import { ApplicationSwitcher, ALL_APPLICATIONS } from '@/components/application-switcher'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { DeliveriesTable } from '@/features/deliveries/deliveries-table'
import { DeliveryDetailSheet } from '@/features/deliveries/delivery-detail-sheet'
import { useApplications } from '@/hooks/use-applications'
import { useDeliveries } from '@/hooks/use-deliveries'
import { useUiStore } from '@/stores/ui-store'
import type { DeliveryStatus } from '@/lib/types'

const STATUS_OPTIONS: { value: DeliveryStatus | 'all'; label: string }[] = [
  { value: 'all', label: 'All statuses' },
  { value: 'delivered', label: 'Delivered' },
  { value: 'retrying', label: 'Retrying' },
  { value: 'pending', label: 'Pending' },
  { value: 'failed', label: 'Failed' },
]

export function DeliveriesPage() {
  const { data: applications } = useApplications()
  const selectedApplicationId = useUiStore((s) => s.selectedApplicationId)
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)
  const [status, setStatus] = useState<DeliveryStatus | 'all'>('all')
  const [openDeliveryId, setOpenDeliveryId] = useState<string | null>(null)

  const applicationFilter = selectedApplicationId ?? ALL_APPLICATIONS
  const { data: deliveries, isLoading } = useDeliveries({
    applicationId: applicationFilter === ALL_APPLICATIONS ? undefined : applicationFilter,
    status: status === 'all' ? undefined : status,
  })

  return (
    <div className="pb-12">
      <PageHeader
        title="Deliveries"
        description="Every delivery attempt, across every endpoint."
      />
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <ApplicationSwitcher
          applications={applications ?? []}
          value={applicationFilter}
          onChange={setSelectedApplicationId}
          allowAll
        />
        <Select
          value={status}
          onValueChange={(v) => setStatus(v as DeliveryStatus | 'all')}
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
        <div className="rounded-lg border border-border">
          <DeliveriesTable
            deliveries={deliveries ?? []}
            isLoading={isLoading}
            onRowClick={(delivery) => setOpenDeliveryId(delivery.id)}
          />
        </div>
      </div>
      <DeliveryDetailSheet
        deliveryId={openDeliveryId}
        onOpenChange={(open) => !open && setOpenDeliveryId(null)}
      />
    </div>
  )
}
