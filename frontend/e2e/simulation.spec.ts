import { expect, test } from '@playwright/test'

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
