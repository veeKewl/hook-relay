import { subDays, format, isAfter } from 'date-fns'
import type { Delivery, Endpoint, HookEvent } from '@/lib/types'

export interface OverviewStats {
  eventsLast24h: number
  deliveriesLast24h: number
  successRate: number | null
  activeEndpoints: number
  endpointsTotal: number
  failedNeedingAttention: number
}

export function computeOverviewStats(
  events: HookEvent[],
  deliveries: Delivery[],
  endpoints: Endpoint[],
): OverviewStats {
  const since = subDays(new Date(), 1)
  const recentEvents = events.filter((e) => isAfter(new Date(e.createdAt), since))
  const recentDeliveries = deliveries.filter((d) => isAfter(new Date(d.createdAt), since))
  const resolved = recentDeliveries.filter(
    (d) => d.status === 'delivered' || d.status === 'failed',
  )
  const delivered = resolved.filter((d) => d.status === 'delivered')

  return {
    eventsLast24h: recentEvents.length,
    deliveriesLast24h: recentDeliveries.length,
    successRate: resolved.length > 0 ? delivered.length / resolved.length : null,
    activeEndpoints: endpoints.filter((e) => e.active).length,
    endpointsTotal: endpoints.length,
    failedNeedingAttention: deliveries.filter((d) => d.status === 'failed').length,
  }
}

export interface VolumePoint {
  date: string
  label: string
  delivered: number
  failed: number
}

export function computeDeliveryVolume(deliveries: Delivery[], days = 14): VolumePoint[] {
  const points: VolumePoint[] = []
  for (let i = days - 1; i >= 0; i--) {
    const day = subDays(new Date(), i)
    const key = format(day, 'yyyy-MM-dd')
    points.push({ date: key, label: format(day, 'MMM d'), delivered: 0, failed: 0 })
  }
  const byDate = new Map(points.map((p) => [p.date, p]))

  for (const delivery of deliveries) {
    const key = format(new Date(delivery.createdAt), 'yyyy-MM-dd')
    const point = byDate.get(key)
    if (!point) continue
    if (delivery.status === 'delivered') point.delivered += 1
    else if (delivery.status === 'failed') point.failed += 1
  }

  return points
}

export interface EndpointHealth {
  endpoint: Endpoint
  total: number
  delivered: number
  failed: number
  successRate: number | null
}

export function computeEndpointHealth(
  deliveries: Delivery[],
  endpoints: Endpoint[],
): EndpointHealth[] {
  return endpoints.map((endpoint) => {
    const endpointDeliveries = deliveries.filter((d) => d.endpointId === endpoint.id)
    const resolved = endpointDeliveries.filter(
      (d) => d.status === 'delivered' || d.status === 'failed',
    )
    const delivered = resolved.filter((d) => d.status === 'delivered')
    return {
      endpoint,
      total: endpointDeliveries.length,
      delivered: delivered.length,
      failed: resolved.length - delivered.length,
      successRate: resolved.length > 0 ? delivered.length / resolved.length : null,
    }
  })
}
