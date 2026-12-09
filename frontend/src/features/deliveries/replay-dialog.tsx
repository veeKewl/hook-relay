import { useState } from 'react'
import { Button } from '@/components/ui/button'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog'
import { useApplicationsMap } from '@/features/applications/queries'
import { useConfirmReplay, useReplayPreview } from './replay-queries'

export function ReplayDialog({ ids, onClose }: { ids: string[]; onClose: () => void }) {
  const preview = useReplayPreview()
  const confirm = useConfirmReplay()
  const applications = useApplicationsMap()
  const [acknowledged, setAcknowledged] = useState(false)
  const changed = preview.data?.items.filter((item) => item.destination_changed) ?? []

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open && !confirm.isPending) onClose()
      }}
    >
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>
            Replay {ids.length === 1 ? 'delivery' : `${ids.length} deliveries`}
          </DialogTitle>
          <DialogDescription>
            HookRelay may send an event more than once. Receivers can deduplicate using
            the delivery ID.
          </DialogDescription>
        </DialogHeader>
        {!preview.data && !preview.isPending && (
          <Button onClick={() => preview.mutate(ids)}>
            {preview.isError ? 'Retry review' : 'Review selected deliveries'}
          </Button>
        )}
        {preview.isPending && <p role="status">Loading the selected deliveries…</p>}
        {preview.error && <p role="alert">{preview.error.message}</p>}
        {preview.data && (
          <ul className="max-h-64 space-y-2 overflow-y-auto">
            {preview.data.items.map((item) => (
              <li className="rounded border px-3 py-2 text-sm" key={item.delivery_id}>
                <p>
                  {item.endpoint_name} ·{' '}
                  {applications.get(item.application_id) ?? item.application_id}
                </p>
                <p className="break-all text-xs text-muted-foreground">
                  {item.event_type} · {item.event_id}
                </p>
                <p className="break-all text-xs">
                  {item.destination_changed
                    ? `${item.original_origin ?? 'Unavailable'} → `
                    : ''}
                  {item.target_origin ?? 'Unavailable'}
                  {item.destination_changed ? ' (destination changed)' : ''}
                </p>
                {item.eligibility.reason && (
                  <p className="text-xs text-destructive">
                    {item.eligibility.reason.message}
                  </p>
                )}
              </li>
            ))}
          </ul>
        )}
        {changed.length > 0 && !confirm.isSuccess && (
          <label className="flex items-center gap-2 text-sm">
            <input
              type="checkbox"
              checked={acknowledged}
              onChange={(e) => setAcknowledged(e.target.checked)}
            />
            I approve the changed destinations shown above.
          </label>
        )}
        {confirm.error && (
          <p role="alert">
            {confirm.error.message} Retry to resume the same confirmation.
          </p>
        )}
        {confirm.data && (
          <ul
            aria-label="Replay results"
            className="max-h-36 space-y-1 overflow-y-auto text-sm"
            role="status"
          >
            {confirm.data.items.map((item) => (
              <li key={item.id}>
                {item.delivery_id} ·{' '}
                {item.admission_status === 'accepted'
                  ? 'Replay queued'
                  : item.refusal_reason?.message}
              </li>
            ))}
          </ul>
        )}
        <DialogFooter>
          <Button variant="outline" disabled={confirm.isPending} onClick={onClose}>
            {confirm.isSuccess ? 'Done' : 'Cancel'}
          </Button>
          {preview.data && !confirm.isSuccess && (
            <Button
              disabled={confirm.isPending || (changed.length > 0 && !acknowledged)}
              onClick={() =>
                preview.data &&
                confirm.mutate({
                  preview: preview.data,
                  acknowledged: changed.map((item) => item.delivery_id),
                })
              }
            >
              {confirm.isPending
                ? 'Queuing…'
                : confirm.isError
                  ? 'Retry confirmation'
                  : 'Confirm replay'}
            </Button>
          )}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
