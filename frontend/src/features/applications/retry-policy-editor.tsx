import { useId, useState, type FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { readRetryPolicy, saveRetryPolicy } from '@/lib/api/retry-policies'
import { retryPolicySchema, type RetryPolicy } from './retry-policy-schemas'

const numericFields = [
  ['max_attempts', 'Maximum attempts'],
  ['initial_delay_seconds', 'Initial delay (seconds)'],
  ['max_delay_seconds', 'Maximum delay (seconds)'],
] as const

export function RetryPolicyEditor({
  application,
  id,
  disabled = false,
}: {
  application: boolean
  id: string
  disabled?: boolean
}) {
  const inputId = useId()
  const queryClient = useQueryClient()
  const queryKey = ['retry-policy', application, id] as const
  const query = useQuery({
    queryKey,
    queryFn: () => readRetryPolicy(application, id),
    retry: false,
  })
  const save = useMutation({
    mutationFn: (values: RetryPolicy | null) => saveRetryPolicy(application, id, values),
    onSuccess(data) {
      queryClient.setQueryData(queryKey, data)
      if (application)
        void queryClient.invalidateQueries({ queryKey: ['retry-policy', false] })
    },
  })
  const [formError, setFormError] = useState('')

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const data = new FormData(event.currentTarget)
    const parsed = retryPolicySchema.safeParse({
      enabled: data.has('enabled'),
      max_attempts: Number(data.get('max_attempts')),
      initial_delay_seconds: Number(data.get('initial_delay_seconds')),
      max_delay_seconds: Number(data.get('max_delay_seconds')),
    })
    setFormError(
      parsed.success
        ? ''
        : (parsed.error.issues[0]?.message ?? 'Check the retry policy.'),
    )
    if (parsed.success) save.mutate(parsed.data)
  }

  return (
    <section className="mx-4 space-y-3 rounded-md border p-3" aria-label="Retry policy">
      <h3 className="text-sm font-medium">Retry policy</h3>
      {query.isPending && (
        <p className="text-sm text-muted-foreground">Loading retry policy…</p>
      )}
      {query.isError && (
        <p role="alert" className="text-sm text-destructive">
          Could not load retry policy.
        </p>
      )}
      {query.data && (
        <form className="space-y-3" onSubmit={submit} key={JSON.stringify(query.data)}>
          <p className="text-xs text-muted-foreground">
            {query.data.source === 'application'
              ? 'Inherited from the application. '
              : ''}
            {query.data.source === 'endpoint' ? 'Endpoint override. ' : ''}
            Changes apply to new deliveries. The initial attempt is included.
          </p>
          <Label htmlFor={`${inputId}-enabled`}>
            <input
              id={`${inputId}-enabled`}
              name="enabled"
              type="checkbox"
              defaultChecked={query.data.policy.enabled}
              disabled={disabled || save.isPending}
            />
            Enable automatic retries
          </Label>
          {numericFields.map(([name, label]) => (
            <div className="space-y-1" key={name}>
              <Label htmlFor={`${inputId}-${name}`}>{label}</Label>
              <Input
                id={`${inputId}-${name}`}
                name={name}
                type="number"
                min={1}
                max={name === 'max_attempts' ? 10 : 86400}
                step={1}
                required
                defaultValue={query.data.policy[name]}
                disabled={disabled || save.isPending}
              />
            </div>
          ))}
          {(formError || save.error) && (
            <p role="alert" className="text-sm text-destructive">
              {formError || save.error?.message}
            </p>
          )}
          {save.isSuccess && (
            <p role="status" className="text-sm">
              Retry policy saved.
            </p>
          )}
          <div className="flex flex-wrap gap-2">
            <Button
              type="submit"
              size="sm"
              variant="outline"
              disabled={disabled || save.isPending}
            >
              {application ? 'Save retry policy' : 'Save endpoint override'}
            </Button>
            {query.data.source === 'endpoint' && (
              <Button
                type="button"
                size="sm"
                variant="outline"
                disabled={disabled || save.isPending}
                onClick={function restoreInheritance() {
                  setFormError('')
                  save.mutate(null)
                }}
              >
                Use application policy
              </Button>
            )}
          </div>
        </form>
      )}
    </section>
  )
}
