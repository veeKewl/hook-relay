import { z } from 'zod'

export const ENDPOINT_STATUSES = ['active', 'disabled', 'archived'] as const

export const endpointFormSchema = z.object({
  application_id: z.string().min(1, 'Select an application'),
  name: z
    .string()
    .trim()
    .min(1, 'Name is required')
    .max(100, 'Name must be at most 100 characters'),
  destination_url: z
    .string()
    .trim()
    .url('Enter a valid URL, e.g. https://example.com/webhooks')
    .refine((value) => value.startsWith('https://'), 'Destination URL must use https://'),
  description: z
    .string()
    .trim()
    .max(1000, 'Description must be at most 1000 characters')
    .optional(),
  status: z.enum(ENDPOINT_STATUSES),
  event_types: z.array(z.string()),
})

export type EndpointFormInput = z.infer<typeof endpointFormSchema>
