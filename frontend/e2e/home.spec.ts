import { expect, test } from '@playwright/test'

test('home page renders without the backend running', async ({ page }) => {
  await page.goto('/')

  await expect(page.getByRole('heading', { name: /hookrelay/i })).toBeVisible()
  await expect(page.getByRole('button', { name: /test component setup/i })).toBeVisible()
})
