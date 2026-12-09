import { z } from 'zod'

export const retryPolicySchema = z
  .object({
    enabled: z.boolean(),
    max_attempts: z.number().int().min(1).max(10),
    initial_delay_seconds: z.number().int().min(1).max(86400),
    max_delay_seconds: z.number().int().min(1).max(86400),
  })
  .refine((policy) => policy.max_delay_seconds >= policy.initial_delay_seconds, {
    message: 'Maximum delay must be at least the initial delay.',
    path: ['max_delay_seconds'],
  })

export type RetryPolicy = z.infer<typeof retryPolicySchema>
