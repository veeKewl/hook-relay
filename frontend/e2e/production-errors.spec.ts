import { expect, test } from '@playwright/test'

test('private sign-in recovers from an unavailable API on a small screen', async ({
  page,
  baseURL,
}) => {
  test.skip(
    !process.env.HOOKRELAY_TEST_OPERATOR_UI,
    'Requires an isolated operator build',
  )
  await page.setViewportSize({ width: 390, height: 844 })
  let unavailable = true
  await page.route('**/api/v1/operator/session', async function respondToSession(route) {
    await route.fulfill({ status: unavailable ? 503 : 401, body: '{}' })
  })
  await page.goto(baseURL ?? '/')
  await expect(page.getByRole('alert')).toHaveText('The sign-in service is unavailable.')
  unavailable = false
  await page.keyboard.press('Tab')
  await expect(page.getByRole('button', { name: 'Try again' })).toBeFocused()
  await page.keyboard.press('Enter')
  await expect(page.getByRole('heading', { name: 'Sign in to HookRelay' })).toBeVisible()
  expect(
    await page.evaluate(() => document.documentElement.scrollWidth),
  ).toBeLessThanOrEqual(390)
})
