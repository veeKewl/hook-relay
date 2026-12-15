import { defineConfig, devices } from '@playwright/test'

const base = process.env.HOOKRELAY_DEMO_PAGES === '1' ? '/hook-relay/' : '/'
const url = `http://127.0.0.1:5189${base}`

export default defineConfig({
  testDir: './e2e',
  testMatch: 'public-demo.spec.ts',
  reporter: 'list',
  use: { baseURL: url },
  projects: [{ name: 'demo-chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: {
    command:
      `VITE_HOOKRELAY_MODE=demo ./node_modules/.bin/vite build --base ${base} && ` +
      `./node_modules/.bin/vite preview --base ${base} --host 127.0.0.1 --port 5189 --strictPort`,
    url,
    reuseExistingServer: false,
  },
})
