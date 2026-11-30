import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { getWorkspaceSettings, updateWorkspaceSettings } from '@/lib/mock-engine/api'
import type { WorkspaceSettingsInput } from '@/lib/schemas'

export const workspaceSettingsKey = ['workspace-settings'] as const

export function useWorkspaceSettings() {
  return useQuery({ queryKey: workspaceSettingsKey, queryFn: getWorkspaceSettings })
}

export function useUpdateWorkspaceSettings() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: WorkspaceSettingsInput) => updateWorkspaceSettings(input),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: workspaceSettingsKey }),
  })
}
