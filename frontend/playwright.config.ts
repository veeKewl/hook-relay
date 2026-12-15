import { defineConfig, devices } from '@playwright/test'

const isolatedPort = process.env.HOOKRELAY_E2E_PORT
const baseURL = isolatedPort
  ? `http://127.0.0.1:${isolatedPort}`
  : 'http://localhost:5173'

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  reporter: 'html',
  use: {
    baseURL,
    trace: 'on-first-retry',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: {
    command: isolatedPort
      ? `pnpm dev --host 127.0.0.1 --port ${isolatedPort} --strictPort`
      : 'pnpm dev',
    url: baseURL,
    reuseExistingServer: !isolatedPort && !process.env.CI,
  },
})
