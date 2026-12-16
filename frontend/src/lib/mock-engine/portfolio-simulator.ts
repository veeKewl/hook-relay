import { z } from 'zod'
import { readDemoStorage, writeDemoStorage } from './storage'

const outcomeSchema = z.object({
  id: z.string(),
  scenario: z.enum(['success', 'transient', 'exhausted']),
  status: z.enum(['pending', 'retrying', 'delivered', 'failed']),
  attempts: z.array(z.number().int().min(200).max(599)).max(4),
  replayed: z.boolean(),
})
const sessionSchema = z.object({
  seed_version: z.literal(1),
  clock: z.number().int().nonnegative(),
  outcomes: z.array(outcomeSchema).max(21),
  mutation_counts: z.object({
    events: z.number().int().min(0).max(20),
    replays: z.number().int().min(0).max(5),
  }),
  expires_at: z.number(),
  reset_generation: z.number().int().nonnegative(),
})
export type DemoSession = z.infer<typeof sessionSchema>
export type DemoScenario = z.infer<typeof outcomeSchema>['scenario']
export const syntheticPayload = {
  type: 'order.created',
  data: { order_id: 'order_demo_1042', amount: 4200, currency: 'USD' },
}
function fixture(generation = 0): DemoSession {
  return {
    seed_version: 1,
    clock: 0,
    outcomes: [
      {
        id: 'delivery-demo-0',
        scenario: 'success',
        status: 'delivered',
        attempts: [200],
        replayed: false,
      },
    ],
    mutation_counts: { events: 0, replays: 0 },
    expires_at: Date.now() + 86_400_000,
    reset_generation: generation,
  }
}

/** All work is synthetic. Timers only mutate the current tab's bounded snapshot. */
export class PortfolioSimulator {
  private state: DemoSession
  private listeners = new Set<() => void>()
  private timers = new Set<ReturnType<typeof setTimeout>>()
  constructor() {
    const parsed = sessionSchema.safeParse(readDemoStorage())
    this.state =
      parsed.success &&
      parsed.data.expires_at > Date.now() &&
      parsed.data.expires_at <= Date.now() + 86_400_000
        ? parsed.data
        : fixture()
    // A reload resumes bounded pending cycles rather than leaving them stuck.
    for (const outcome of this.state.outcomes) {
      if (outcome.status === 'pending' || outcome.status === 'retrying')
        this.schedule(outcome.id)
    }
  }
  getSnapshot = () => this.state
  subscribe = function subscribe(this: PortfolioSimulator, listener: () => void) {
    const listeners = this.listeners
    listeners.add(listener)
    return function unsubscribe() {
      listeners.delete(listener)
    }
  }.bind(this)
  private commit(next: DemoSession) {
    this.state = next
    writeDemoStorage(next)
    for (const listener of this.listeners) listener()
  }
  publish(scenario: DemoScenario): string {
    this.expireIfNeeded()
    if (this.state.mutation_counts.events >= 20)
      throw new Error('Demo limit reached: reset to publish more than 20 events.')
    const count = this.state.mutation_counts.events + 1
    const id = `delivery-demo-${count}`
    this.commit({
      ...this.state,
      clock: this.state.clock + 1,
      mutation_counts: { ...this.state.mutation_counts, events: count },
      outcomes: [
        { id, scenario, status: 'pending', attempts: [], replayed: false },
        ...this.state.outcomes,
      ],
    })
    this.schedule(id)
    return id
  }
  replay(id: string): void {
    this.expireIfNeeded()
    const outcome = this.state.outcomes.find((item) => item.id === id)
    if (!outcome || outcome.status !== 'failed' || outcome.replayed)
      throw new Error('Only an exhausted delivery can be replayed once.')
    if (this.state.mutation_counts.replays >= 5)
      throw new Error('Demo limit reached: five manual replays per session.')
    this.commit({
      ...this.state,
      mutation_counts: {
        ...this.state.mutation_counts,
        replays: this.state.mutation_counts.replays + 1,
      },
      outcomes: this.state.outcomes.map((item) =>
        item.id === id ? { ...item, status: 'pending', replayed: true } : item,
      ),
    })
    this.schedule(id)
  }
  reset(): void {
    for (const timer of this.timers) clearTimeout(timer)
    this.timers.clear()
    this.commit(fixture(this.state.reset_generation + 1))
  }
  private expireIfNeeded() {
    if (this.state.expires_at <= Date.now()) this.reset()
  }
  private schedule(id: string) {
    const generation = this.state.reset_generation
    function runAttempt(this: PortfolioSimulator) {
      this.timers.delete(timer)
      this.expireIfNeeded()
      if (generation !== this.state.reset_generation) return
      this.commit({
        ...this.state,
        clock: this.state.clock + 1,
        outcomes: this.state.outcomes.map(function applyOutcome(item) {
          if (item.id !== id) return item
          const code =
            item.replayed ||
            item.scenario === 'success' ||
            (item.scenario === 'transient' && item.attempts.length === 2)
              ? 200
              : item.scenario === 'transient'
                ? 503
                : 500
          const attempts = [...item.attempts, code]
          return {
            ...item,
            attempts,
            status:
              code === 200 ? 'delivered' : attempts.length >= 3 ? 'failed' : 'retrying',
          }
        }),
      })
      const outcome = this.state.outcomes.find((item) => item.id === id)
      if (outcome?.status === 'retrying') this.schedule(id)
    }
    const timer = setTimeout(runAttempt.bind(this), 350)
    this.timers.add(timer)
  }
}
