import { useState, useSyncExternalStore } from 'react'
import { Link, NavLink, useLocation, useParams } from 'react-router'
import { PageHeader } from '@/components/page-header'
import { DeliveryStatusBadge } from '@/components/status-badge'
import { JsonViewer } from '@/components/json-viewer'
import { Button } from '@/components/ui/button'
import { DemoControls } from '@/features/demo/demo-controls'
import {
  PortfolioSimulator,
  syntheticPayload,
} from '@/lib/mock-engine/portfolio-simulator'

const simulator = new PortfolioSimulator()
export function DemoDashboard() {
  const session = useSyncExternalStore(simulator.subscribe, simulator.getSnapshot)
  const { deliveryId } = useParams()
  const { pathname } = useLocation()
  const section = pathname.split('/')[1] || 'overview'
  const [confirmation, setConfirmation] = useState<string | null>(null)
  const [message, setMessage] = useState('')
  const selected = session.outcomes.find((item) => item.id === deliveryId)
  return (
    <main className="min-h-screen bg-background text-foreground">
      <div className="border-b bg-primary/10 px-6 py-3 text-sm font-medium">
        HookRelay · Simulation — synthetic data, browser-only actions
      </div>
      <PageHeader
        title={section === 'overview' ? 'Delivery overview' : `Demo ${section}`}
        description="Demo workspace / Northstar Commerce · order.created → Order receiver"
      />
      <nav
        className="flex flex-wrap gap-5 border-b px-6 py-4 text-sm"
        aria-label="Demo navigation"
      >
        {[
          'Overview',
          'Applications',
          'Endpoints',
          'Subscriptions',
          'Events',
          'Deliveries',
          'Analytics',
        ].map((label) => (
          <NavLink
            key={label}
            end={label === 'Overview'}
            to={label === 'Overview' ? '/' : `/${label.toLowerCase()}`}
            className="aria-[current=page]:font-semibold aria-[current=page]:underline"
          >
            {label}
          </NavLink>
        ))}
      </nav>
      <DemoControls simulator={simulator} />
      <div className="space-y-6 p-6 sm:p-8">
        <section aria-label="Simulated telemetry" className="grid gap-4 sm:grid-cols-3">
          <div className="rounded-lg border p-4">
            Simulated deliveries{' '}
            <strong className="block text-2xl">{session.outcomes.length}</strong>
          </div>
          <div className="rounded-lg border p-4">
            Simulated delivered{' '}
            <strong className="block text-2xl">
              {session.outcomes.filter((item) => item.status === 'delivered').length}
            </strong>
          </div>
          <div className="rounded-lg border p-4">
            Simulated attempts{' '}
            <strong className="block text-2xl">
              {session.outcomes.reduce((sum, item) => sum + item.attempts.length, 0)}
            </strong>
          </div>
        </section>
        <DemoWorkspace
          section={section}
          deliveryIds={session.outcomes.map((item) => item.id)}
        />
        {deliveryId && !selected ? (
          <section>
            <h2>That synthetic delivery is unavailable.</h2>
            <Link to="/deliveries">Back to demo deliveries</Link>
          </section>
        ) : (
          <>
            <section>
              <h2 className="mb-3 font-medium">Simulated delivery timeline</h2>
              <ul className="divide-y rounded-lg border">
                {(selected ? [selected] : session.outcomes).map((item) => (
                  <li key={item.id} className="space-y-3 p-4">
                    <div className="flex flex-wrap items-center justify-between gap-3">
                      <Link
                        className="font-mono text-sm underline"
                        to={`/deliveries/${item.id}`}
                      >
                        {item.id}
                      </Link>
                      <span className="flex items-center gap-2 text-sm">
                        Simulated <DeliveryStatusBadge status={item.status} />
                      </span>
                    </div>
                    <p className="text-sm">
                      Attempt history:{' '}
                      {item.attempts.length
                        ? item.attempts
                            .map((code, index) => `#${index + 1} HTTP ${code}`)
                            .join(' → ')
                        : 'Pending'}
                    </p>
                    {item.status === 'failed' && !item.replayed && (
                      <Button variant="outline" onClick={() => setConfirmation(item.id)}>
                        Replay simulated delivery
                      </Button>
                    )}
                    {confirmation === item.id && item.status === 'failed' && (
                      <div className="space-x-3">
                        <span>Confirm one simulated replay?</span>
                        <Button
                          onClick={function confirmReplay() {
                            try {
                              simulator.replay(item.id)
                              setMessage('Replay queued.')
                            } catch (error) {
                              setMessage(
                                error instanceof Error
                                  ? error.message
                                  : 'Replay unavailable.',
                              )
                            }
                            setConfirmation(null)
                          }}
                        >
                          Confirm replay
                        </Button>
                        <Button variant="outline" onClick={() => setConfirmation(null)}>
                          Cancel
                        </Button>
                      </div>
                    )}
                    {selected && (
                      <div className="space-y-3">
                        <h3>Synthetic request</h3>
                        <JsonViewer value={syntheticPayload} />
                        <h3>Simulated response</h3>
                        <JsonViewer
                          value={
                            item.attempts.at(-1) === 200
                              ? { received: true, simulated: true }
                              : { error: 'simulated_receiver_failure', simulated: true }
                          }
                        />
                      </div>
                    )}
                  </li>
                ))}
              </ul>
            </section>
          </>
        )}
        <p role="status">{message}</p>
        <p className="text-xs text-muted-foreground">
          Session usage: {session.mutation_counts.events}/20 fixture events ·{' '}
          {session.mutation_counts.replays}/5 manual replays. Each automatic cycle has at
          most three attempts. Reset restores the fixture.
        </p>
      </div>
    </main>
  )
}

const applications = [
  {
    name: 'Northstar Commerce',
    endpoint: 'Order receiver',
    url: 'https://receiver.example.invalid/orders',
    event: 'order.created',
  },
  {
    name: 'Atlas Ops',
    endpoint: 'Task receiver',
    url: 'https://receiver.example.invalid/tasks',
    event: 'task.completed',
  },
]

function DemoWorkspace({
  section,
  deliveryIds,
}: {
  section: string
  deliveryIds: string[]
}) {
  const configurationSection = ['applications', 'endpoints', 'subscriptions'].includes(
    section,
  )
  if (section === 'events') {
    return (
      <section className="rounded-lg border p-4">
        <h2 className="font-medium">Synthetic events</h2>
        <ul className="mt-2 space-y-2 text-sm">
          {deliveryIds.map((id) => (
            <li key={id}>
              <code>{id.replace('delivery', 'event')}</code> · order.created ·{' '}
              <Link className="underline" to={`/deliveries/${id}`}>
                View delivery
              </Link>
            </li>
          ))}
        </ul>
      </section>
    )
  }
  if (!configurationSection) return null

  return (
    <section className="rounded-lg border p-4">
      <h2 className="font-medium">Synthetic {section}</h2>
      <ul className="mt-2 space-y-2 text-sm">
        {applications.map((application) => (
          <li key={application.name} className="break-words">
            <strong>{application.name}</strong>
            {section === 'applications' && <span> · Active</span>}
            {section === 'endpoints' && (
              <span>
                {' '}
                · {application.endpoint} · {application.url}
              </span>
            )}
            {section === 'subscriptions' && (
              <span>
                {' '}
                · {application.event} → {application.endpoint}
              </span>
            )}
          </li>
        ))}
      </ul>
    </section>
  )
}
