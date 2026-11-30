import { useMemo, useState } from 'react'
import { Search } from 'lucide-react'
import { PageHeader } from '@/components/page-header'
import { Input } from '@/components/ui/input'
import { ApplicationSwitcher, ALL_APPLICATIONS } from '@/components/application-switcher'
import { EventsTable } from '@/features/events/events-table'
import { PublishEventButton } from '@/features/events/publish-event-dialog'
import { useApplications } from '@/hooks/use-applications'
import { useEvents } from '@/hooks/use-events'
import { useUiStore } from '@/stores/ui-store'

export function EventsPage() {
  const { data: applications } = useApplications()
  const selectedApplicationId = useUiStore((s) => s.selectedApplicationId)
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)
  const [search, setSearch] = useState('')

  const applicationFilter = selectedApplicationId ?? ALL_APPLICATIONS
  const { data: events, isLoading } = useEvents(
    applicationFilter === ALL_APPLICATIONS ? undefined : applicationFilter,
  )

  const filtered = useMemo(() => {
    if (!events) return []
    if (!search.trim()) return events
    const q = search.trim().toLowerCase()
    return events.filter(
      (e) => e.type.toLowerCase().includes(q) || e.id.toLowerCase().includes(q),
    )
  }, [events, search])

  return (
    <div className="pb-12">
      <PageHeader
        title="Events"
        description="Every event published through the API, with its raw payload."
        action={
          <PublishEventButton
            applications={applications ?? []}
            defaultApplicationId={selectedApplicationId ?? undefined}
          />
        }
      />
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <ApplicationSwitcher
          applications={applications ?? []}
          value={applicationFilter}
          onChange={setSelectedApplicationId}
          allowAll
        />
        <div className="relative w-full max-w-xs sm:w-56">
          <Search className="pointer-events-none absolute left-2.5 top-1/2 size-3.5 -translate-y-1/2 text-muted-foreground" />
          <Input
            placeholder="Search by type or ID"
            className="pl-8"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
        </div>
      </div>
      <div className="px-6 pb-6 sm:px-8">
        <div className="rounded-lg border border-border">
          <EventsTable events={filtered} isLoading={isLoading} />
        </div>
      </div>
    </div>
  )
}
