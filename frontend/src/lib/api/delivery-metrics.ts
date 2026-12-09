import { z } from 'zod'
import { paginatedSchema } from '@/features/deliveries/schemas'
import { endpointMetricsSchema, metricsSchema } from '@/features/overview/schemas'
import type { ReportFilters } from './failed-deliveries'
import { deliveryRead } from './deliveries'

export function getDeliveryMetrics(filters: ReportFilters) {
  return deliveryRead('/delivery_metrics', z.object({ data: metricsSchema }), {
    ...filters,
  })
}

export function listEndpointMetrics(filters: ReportFilters, cursor?: string) {
  return deliveryRead(
    '/delivery_metrics/endpoints',
    paginatedSchema(endpointMetricsSchema),
    { ...filters, cursor },
  )
}
