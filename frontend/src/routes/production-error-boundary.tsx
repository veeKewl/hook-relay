import { Button } from '@/components/ui/button'

export function ProductionErrorBoundary() {
  return (
    <main className="space-y-3 p-6">
      <h1 className="text-lg font-semibold">This page could not load</h1>
      <p>Reload the page to try again.</p>
      <Button onClick={() => window.location.reload()}>Reload page</Button>
    </main>
  )
}
