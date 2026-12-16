import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { PortfolioSimulator } from './portfolio-simulator'

describe('portfolio simulator', () => {
  beforeEach(() => {
    sessionStorage.clear()
    vi.useFakeTimers()
    vi.stubGlobal(
      'fetch',
      vi.fn(() => {
        throw new Error('Network forbidden')
      }),
    )
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
  })
  it('keeps deterministic retry history and one replay on the logical delivery', () => {
    const simulator = new PortfolioSimulator()
    simulator.publish('transient')
    const id = simulator.publish('exhausted')
    vi.runAllTimers()
    expect(
      simulator.getSnapshot().outcomes.find((item) => item.scenario === 'transient')
        ?.attempts,
    ).toEqual([503, 503, 200])
    expect(simulator.getSnapshot().outcomes[0].attempts).toEqual([500, 500, 500])
    simulator.replay(id)
    expect(() => simulator.replay(id)).toThrow()
    vi.runAllTimers()
    expect(simulator.getSnapshot().outcomes[0]).toMatchObject({
      id,
      status: 'delivered',
      attempts: [500, 500, 500, 200],
    })
    expect(() => simulator.replay(id)).toThrow()
    expect(fetch).not.toHaveBeenCalled()
  })
  it('rejects replay of pending and delivered work and bounds events and replays', () => {
    const simulator = new PortfolioSimulator()
    expect(() => simulator.replay('delivery-demo-0')).toThrow()
    const ids = Array.from({ length: 20 }, () => simulator.publish('exhausted'))
    expect(() => simulator.publish('success')).toThrow(/20 events/)
    expect(() => simulator.replay(ids[0])).toThrow()
    vi.runAllTimers()
    for (const id of ids.slice(0, 5)) simulator.replay(id)
    expect(() => simulator.replay(ids[5])).toThrow(/five/)
  })
  it('reset cancels stale retry updates', () => {
    const simulator = new PortfolioSimulator()
    simulator.publish('transient')
    vi.advanceTimersByTime(350)
    simulator.reset()
    vi.runAllTimers()
    expect(simulator.getSnapshot()).toMatchObject({
      reset_generation: 1,
      clock: 0,
      mutation_counts: { events: 0, replays: 0 },
    })
    expect(simulator.getSnapshot().outcomes).toHaveLength(1)
  })
  it('restores valid tab state and rejects expired or malformed state', () => {
    const simulator = new PortfolioSimulator()
    simulator.publish('success')
    vi.runAllTimers()
    expect(new PortfolioSimulator().getSnapshot().mutation_counts.events).toBe(1)
    sessionStorage.setItem(
      'hookrelay:portfolio:v1',
      JSON.stringify({ ...simulator.getSnapshot(), expires_at: Date.now() - 1 }),
    )
    expect(new PortfolioSimulator().getSnapshot().mutation_counts.events).toBe(0)
    sessionStorage.setItem('hookrelay:portfolio:v1', '{broken')
    expect(new PortfolioSimulator().getSnapshot().outcomes).toHaveLength(1)
  })
  it('continues in memory when storage is unavailable', () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('Storage blocked')
    })
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('Storage blocked')
    })
    const simulator = new PortfolioSimulator()
    simulator.publish('success')
    vi.runAllTimers()
    expect(simulator.getSnapshot().outcomes[0].status).toBe('delivered')
    vi.restoreAllMocks()
  })
})
