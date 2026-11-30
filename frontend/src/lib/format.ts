import { format, formatDistanceToNowStrict } from 'date-fns'

export function relativeTime(iso: string): string {
  return formatDistanceToNowStrict(new Date(iso), { addSuffix: true })
}

export function absoluteTime(iso: string): string {
  return format(new Date(iso), "MMM d, yyyy 'at' h:mm:ss a")
}

export function durationMs(ms: number | null): string {
  if (ms === null) return '—'
  if (ms < 1000) return `${ms}ms`
  return `${(ms / 1000).toFixed(2)}s`
}

export function truncateMiddle(value: string, max = 42): string {
  if (value.length <= max) return value
  const half = Math.floor((max - 3) / 2)
  return `${value.slice(0, half)}...${value.slice(value.length - half)}`
}
