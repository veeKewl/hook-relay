import { PageHeader } from '@/components/page-header'
import { CodeBlock } from '@/components/code-block'
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs'
import { EVENT_TYPES, type EventType } from '@/lib/types'

const EVENT_DESCRIPTIONS: Record<EventType, string> = {
  'order.created': 'Fired when a new order is placed.',
  'order.updated': "Fired when an order's details change.",
  'order.cancelled': 'Fired when an order is cancelled.',
  'payment.succeeded': 'Fired when a payment is captured successfully.',
  'payment.failed': 'Fired when a payment attempt fails.',
  'invoice.paid': 'Fired when an invoice is paid in full.',
  'customer.created': 'Fired when a new customer record is created.',
  'subscription.updated': "Fired when a subscription's plan or status changes.",
}

const CURL = `curl -X POST https://api.hookrelay.dev/api/v1/events \\
  -H "Authorization: Bearer hr_live_8f2a..." \\
  -H "Content-Type: application/json" \\
  -d '{
    "type": "order.created",
    "data": { "order_id": "ord_1234", "amount": 4999, "currency": "usd" }
  }'`

const NODE = `import { HookRelay } from "@hookrelay/node"

const hookrelay = new HookRelay(process.env.HOOKRELAY_API_KEY)

await hookrelay.events.publish({
  type: "order.created",
  data: { orderId: "ord_1234", amount: 4999, currency: "usd" },
})`

const RUBY = `hookrelay = HookRelay::Client.new(api_key: ENV["HOOKRELAY_API_KEY"])

hookrelay.events.publish(
  type: "order.created",
  data: { order_id: "ord_1234", amount: 4999, currency: "usd" }
)`

const VERIFY = `require "openssl"

# Canonical signed string: "<timestamp>.<raw request body bytes>" — the
# same shape Stripe and GitHub use. Signature scheme version: v1.
def verify_hookrelay_signature(secret:, timestamp:, raw_body:, signature:, version:, tolerance_seconds: 300)
  return false unless version == "v1" && timestamp&.match?(/^[0-9]{1,20}$/)
  return false unless signature&.match?(/^[0-9a-f]{64}$/)
  return false if (Time.now.to_i - timestamp.to_i).abs > tolerance_seconds

  canonical = "#{timestamp}.#{raw_body}"
  expected = OpenSSL::HMAC.hexdigest("SHA256", secret, canonical)

  OpenSSL.secure_compare(expected, signature)
end

verify_hookrelay_signature(
  secret: endpoint_secret,
  timestamp: request.headers["X-HookRelay-Timestamp"],
  raw_body: request.raw_body,
  signature: request.headers["X-HookRelay-Signature"],
  version: request.headers["X-HookRelay-Signature-Version"],
)`

export function DocumentationPage() {
  return (
    <div className="mx-auto max-w-3xl space-y-10 pb-16">
      <PageHeader
        title="Documentation"
        description="Integration examples and reference for the HookRelay API."
      />

      <section className="space-y-3 px-6 sm:px-8">
        <h2 className="text-lg font-semibold text-foreground">Publish an event</h2>
        <p className="max-w-prose text-sm text-muted-foreground">
          Publishing an event durably persists it and queues a delivery attempt to every
          endpoint currently subscribed to that event type. Authenticate with an
          application-scoped API key — create one from the API Keys page — not your
          workspace token.
        </p>
        <Tabs defaultValue="curl">
          <TabsList>
            <TabsTrigger value="curl">curl</TabsTrigger>
            <TabsTrigger value="node">Node.js</TabsTrigger>
            <TabsTrigger value="ruby">Ruby</TabsTrigger>
          </TabsList>
          <TabsContent value="curl">
            <CodeBlock code={CURL} language="bash" />
          </TabsContent>
          <TabsContent value="node">
            <CodeBlock code={NODE} language="javascript" />
          </TabsContent>
          <TabsContent value="ruby">
            <CodeBlock code={RUBY} language="ruby" />
          </TabsContent>
        </Tabs>
      </section>

      <section className="space-y-3 px-6 sm:px-8">
        <h2 className="text-lg font-semibold text-foreground">Verifying deliveries</h2>
        <p className="text-sm text-muted-foreground">
          Every delivery is signed with HMAC-SHA256 (scheme version <code>v1</code>) so
          your endpoint can confirm it came from HookRelay. Reject any request whose{' '}
          <code>X-HookRelay-Timestamp</code> differs from the receiver clock by more than
          5 minutes, even if the signature is otherwise valid.
        </p>
        <CodeBlock code={VERIFY} language="ruby" />
      </section>

      <section className="space-y-3 px-6 sm:px-8">
        <h2 className="text-lg font-semibold text-foreground">Delivery guarantees</h2>
        <p className="max-w-prose text-sm text-muted-foreground">
          Delivery runs asynchronously with at-least-once execution. Deduplicate verified
          requests using the stable <code>X-HookRelay-Delivery-Id</code> header or the
          signed event ID scoped to your endpoint. An interrupted attempt may leave its
          outcome unknown even if your endpoint processed the request. The publish API
          accepts an optional <code>Idempotency-Key</code> to deduplicate submissions.
          Automatic retries and confirmed manual replays keep the same logical delivery
          ID. The receiver can therefore recognize repeated requests even when the
          previous outcome was unknown.
        </p>
      </section>

      <section className="space-y-3 px-6 sm:px-8">
        <h2 className="text-lg font-semibold text-foreground">Event types</h2>
        <div className="overflow-hidden rounded-lg border border-border">
          <table className="w-full text-sm">
            <tbody className="divide-y divide-border">
              {[...EVENT_TYPES, 'task.completed' as const].map((type) => (
                <tr key={type}>
                  <td className="px-4 py-2.5 font-mono text-xs text-foreground">
                    {type}
                  </td>
                  <td className="px-4 py-2.5 text-muted-foreground">
                    {type === 'task.completed'
                      ? 'Fired when a task completes.'
                      : EVENT_DESCRIPTIONS[type]}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  )
}
