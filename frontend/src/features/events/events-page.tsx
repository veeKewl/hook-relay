import { useSearchParams } from 'react-router'
import { EventDetailSheet } from './event-detail-sheet'
import { useMemo, useState } from 'react'
import { Search } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { PageHeader } from '@/components/page-header'
import { Input } from '@/components/ui/input'
import { ApplicationSwitcher, ALL_APPLICATIONS } from '@/components/application-switcher'
import { ErrorState } from '@/components/error-state'
import { EventsTable } from '@/features/events/events-table'
import { PublishEventButton } from '@/features/events/publish-event-dialog'
import { useApplicationsList } from '@/features/applications/queries'
import { useEventsList } from '@/features/events/queries'
import { useUiStore } from '@/stores/ui-store'

export function EventsPage() {
  const { data: applicationsPages } = useApplicationsList()
  const applications = useMemo(
    () => applicationsPages?.pages.flatMap((page) => page.data) ?? [],
    [applicationsPages],
  )
  const selectedApplicationId = useUiStore((s) => s.selectedApplicationId)
  const setSelectedApplicationId = useUiStore((s) => s.setSelectedApplicationId)
  const [search, setSearch] = useState('')
  const [params, setParams] = useSearchParams()

  const applicationFilter = selectedApplicationId ?? ALL_APPLICATIONS
  const {
    data: eventsPages,
    isLoading,
    isError,
    refetch,
    hasNextPage,
    isFetchingNextPage,
    fetchNextPage,
  } = useEventsList(
    applicationFilter === ALL_APPLICATIONS ? {} : { application_id: applicationFilter },
  )
  const events = useMemo(
    () => eventsPages?.pages.flatMap((page) => page.data) ?? [],
    [eventsPages],
  )

  const filtered = useMemo(
    function filterEvents() {
      if (!search.trim()) return events
      const q = search.trim().toLowerCase()
      return events.filter(
        (e) => e.event_type.toLowerCase().includes(q) || e.id.toLowerCase().includes(q),
      )
    },
    [events, search],
  )

  return (
    <div className="pb-12">
      <PageHeader
        title="Events"
        description="Every event published through the API, with its raw payload."
        action={
          <PublishEventButton
            applications={applications}
            defaultApplicationId={selectedApplicationId ?? undefined}
          />
        }
      />
      <div className="flex flex-wrap items-center gap-3 px-6 py-4 sm:px-8">
        <ApplicationSwitcher
          applications={applications}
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
        {isError ? (
          <ErrorState
            title="Couldn't load events"
            description="Something went wrong fetching events from the server."
            onRetry={() => refetch()}
          />
        ) : (
          <div className="rounded-lg border border-border">
            <EventsTable
              key={applicationFilter}
              events={filtered}
              isLoading={isLoading}
            />
          </div>
        )}
        {hasNextPage && (
          <Button
            className="mt-3"
            variant="outline"
            onClick={() => void fetchNextPage()}
            disabled={isFetchingNextPage}
          >
            {isFetchingNextPage ? 'Loading…' : 'Load more'}
          </Button>
        )}
      </div>
      {params.get('id') && (
        <EventDetailSheet
          eventId={params.get('id')}
          onOpenChange={(open) => {
            if (!open) setParams({})
          }}
        />
      )}
    </div>
  )
}
