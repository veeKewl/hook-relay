import { defineConfig, devices } from '@playwright/test'

export default defineConfig({
  testDir: './e2e',
  testMatch: 'public-demo.spec.ts',
  reporter: 'list',
  use: { baseURL: 'http://127.0.0.1:5189' },
  projects: [{ name: 'demo-chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: {
    command:
      'VITE_HOOKRELAY_MODE=demo ./node_modules/.bin/vite build && ./node_modules/.bin/vite preview --host 127.0.0.1 --port 5189 --strictPort',
    url: 'http://127.0.0.1:5189',
    reuseExistingServer: false,
  },
})
