export function EventTypeBadge({ type }: { type: string }) {
  return (
    <span className="inline-flex items-center rounded-md border border-border bg-muted px-2 py-0.5 font-mono text-xs text-foreground">
      {type}
    </span>
  )
}
