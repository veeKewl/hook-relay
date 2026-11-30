import { expect, test } from '@playwright/test'

// Requires the real Rails backend running and reachable through the Vite
// proxy, with VITE_WORKSPACE_TOKEN set to a seeded workspace's token (see
// specs/001-application-management/quickstart.md). Unlike every other e2e
// spec in this project, this one is NOT backed by the mock engine.

function uniqueName(label: string) {
  return `${label} ${Date.now()}-${Math.floor(Math.random() * 10000)}`
}

test('register, search, view, edit, archive, and restore an application', async ({
  page,
}) => {
  const name = uniqueName('E2E App')

  await page.goto('/applications')

  // Register
  await page.getByRole('button', { name: /new application/i }).click()
  await page.getByLabel(/^name$/i).fill(name)
  await page.getByRole('button', { name: /create application/i }).click()
  await expect(page.getByText(`${name} registered.`)).toBeVisible()
  await expect(page.getByText(`${name} registered.`)).not.toBeVisible()

  // Search narrows the list
  await page.getByPlaceholder(/search by name/i).fill(name)
  const row = page.getByRole('row', { name: new RegExp(name) })
  await expect(row).toBeVisible()

  // View details
  await row.click()
  await expect(page.getByRole('dialog').getByText(name, { exact: false })).toBeVisible()

  // Edit
  await page.getByLabel(/^name$/i).fill(`${name} Updated`)
  await page.getByRole('button', { name: /save changes/i }).click()
  await expect(page.getByText(/application updated/i)).toBeVisible()

  // Archive
  await page.getByRole('button', { name: /archive application/i }).click()
  await expect(page.getByText(/application archived/i)).toBeVisible()

  // Restore
  await page.getByRole('button', { name: /restore application/i }).click()
  await expect(page.getByText(/application restored/i)).toBeVisible()
})
