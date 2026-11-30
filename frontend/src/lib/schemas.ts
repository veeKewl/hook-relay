import { z } from 'zod'
import { EVENT_TYPES } from '@/lib/types'

export const createApplicationSchema = z.object({
  name: z.string().trim().min(2, 'Name must be at least 2 characters').max(60),
  description: z.string().trim().max(240),
})
export type CreateApplicationInput = z.infer<typeof createApplicationSchema>

export const simulatedBehaviorSchema = z.enum(['reliable', 'flaky', 'slow', 'down'])

export const createEndpointSchema = z.object({
  applicationId: z.string().min(1, 'Select an application'),
  url: z.url('Enter a valid URL, e.g. https://example.com/webhooks'),
  description: z.string().trim().max(240),
  subscribedEvents: z.array(z.enum(EVENT_TYPES)).min(1, 'Select at least one event'),
  simulatedBehavior: simulatedBehaviorSchema,
})
export type CreateEndpointInput = z.infer<typeof createEndpointSchema>

export const publishEventSchema = z.object({
  applicationId: z.string().min(1, 'Select an application'),
  type: z.enum(EVENT_TYPES),
  payload: z
    .string()
    .min(2, 'Payload is required')
    .refine(
      (value) => {
        try {
          JSON.parse(value)
          return true
        } catch {
          return false
        }
      },
      { message: 'Payload must be valid JSON' },
    ),
})
export type PublishEventInput = z.infer<typeof publishEventSchema>

export const createApiKeySchema = z.object({
  label: z.string().trim().min(2, 'Label must be at least 2 characters').max(60),
})
export type CreateApiKeyInput = z.infer<typeof createApiKeySchema>

export const workspaceSettingsSchema = z.object({
  workspaceName: z
    .string()
    .trim()
    .min(2, 'Workspace name must be at least 2 characters')
    .max(60),
})
export type WorkspaceSettingsInput = z.infer<typeof workspaceSettingsSchema>
