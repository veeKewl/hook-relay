import { useMemo } from 'react'
import { useApplications } from '@/hooks/use-applications'

export function useApplicationsMap(): Map<string, string> {
  const { data: applications } = useApplications()
  return useMemo(
    () => new Map((applications ?? []).map((a) => [a.id, a.name])),
    [applications],
  )
}
