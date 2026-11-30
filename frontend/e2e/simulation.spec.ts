import { expect, test } from '@playwright/test'

test('publishing a test event dispatches a delivery', async ({ page }) => {
  await page.goto('/events')

  await page.getByRole('button', { name: /publish test event/i }).click()
  await expect(page.getByRole('heading', { name: 'Publish test event' })).toBeVisible()

  await page.getByRole('button', { name: 'Publish event' }).click()

  await expect(page.getByText(/event published/i)).toBeVisible()
})

test('a failed delivery can be inspected and replayed', async ({ page }) => {
  await page.goto('/failed-deliveries')

  await expect(page.getByRole('heading', { name: 'Failed deliveries' })).toBeVisible()
  const firstRow = page.locator('tbody tr').first()
  await expect(firstRow).toBeVisible()

  await firstRow.getByRole('button', { name: 'Replay' }).click()
  await expect(page.getByText(/replay dispatched/i)).toBeVisible()

  await firstRow.click()
  await expect(page.getByText(/attempt 1/i)).toBeVisible()
  await expect(page.getByRole('button', { name: /replay delivery/i })).toBeVisible()
})
