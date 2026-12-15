import { expect, test, type Page } from '@playwright/test'

function recordNonAssetRequests(page: Page) {
  const home = new URL(page.url())
  const requests: string[] = []
  page.on('request', function recordRequest(request) {
    const url = new URL(request.url())
    if (url.origin !== home.origin || !url.pathname.startsWith(`${home.pathname}assets/`))
      requests.push(request.url())
  })
  return requests
}

test.beforeEach(async function requireDemoArtifact({ page }, testInfo) {
  test.skip(testInfo.project.name !== 'demo-chromium', 'Use playwright.demo.config.ts')
  await page.setViewportSize({ width: 1280, height: 900 })
})

test('synthetic retries, replay, deep links and context isolation make no live requests', async ({
  page,
  browser,
  baseURL,
}) => {
  const other = await browser.newContext({ baseURL })
  const second = await other.newPage()
  await Promise.all([page.goto('./'), second.goto('./')])
  const requests = recordNonAssetRequests(page)
  await expect(
    page.locator('meta[http-equiv="Content-Security-Policy"]'),
  ).toHaveAttribute('content', /connect-src 'none'/)
  await expect(page.getByText('HookRelay · Simulation')).toBeVisible()
  if (process.env.HOOKRELAY_DEMO_SCREENSHOTS === '1') {
    await page.screenshot({ path: '../docs/screenshots/dashboard.png', fullPage: true })
  }
  await page.getByLabel('Simulated response').selectOption('transient')
  await page.getByRole('button', { name: 'Publish fixture event' }).click()
  await expect(
    page.getByText('Attempt history: #1 HTTP 503 → #2 HTTP 503 → #3 HTTP 200'),
  ).toBeVisible()
  await page.getByLabel('Simulated response').selectOption('exhausted')
  await page.getByRole('button', { name: 'Publish fixture event' }).click()
  await expect(
    page.getByText('Attempt history: #1 HTTP 500 → #2 HTTP 500 → #3 HTTP 500', {
      exact: true,
    }),
  ).toBeVisible()
  await page.getByRole('button', { name: 'Replay simulated delivery' }).click()
  await page.getByRole('button', { name: 'Confirm replay' }).click()
  await expect(
    page.getByText(
      'Attempt history: #1 HTTP 500 → #2 HTTP 500 → #3 HTTP 500 → #4 HTTP 200',
    ),
  ).toBeVisible()
  await expect(
    second.getByRole('link', { name: 'delivery-demo-1', exact: true }),
  ).toHaveCount(0)
  await page.getByRole('link', { name: 'delivery-demo-2', exact: true }).click()
  await expect(page.getByRole('heading', { name: 'Synthetic request' })).toBeVisible()
  if (process.env.HOOKRELAY_DEMO_SCREENSHOTS === '1') {
    await page.screenshot({
      path: '../docs/screenshots/delivery-detail.png',
      fullPage: true,
    })
  }
  expect(requests).toEqual([])
  if (process.env.HOOKRELAY_DEMO_PAGES === '1') {
    expect(new URL(page.url()).pathname).toBe('/hook-relay/')
    expect(new URL(page.url()).hash).toBe('#/deliveries/delivery-demo-2')
  }
  await page.reload()
  await expect(page.getByRole('heading', { name: 'Synthetic request' })).toBeVisible()
  const detailUrl = new URL(page.url())
  const route = '/deliveries/unknown'
  if (detailUrl.hash) detailUrl.hash = route
  else detailUrl.pathname = route
  await page.goto(detailUrl.href)
  await expect(page.getByRole('link', { name: 'Back to demo deliveries' })).toBeVisible()
  await other.close()
})

test('storage denial and reset during pending work stay local', async ({ page }) => {
  await page.addInitScript(() => {
    Storage.prototype.getItem = () => {
      throw new Error('Storage disabled')
    }
    Storage.prototype.setItem = () => {
      throw new Error('Storage disabled')
    }
  })
  await page.goto('./')
  const requests = recordNonAssetRequests(page)
  await page.getByLabel('Simulated response').selectOption('transient')
  await page.getByRole('button', { name: 'Publish fixture event' }).click()
  await page.getByRole('button', { name: 'Reset demo' }).click()
  await page.waitForTimeout(1200)
  await expect(
    page.getByRole('link', { name: 'delivery-demo-1', exact: true }),
  ).toHaveCount(0)
  await expect(page.getByText('Session usage: 0/20 fixture events')).toBeVisible()
  expect(requests).toEqual([])
})

test('fixture views stay keyboard accessible on a small screen', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto('./')
  await page.keyboard.press('Tab')
  await expect(page.getByRole('link', { name: 'Overview' })).toBeFocused()
  await page.keyboard.press('Tab')
  await expect(page.getByRole('link', { name: 'Applications' })).toBeFocused()
  await page.keyboard.press('Enter')
  await expect(
    page.getByRole('heading', { name: 'Synthetic applications' }),
  ).toBeVisible()
  await expect(page.getByText('Atlas Ops', { exact: true })).toBeVisible()
  await page.getByRole('link', { name: 'Subscriptions' }).click()
  await expect(
    page.getByRole('heading', { name: 'Synthetic subscriptions' }),
  ).toBeVisible()
  await expect(
    page
      .getByRole('listitem')
      .getByText('· order.created → Order receiver', { exact: true }),
  ).toBeVisible()
  expect(
    await page.evaluate(() => document.documentElement.scrollWidth),
  ).toBeLessThanOrEqual(390)
})
