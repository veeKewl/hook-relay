import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import type { Application } from '@/lib/types'

export const ALL_APPLICATIONS = 'all'

export function ApplicationSwitcher({
  applications,
  value,
  onChange,
  allowAll,
}: {
  applications: Application[]
  value: string | null
  onChange: (id: string) => void
  allowAll?: boolean
}) {
  if (applications.length === 0) return null

  return (
    <Select
      value={value ?? (allowAll ? ALL_APPLICATIONS : applications[0]?.id)}
      onValueChange={onChange}
    >
      <SelectTrigger className="w-48" aria-label="Filter by application">
        <SelectValue placeholder="All applications" />
      </SelectTrigger>
      <SelectContent>
        {allowAll && <SelectItem value={ALL_APPLICATIONS}>All applications</SelectItem>}
        {applications.map((app) => (
          <SelectItem key={app.id} value={app.id}>
            {app.name}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  )
}
