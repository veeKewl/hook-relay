import { deliverySummarySchema, paginatedSchema } from '@/features/deliveries/schemas'
import { deliveryRead } from './deliveries'

export interface ReportFilters {
  application_id?: string
  webhook_endpoint_id?: string
  start_date?: string
  end_date?: string
}

export interface FailureFilters extends ReportFilters {
  search?: string
  event_type?: string
  status?: 'failed' | 'replay_in_progress'
  cursor?: string
}

export function listFailedDeliveries(filters: FailureFilters) {
  return deliveryRead('/failed_deliveries', paginatedSchema(deliverySummarySchema), {
    ...filters,
  })
}
