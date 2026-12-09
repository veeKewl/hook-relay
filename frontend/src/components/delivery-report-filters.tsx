import { useId, useState, type FormEvent, type ReactNode } from 'react'
import { z } from 'zod'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { ApplicationSwitcher, ALL_APPLICATIONS } from '@/components/application-switcher'
import { useApplicationsList } from '@/features/applications/queries'
import { useEndpointsList } from '@/features/endpoints/queries'
import type { ReportFilters } from '@/lib/api/failed-deliveries'

const dateRange = z
  .object({ start: z.iso.date(), end: z.iso.date() })
  .refine(function isWithinDateRange({ start, end }) {
    const days = (Date.parse(end) - Date.parse(start)) / 86400000
    return days >= 0 && days < 90
  }, 'Choose up to 90 UTC calendar days.')

export function DeliveryReportFilters({
  filters,
  onChange,
  children,
}: {
  filters: ReportFilters
  onChange: (filters: ReportFilters) => void
  children?: ReactNode
}) {
  const id = useId()
  const apps = useApplicationsList()
  const endpoints = useEndpointsList({ application_id: filters.application_id })
  const [dateError, setDateError] = useState('')
  const today = new Date()
  const windowStart = new Date(today.getTime() - 13 * 86400000)

  function applyDates(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const values = new FormData(event.currentTarget)
    const result = dateRange.safeParse({
      start: values.get('start'),
      end: values.get('end'),
    })
    if (!result.success) {
      setDateError('Choose both dates in a UTC range of up to 90 days.')
      return
    }
    setDateError('')
    onChange({ ...filters, start_date: result.data.start, end_date: result.data.end })
  }

  const selectClass = 'h-9 rounded-md border border-input bg-background px-2 text-sm'
  return (
    <div className="flex flex-wrap items-end gap-3 px-6 py-4 sm:px-8">
      <ApplicationSwitcher
        applications={apps.data?.pages.flatMap((page) => page.data) ?? []}
        value={filters.application_id ?? ALL_APPLICATIONS}
        onChange={(applicationId) =>
          onChange({
            ...filters,
            application_id:
              applicationId === ALL_APPLICATIONS ? undefined : applicationId,
            webhook_endpoint_id: undefined,
          })
        }
        allowAll
      />
      <div className="grid gap-1">
        <Label htmlFor={`${id}-endpoint`}>Endpoint</Label>
        <select
          className={selectClass}
          id={`${id}-endpoint`}
          value={filters.webhook_endpoint_id ?? ''}
          onChange={(e) =>
            onChange({ ...filters, webhook_endpoint_id: e.target.value || undefined })
          }
        >
          <option value="">All endpoints</option>
          {endpoints.data?.pages
            .flatMap((page) => page.data)
            .map((endpoint) => (
              <option key={endpoint.id} value={endpoint.id}>
                {endpoint.name}
              </option>
            ))}
        </select>
      </div>
      {endpoints.hasNextPage && (
        <Button
          size="sm"
          variant="outline"
          onClick={() => void endpoints.fetchNextPage()}
        >
          More endpoints
        </Button>
      )}
      {apps.hasNextPage && (
        <Button size="sm" variant="outline" onClick={() => void apps.fetchNextPage()}>
          More applications
        </Button>
      )}
      <form className="flex flex-wrap items-end gap-2" onSubmit={applyDates}>
        <div className="grid gap-1">
          <Label htmlFor={`${id}-start`}>From (UTC)</Label>
          <Input
            id={`${id}-start`}
            name="start"
            type="date"
            defaultValue={filters.start_date ?? windowStart.toISOString().slice(0, 10)}
          />
        </div>
        <div className="grid gap-1">
          <Label htmlFor={`${id}-end`}>To (UTC)</Label>
          <Input
            id={`${id}-end`}
            name="end"
            type="date"
            defaultValue={filters.end_date ?? today.toISOString().slice(0, 10)}
          />
        </div>
        <Button type="submit" variant="outline">
          Apply dates
        </Button>
        {dateError && (
          <p className="text-xs text-destructive" role="alert">
            {dateError}
          </p>
        )}
      </form>
      {children}
    </div>
  )
}
