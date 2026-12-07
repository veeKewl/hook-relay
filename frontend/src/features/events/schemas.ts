import { z } from 'zod'

export const publishTestEventSchema = z.object({
  application_id: z.string().min(1, 'Select an application'),
  type: z.string().min(1, 'Select an event type'),
  payload: z.string().refine(
    (value) => {
      try {
        const parsed = JSON.parse(value)
        return typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed)
      } catch {
        return false
      }
    },
    { message: 'Payload must be valid JSON object' },
  ),
})

export type PublishTestEventInput = z.infer<typeof publishTestEventSchema>
