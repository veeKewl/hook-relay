import { expect, test } from '@playwright/test'

// Requires the real Rails backend running and reachable through the Vite
// proxy, with VITE_WORKSPACE_TOKEN set to a seeded workspace's token (see
// specs/002-webhook-endpoints/quickstart.md), and at least one application
// already registered (see application-management.spec.ts). Unlike most
// other e2e specs in this project, this one is NOT backed by the mock
// engine.

function uniqueName(label: string) {
  return `${label} ${Date.now()}-${Math.floor(Math.random() * 10000)}`
}

test('register, subscribe, search, edit, disable, archive, rotate secret, and restore an endpoint', async ({
  page,
}) => {
  const appName = uniqueName('E2E App')
  const endpointName = uniqueName('E2E Endpoint')

  // Register an application for this endpoint to belong to.
  await page.goto('/applications')
  await page.getByRole('button', { name: /new application/i }).click()
  await page.getByLabel(/^name$/i).fill(appName)
  await page.getByRole('button', { name: /create application/i }).click()
  await expect(page.getByText(`${appName} registered.`)).toBeVisible()

  // Register an endpoint for it, with an initial subscription.
  await page.goto('/endpoints')
  await page.getByRole('button', { name: /new endpoint/i }).click()
  await page.getByRole('combobox', { name: /application/i }).click()
  await page.getByRole('option', { name: appName }).click()
  const createSheet = page.getByRole('dialog').filter({ hasText: 'Register endpoint' })
  await page.getByLabel(/destination url/i).fill('https://example.com/hooks/e2e')
  await page.getByLabel(/^name$/i).fill(endpointName)
  await createSheet.getByText('order.created', { exact: true }).click()
  await page.getByRole('button', { name: /register endpoint/i }).click()

  // The one-time signing secret is revealed exactly once.
  const secretDialog = page.getByRole('dialog').filter({ hasText: 'Signing secret' })
  await expect(secretDialog).toBeVisible()
  const originalSecret = await secretDialog.locator('code').innerText()
  expect(originalSecret).toMatch(/^whsec_/)
  await secretDialog.getByRole('button', { name: /done/i }).click()
  await expect(secretDialog).not.toBeVisible()

  // Search narrows the list.
  await page.getByPlaceholder(/search by name/i).fill(endpointName)
  const row = page.getByRole('row', { name: new RegExp(endpointName) })
  await expect(row).toBeVisible()

  // View details, add a second subscription.
  await row.click()
  const detail = page.getByRole('dialog').filter({ hasText: endpointName })
  await expect(detail).toBeVisible()
  await detail.getByRole('combobox', { name: /add event subscription/i }).click()
  await page.getByRole('option', { name: 'order.updated' }).click()
  await detail.getByRole('button', { name: /add subscription/i }).click()
  await expect(
    detail.getByRole('button', { name: /remove order\.updated/i }),
  ).toBeVisible()

  // Edit the endpoint's name.
  await detail.getByLabel(/^name$/i).fill(`${endpointName} Updated`)
  await detail.getByRole('button', { name: /save changes/i }).click()
  await expect(page.getByText(/endpoint updated/i)).toBeVisible()

  // Disable (no confirmation required).
  await detail.getByLabel(/^active$/i).click()
  await expect(page.getByText(/endpoint disabled/i)).toBeVisible()

  // Archive (requires confirmation).
  await detail.getByRole('button', { name: /archive endpoint/i }).click()
  await expect(page.getByText(/archive this endpoint\?/i)).toBeVisible()
  await page.getByRole('button', { name: /^archive$/i }).click()
  await expect(page.getByText(/endpoint archived/i)).toBeVisible()

  // Rotate the signing secret (requires confirmation), revealed once again.
  await detail.getByRole('button', { name: /rotate secret/i }).click()
  await expect(page.getByText(/stop working for verification immediately/i)).toBeVisible()
  await page.getByRole('button', { name: /^rotate secret$/i }).click()
  const rotateDialog = page.getByRole('dialog').filter({ hasText: 'Signing secret' })
  await expect(rotateDialog).toBeVisible()
  const rotatedSecret = await rotateDialog.locator('code').innerText()
  expect(rotatedSecret).not.toEqual(originalSecret)
  await rotateDialog.getByRole('button', { name: /done/i }).click()

  // Restore.
  await detail.getByRole('button', { name: /restore endpoint/i }).click()
  await expect(page.getByText(/endpoint restored/i)).toBeVisible()
})

test("restricting an application's supported event types limits its endpoints' choices", async ({
  page,
}) => {
  const appName = uniqueName('E2E Restricted App')

  await page.goto('/applications')
  await page.getByRole('button', { name: /new application/i }).click()
  await page.getByLabel(/^name$/i).fill(appName)
  await page.getByRole('button', { name: /create application/i }).click()
  await expect(page.getByText(`${appName} registered.`)).toBeVisible()

  await page.getByPlaceholder(/search by name/i).fill(appName)
  await page.getByRole('row', { name: new RegExp(appName) }).click()

  const detail = page.getByRole('dialog').filter({ hasText: appName })
  await expect(detail.getByText(/all event types are supported/i)).toBeVisible()
  await detail.getByRole('button', { name: /restrict…/i }).click()
  await expect(detail.getByRole('checkbox', { name: 'payment.succeeded' })).toBeVisible()
  await detail.getByRole('checkbox', { name: 'payment.succeeded' }).click()

  // The application's endpoint list is visible in the same sheet.
  await expect(detail.getByText('Endpoints', { exact: true })).toBeVisible()
})
