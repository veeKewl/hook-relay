import { expect, test } from '@playwright/test'

test('overview dashboard renders without the backend running', async ({ page }) => {
  await page.goto('/')

  await expect(page.getByRole('heading', { name: 'Overview' })).toBeVisible()
  await expect(page.getByText('Delivery volume, last 14 days')).toBeVisible()
  await expect(page.getByRole('button', { name: /publish test event/i })).toBeVisible()
})

test('sidebar navigates to every primary section', async ({ page }) => {
  await page.goto('/')

  for (const label of [
    'Applications',
    'Endpoints',
    'Events',
    'Deliveries',
    'Failed deliveries',
    'API keys',
  ]) {
    await page.getByRole('link', { name: label, exact: true }).click()
    await expect(page.getByRole('heading', { name: label, exact: true })).toBeVisible()
  }
})
