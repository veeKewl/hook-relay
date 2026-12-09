import { useState } from 'react'
import { Button } from '@/components/ui/button'
import { ReplayDialog } from './replay-dialog'
import type { DeliverySummary } from './schemas'

export function ReplayAction({ delivery }: { delivery: DeliverySummary }) {
  const [open, setOpen] = useState(false)

  if (!delivery.replay_eligibility.eligible && !open) {
    return delivery.status === 'failed' ? (
      <p className="text-sm text-muted-foreground">
        {delivery.replay_eligibility.reason?.message}
      </p>
    ) : null
  }

  return (
    <>
      <Button type="button" variant="outline" onClick={() => setOpen(true)}>
        Replay delivery
      </Button>
      {open && <ReplayDialog ids={[delivery.id]} onClose={() => setOpen(false)} />}
    </>
  )
}
