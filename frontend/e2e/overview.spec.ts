import { expect, test } from '@playwright/test'

test('overview displays persisted metrics and clearly labels missing samples', async ({
  page,
}) => {
  await page.route('**/api/v3/delivery_metrics/endpoints*', (route) =>
    route.fulfill({ json: { data: [], meta: { next_cursor: null, limit: 25 } } }),
  )
  await page.route('**/api/v3/delivery_metrics', (route) =>
    route.fulfill({
      json: {
        data: {
          start_date: '2026-12-01',
          end_date: '2026-12-08',
          totals: {
            total_deliveries: 0,
            successful_deliveries: 0,
            failed_deliveries: 0,
            pending_retries: 0,
            success_rate_percent: null,
            average_response_time_ms: null,
            response_sample_count: 0,
          },
          daily: [],
          recent_events: [],
        },
      },
    }),
  )
  await page.goto('/')
  await expect(page.getByRole('heading', { name: 'Overview' })).toBeVisible()
  await expect(page.getByText('No deliveries in this period.')).toBeVisible()
  await expect(page.getByText('0 measured attempts')).toBeVisible()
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
