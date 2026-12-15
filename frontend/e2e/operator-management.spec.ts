import { expect, test } from '@playwright/test'

test('private session UI signs in and returns to sign-in on expiration', async ({
  page,
  baseURL,
}) => {
  test.skip(
    !process.env.HOOKRELAY_TEST_OPERATOR_UI,
    'Requires an isolated operator build',
  )
  let signedIn = false
  let managementReads = 0
  await page.route(
    (url) => url.pathname.startsWith('/api/'),
    async function renderFixture(route) {
      const request = route.request()
      const path = new URL(request.url()).pathname
      if (path === '/api/v1/operator/csrf') {
        return route.fulfill({ json: { data: { csrf_token: 'fixture-only' } } })
      }
      if (path === '/api/v1/operator/session') {
        if (request.method() === 'POST') signedIn = true
        if (!signedIn) return route.fulfill({ status: 401, body: '{}' })
        return route.fulfill({
          json: {
            data: {
              operator: {
                id: 'one',
                email: 'operator@example.test',
                operations_maintainer: false,
              },
              workspaces: [{ id: 'workspace', name: 'Rehearsal' }],
              selected_workspace_id: 'workspace',
            },
          },
        })
      }
      managementReads++
      return route.fulfill({ status: 401, body: '{}' })
    },
  )
  await page.goto(baseURL ?? '/')
  await page.getByLabel('Email').fill('operator@example.test')
  await page.getByLabel('Password').fill('fixture-only')
  await page.getByRole('button', { name: 'Sign in' }).click()
  await expect.poll(() => managementReads).toBeGreaterThan(0)
  await expect(page.getByRole('heading', { name: 'Sign in to HookRelay' })).toBeVisible()
  expect(signedIn).toBe(true)
})

test('workspace switch and sign-out clear the previous application list', async ({
  page,
  baseURL,
}) => {
  test.skip(
    !process.env.HOOKRELAY_TEST_OPERATOR_UI,
    'Requires an isolated operator build',
  )
  let selected = 'one'
  let signedIn = true
  const workspaces = [
    { id: 'one', name: 'One' },
    { id: 'two', name: 'Two' },
  ]
  await page.route(
    (url) => url.pathname.startsWith('/api/'),
    async function respond(route) {
      const request = route.request()
      const path = new URL(request.url()).pathname
      if (path === '/api/v1/operator/csrf') {
        return route.fulfill({ json: { data: { csrf_token: 'fixture-only' } } })
      }
      if (path.endsWith('/session') && request.method() === 'DELETE') {
        signedIn = false
        return route.fulfill({ status: 204 })
      }
      if (!signedIn) return route.fulfill({ status: 401, body: '{}' })
      if (path.endsWith('/workspace')) selected = request.postDataJSON().workspace_id
      if (path.includes('/operator/session')) {
        return route.fulfill({
          json: {
            data: {
              operator: {
                id: 'operator',
                email: 'operator@example.test',
                operations_maintainer: false,
              },
              workspaces,
              selected_workspace_id: selected,
            },
          },
        })
      }
      const application = {
        id: selected,
        name: selected === 'one' ? 'Workspace One app' : 'Workspace Two app',
        description: null,
        environment: 'production',
        status: 'active',
        created_at: '2026-01-01T00:00:00Z',
        updated_at: '2026-01-01T00:00:00Z',
        supported_event_types: null,
      }
      return route.fulfill({
        json: {
          data: path === '/api/v1/applications' ? [application] : [],
          meta: { next_cursor: null, has_more: false },
        },
      })
    },
  )
  await page.goto(new URL('/applications', baseURL).toString())
  await expect(page.getByText('Workspace One app', { exact: true })).toBeVisible()
  await page.getByLabel('Workspace').selectOption('two')
  await expect(page.getByText('Workspace Two app', { exact: true })).toBeVisible()
  await expect(page.getByText('Workspace One app', { exact: true })).toHaveCount(0)
  await page.getByRole('button', { name: 'Sign out' }).click()
  await expect(page.getByRole('heading', { name: 'Sign in to HookRelay' })).toBeVisible()
  await expect(page.getByText('Workspace Two app', { exact: true })).toHaveCount(0)
})
