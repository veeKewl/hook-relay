import { test, expect } from '@playwright/test'

test('publishes an event and refreshes the recorded delivery outcome', async ({
  page,
}) => {
  const timestamp = '2026-12-07T00:00:00Z'
  const application = {
    id: 'test-app',
    name: 'Delivery test application',
    status: 'active',
    supported_event_types: ['task.completed'],
  }
  const event = {
    id: 'event-1',
    application_id: application.id,
    event_type: 'task.completed',
    payload: { task_id: 123 },
    idempotency_key: null,
    created_at: timestamp,
  }
  const enteredPayload =
    '{"nearby":[0.123456789012345678901,0.123456789012345678902],"large":9007199254740993}'
  const submittedBodies: (string | null)[] = []
  let published = false
  let deliveryReads = 0
  const summarizeEvent = () => ({
    ...event,
    deliveries: [
      { id: 'delivery-1', webhook_endpoint_id: 'endpoint-1', status: 'pending' },
    ],
  })
  const list = (data: unknown[]) => ({ data, meta: { next_cursor: null, limit: 25 } })

  await page.route('**/api/v1/applications**', async (route) => {
    if (route.request().method() === 'POST') {
      submittedBodies.push(route.request().postData())
      published = true
      await route.fulfill({ status: 202, json: { data: summarizeEvent() } })
    } else {
      await route.fulfill({ json: list([application]) })
    }
  })
  await page.route('**/api/v1/event_types', (route) =>
    route.fulfill({ json: { data: ['task.completed'] } }),
  )
  await page.route('**/api/v1/events**', (route) =>
    route.fulfill({ json: list(published ? [summarizeEvent()] : []) }),
  )
  await page.route('**/api/v2/deliveries**', async (route) => {
    const failed = ++deliveryReads > 1
    const delivery = {
      id: 'delivery-1',
      event_id: event.id,
      application_id: application.id,
      webhook_endpoint_id: 'endpoint-1',
      destination_origin: 'https://example.com',
      status: failed ? 'failed' : 'processing',
      created_at: timestamp,
      updated_at: timestamp,
      attempts: [
        {
          id: 'attempt-1',
          destination_origin: 'https://example.com',
          attempt_number: 1,
          outcome: failed ? 'failed' : null,
          http_status: failed ? 503 : null,
          duration_ms: failed ? 18 : null,
          error_category: failed ? 'http_error' : null,
          started_at: timestamp,
          request_started_at: timestamp,
          completed_at: failed ? timestamp : null,
        },
      ],
    }
    await route.fulfill({
      json: route.request().url().includes('/deliveries/')
        ? { data: delivery }
        : list([delivery]),
    })
  })

  await page.goto('/events')
  await page.getByRole('button', { name: /publish test event/i }).click()
  await page.getByRole('combobox', { name: 'Event type' }).click()
  await page.getByRole('option', { name: 'task.completed' }).click()
  await page.getByLabel('Payload (JSON)').fill(enteredPayload)
  await page.getByRole('button', { name: 'Publish event', exact: true }).click()
  await expect(page.getByText(/event accepted/i)).toBeVisible()
  expect(submittedBodies).toEqual([
    '{"type":"task.completed","data":' + enteredPayload + '}',
  ])

  await page.goto('/deliveries')
  await expect(page.getByText('Processing', { exact: true })).toBeVisible()
  await expect(page.getByText('Failed', { exact: true })).toBeVisible({ timeout: 5000 })
  await page.getByText('https://example.com', { exact: true }).click()
  await expect(page.getByText('503', { exact: true })).toBeVisible()
  await expect(page.getByText('Destination returned an error response')).toBeVisible()
})
