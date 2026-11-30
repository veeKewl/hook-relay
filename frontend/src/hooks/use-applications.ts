import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { createApplication, listApplications } from '@/lib/mock-engine/api'
import type { CreateApplicationInput } from '@/lib/schemas'

export const applicationsKey = ['applications'] as const

export function useApplications() {
  return useQuery({
    queryKey: applicationsKey,
    queryFn: listApplications,
  })
}

export function useCreateApplication() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: CreateApplicationInput) => createApplication(input),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: applicationsKey })
    },
  })
}
