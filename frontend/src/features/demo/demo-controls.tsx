import { useState } from 'react'
import { Button } from '@/components/ui/button'
import type {
  DemoScenario,
  PortfolioSimulator,
} from '@/lib/mock-engine/portfolio-simulator'

export function DemoControls({ simulator }: { simulator: PortfolioSimulator }) {
  const [scenario, setScenario] = useState<DemoScenario>('success')
  const [message, setMessage] = useState('')
  return (
    <section className="flex flex-wrap items-center gap-3 border-b p-6">
      <label htmlFor="scenario">Simulated response</label>
      <select
        id="scenario"
        className="rounded border bg-background p-2"
        value={scenario}
        onChange={(event) => setScenario(event.target.value as DemoScenario)}
      >
        <option value="success">Success · 200</option>
        <option value="transient">Transient · 503, 503, 200</option>
        <option value="exhausted">Exhausted · 500, 500, 500</option>
      </select>
      <Button
        onClick={function handleControl() {
          try {
            simulator.publish(scenario)
            setMessage('Synthetic event published.')
          } catch (error) {
            setMessage(error instanceof Error ? error.message : 'Simulation unavailable.')
          }
        }}
      >
        Publish fixture event
      </Button>
      <Button
        variant="outline"
        onClick={function handleControl() {
          simulator.reset()
          setMessage('Demo reset to the fixture.')
        }}
      >
        Reset demo
      </Button>
      <p role="status" className="text-sm text-muted-foreground">
        {message}
      </p>
    </section>
  )
}
