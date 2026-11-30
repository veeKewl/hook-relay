import { z } from 'zod'

export const APPLICATION_ENVIRONMENTS = ['development', 'staging', 'production'] as const

export const applicationFormSchema = z.object({
  name: z
    .string()
    .trim()
    .min(2, 'Name must be at least 2 characters')
    .max(100, 'Name must be at most 100 characters'),
  description: z
    .string()
    .trim()
    .max(1000, 'Description must be at most 1000 characters')
    .optional(),
  environment: z.enum(APPLICATION_ENVIRONMENTS),
})

export type ApplicationFormInput = z.infer<typeof applicationFormSchema>
