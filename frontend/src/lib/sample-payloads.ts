import type { EventType } from '@/lib/types'

export function samplePayload(type: EventType): Record<string, unknown> {
  const id = Math.floor(Math.random() * 9000 + 1000)
  const now = new Date().toISOString()

  switch (type) {
    case 'order.created':
    case 'order.updated':
    case 'order.cancelled':
      return {
        id: `evt_${id}`,
        type,
        created: now,
        data: {
          order_id: `ord_${id}`,
          amount: 4999,
          currency: 'usd',
          status: type.split('.')[1],
        },
      }
    case 'payment.succeeded':
    case 'payment.failed':
      return {
        id: `evt_${id}`,
        type,
        created: now,
        data: { payment_id: `pay_${id}`, amount: 4999, currency: 'usd' },
      }
    case 'invoice.paid':
      return {
        id: `evt_${id}`,
        type,
        created: now,
        data: { invoice_id: `inv_${id}`, amount_paid: 4999, currency: 'usd' },
      }
    case 'customer.created':
      return {
        id: `evt_${id}`,
        type,
        created: now,
        data: { customer_id: `cus_${id}`, email: `customer${id}@example.com` },
      }
    case 'subscription.updated':
      return {
        id: `evt_${id}`,
        type,
        created: now,
        data: { subscription_id: `sub_${id}`, status: 'active', plan: 'pro' },
      }
    default:
      return { id: `evt_${id}`, type, created: now, data: {} }
  }
}
