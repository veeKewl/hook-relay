import { expect, test } from '@playwright/test'

test('confirms a replay of a persisted failed delivery', async ({ page }) => {
  const timestamp = '2026-12-08T00:00:00Z'
  function list(data: unknown[]) {
    return { data, meta: { next_cursor: null, limit: 25 } }
  }
  const failure = {
    id: 'delivery-1',
    application_id: 'app-1',
    event_id: 'evt-1',
    event_type: 'task.completed',
    webhook_endpoint_id: 'ep-1',
    endpoint_name: 'Receiver',
    destination_origin: 'https://example.com',
    attempts_count: 1,
    status: 'failed',
    created_at: timestamp,
    updated_at: timestamp,
    next_retry_at: null,
    last_terminal_failed_at: timestamp,
    last_failure_reason: {
      code: 'permanent_failure',
      message: 'The receiver refused this delivery.',
    },
    replay_eligibility: { eligible: true, reason: null },
    latest_replay: null,
  }
  const receipt = {
    id: 'receipt-1',
    delivery_id: failure.id,
    admission_status: 'accepted',
    result_at: timestamp,
    refusal_reason: null,
  }
  const attempt = {
    id: 'attempt-1',
    destination_origin: failure.destination_origin,
    attempt_number: 1,
    origin: 'initial',
    interruption_recovery: false,
    replay_item_id: null,
    status: 'failed',
    http_status: 400,
    duration_ms: 18,
    error_category: 'http_error',
    error_detail: 'The receiver returned an HTTP error.',
    started_at: timestamp,
    request_started_at: timestamp,
    completed_at: timestamp,
    scheduled_retry_at: null,
  }
  let confirmed = false
  await page.route('**/api/v3/failed_deliveries*', (route) =>
    route.fulfill({ json: list(confirmed ? [] : [failure]) }),
  )
  await page.route('**/api/v3/deliveries/delivery-1', (route) =>
    route.fulfill({
      json: {
        data: confirmed
          ? {
              ...failure,
              status: 'delivered',
              attempts_count: 2,
              replay_eligibility: { eligible: false, reason: null },
              latest_replay: { ...receipt, execution_status: 'delivered' },
            }
          : failure,
      },
    }),
  )
  await page.route('**/api/v3/deliveries/delivery-1/attempts*', (route) =>
    route.fulfill({
      json: list(
        confirmed
          ? [
              attempt,
              {
                ...attempt,
                id: 'attempt-2',
                attempt_number: 2,
                origin: 'manual_replay',
                replay_item_id: receipt.id,
                status: 'delivered',
                http_status: 200,
                error_category: null,
                error_detail: null,
              },
            ]
          : [attempt],
      ),
    }),
  )
  await page.route('**/api/v3/delivery_replays/preview', (route) =>
    route.fulfill({
      json: {
        data: {
          confirmation_id: 'confirm-1',
          confirmation_token: 'preview-proof',
          items: [
            {
              delivery_id: failure.id,
              application_id: failure.application_id,
              event_id: failure.event_id,
              event_type: failure.event_type,
              webhook_endpoint_id: failure.webhook_endpoint_id,
              endpoint_name: failure.endpoint_name,
              original_origin: failure.destination_origin,
              target_origin: failure.destination_origin,
              destination_changed: false,
              eligibility: failure.replay_eligibility,
            },
          ],
        },
      },
    }),
  )
  await page.route('**/api/v3/delivery_replays', (route) => {
    confirmed = true
    return route.fulfill({
      status: 202,
      json: {
        data: {
          confirmation_id: 'confirm-1',
          items: [
            {
              id: 'receipt-1',
              delivery_id: 'delivery-1',
              admission_status: 'accepted',
              result_at: timestamp,
              refusal_reason: null,
            },
          ],
        },
      },
    })
  })

  await page.goto('/failed-deliveries')
  await page.getByRole('button', { name: 'Inspect' }).click()
  await expect(page.getByText('Attempt 1')).toBeVisible()
  await page.getByRole('button', { name: 'Replay delivery' }).click()
  await page.getByRole('button', { name: 'Review selected deliveries' }).click()
  expect(confirmed).toBe(false)
  await page.getByRole('button', { name: 'Confirm replay' }).click()
  await expect(page.getByText(/replay queued/i)).toBeVisible()
  expect(confirmed).toBe(true)
  await page.getByRole('button', { name: 'Done', exact: true }).click()
  await expect(page.getByText('Replay delivered', { exact: true })).toBeVisible()
  await expect(page.getByText('Attempt 1')).toBeVisible()
  await expect(page.getByText('Attempt 2')).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(page.getByText('No matching failed deliveries')).toBeVisible()
})
