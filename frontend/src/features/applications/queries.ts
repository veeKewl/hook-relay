import { useMemo } from 'react'
import {
  useInfiniteQuery,
  useMutation,
  useQuery,
  useQueryClient,
} from '@tanstack/react-query'
import {
  archiveApplication,
  createApplication,
  getApplication,
  listApplications,
  restoreApplication,
  updateApplication,
  type CreateApplicationPayload,
  type ListApplicationsParams,
  type UpdateApplicationPayload,
} from '@/lib/api/applications'

function applicationsKey(filters: Omit<ListApplicationsParams, 'cursor'>) {
  return ['real-applications', filters] as const
}

export function useApplicationsList(
  filters: Omit<ListApplicationsParams, 'cursor' | 'limit'> = {},
) {
  return useInfiniteQuery({
    queryKey: applicationsKey(filters),
    queryFn: ({ pageParam }: { pageParam?: string }) =>
      listApplications({ ...filters, cursor: pageParam }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (lastPage) => lastPage.meta.next_cursor ?? undefined,
  })
}

// id -> name lookup for pages that already read real data (Events,
// Deliveries, API Keys) and need to display an owning application's name
// without duplicating the full list query's shape.
export function useApplicationsMap(): Map<string, string> {
  const { data } = useApplicationsList()
  return useMemo(
    () =>
      new Map(
        (data?.pages.flatMap((page) => page.data) ?? []).map((a) => [a.id, a.name]),
      ),
    [data],
  )
}

export function useApplication(id: string | undefined) {
  return useQuery({
    queryKey: ['real-application', id],
    queryFn: () => getApplication(id as string),
    enabled: Boolean(id),
  })
}

function invalidateApplications(
  queryClient: ReturnType<typeof useQueryClient>,
  id?: string,
) {
  queryClient.invalidateQueries({ queryKey: ['real-applications'] })
  if (id) queryClient.invalidateQueries({ queryKey: ['real-application', id] })
}

export function useCreateApplication() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (payload: CreateApplicationPayload) => createApplication(payload),
    onSuccess: () => invalidateApplications(queryClient),
  })
}

export function useUpdateApplication() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({ id, payload }: { id: string; payload: UpdateApplicationPayload }) =>
      updateApplication(id, payload),
    onSuccess: (_result, { id }) => invalidateApplications(queryClient, id),
  })
}

export function useArchiveApplication() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (id: string) => archiveApplication(id),
    onSuccess: (_result, id) => invalidateApplications(queryClient, id),
  })
}

export function useRestoreApplication() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (id: string) => restoreApplication(id),
    onSuccess: (_result, id) => invalidateApplications(queryClient, id),
  })
}
