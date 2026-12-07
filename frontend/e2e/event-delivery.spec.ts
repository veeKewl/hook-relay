import { expect, test } from '@playwright/test'

// Requires the full `docker compose --profile dev up` stack (backend,
// sidekiq, frontend, AND dev-webhook-receiver) running, with
// VITE_WORKSPACE_TOKEN set to a seeded workspace's token, RAILS_ENV=development
// for the backend (so the destination-safety allow-list for the receiver is
// honored), and at least one application already registered.
//
// This is the one spec in this feature that makes a real outbound HTTP
// call: Sidekiq, running in the compose stack, really delivers to the real
// local test receiver container (specs/003-event-ingestion-delivery
// research.md §10) — every other test in this project mocks outbound HTTP.

function uniqueName(label: string) {
  return `${label} ${Date.now()}-${Math.floor(Math.random() * 10000)}`
}

const RECEIVER_URL = 'http://localhost:4567'

test('publish → match → sign → deliver → verify, against the real local test receiver', async ({
  page,
  request,
}) => {
  const appName = uniqueName('E2E Delivery App')
  const endpointName = uniqueName('E2E Delivery Endpoint')

  // Reset the receiver's state so a stale previous run can't produce a
  // false pass, and let the next delivery succeed with a plain 200.
  await request.post(`${RECEIVER_URL}/_control/respond_with`, { data: { status: 200 } })

  // Register an application.
  await page.goto('/applications')
  await page.getByRole('button', { name: /new application/i }).click()
  await page.getByLabel(/^name$/i).fill(appName)
  await page.getByRole('button', { name: /create application/i }).click()
  await expect(page.getByText(`${appName} registered.`)).toBeVisible()

  // Register an endpoint pointed at the dev receiver, subscribed to order.created.
  // The destination-safety allow-list (FR-044) permits this exact address
  // only because the backend runs with RAILS_ENV=development.
  await page.goto('/endpoints')
  await page.getByRole('button', { name: /new endpoint/i }).click()
  await page.getByRole('combobox', { name: /application/i }).click()
  await page.getByRole('option', { name: appName }).click()
  const createSheet = page.getByRole('dialog').filter({ hasText: 'Register endpoint' })
  await page.getByLabel(/destination url/i).fill('http://dev-webhook-receiver:4567/')
  await page.getByLabel(/^name$/i).fill(endpointName)
  await createSheet.getByText('order.created', { exact: true }).click()
  await page.getByRole('button', { name: /register endpoint/i }).click()

  // Capture the one-time signing secret and hand it to the receiver, exactly
  // as a real external integrator would.
  const secretDialog = page.getByRole('dialog').filter({ hasText: 'Signing secret' })
  await expect(secretDialog).toBeVisible()
  const endpointSecret = await secretDialog.locator('code').innerText()
  expect(endpointSecret).toMatch(/^whsec_/)
  await secretDialog.getByRole('button', { name: /done/i }).click()

  await request.post(`${RECEIVER_URL}/_control/secret`, { data: { secret: endpointSecret } })

  // Create an application API key (not used directly in this UI-driven
  // flow — the dashboard publishes via its own workspace session — but
  // exercised here too since a real integration would authenticate with it).
  await page.goto('/api-keys')
  await page.getByRole('combobox').click()
  await page.getByRole('option', { name: appName }).click()
  await page.getByRole('button', { name: /new key/i }).click()
  await page.getByLabel(/label/i).fill('E2E key')
  await page.getByRole('button', { name: /^create key$/i }).click()
  const keyDialog = page.getByRole('dialog').filter({ hasText: 'Key created' })
  await expect(keyDialog).toBeVisible()
  await keyDialog.getByRole('button', { name: /done/i }).click()

  // Publish a real test event from the dashboard.
  await page.goto('/events')
  await page.getByRole('button', { name: /publish test event/i }).click()
  await page.getByRole('combobox', { name: /application/i }).click()
  await page.getByRole('option', { name: appName }).click()
  await page.getByRole('combobox', { name: /event type/i }).click()
  await page.getByRole('option', { name: 'order.created' }).click()
  await page.getByRole('button', { name: /^publish event$/i }).click()
  await expect(page.getByText(/event published/i)).toBeVisible()

  // The Deliveries page eventually shows it delivered.
  await page.goto('/deliveries')
  await expect(page.getByText('Delivered').first()).toBeVisible({ timeout: 15_000 })

  // The receiver itself confirms it received a signed, verified request.
  const lastResponse = await request.get(`${RECEIVER_URL}/_control/last`)
  const last = await lastResponse.json()
  expect(last.signature_valid).toBe(true)
  expect(JSON.parse(last.body).type).toBe('order.created')
})
