import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import path from 'node:path'

// `process.env` alone does not see .env files here — Vite only exposes those
// to client code (`import.meta.env`), not to this config file. The dev
// proxy target is the same across modes, so a fixed mode is fine here.
const env = loadEnv(process.env.NODE_ENV ?? 'development', process.cwd(), '')

const demo = (process.env.VITE_HOOKRELAY_MODE ?? env.VITE_HOOKRELAY_MODE) === 'demo'

export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
    demo && {
      name: 'demo-content-security-policy',
      apply: 'build',
      transformIndexHtml() {
        return [
          {
            tag: 'meta',
            attrs: {
              'http-equiv': 'Content-Security-Policy',
              content:
                "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; connect-src 'none'; base-uri 'none'; form-action 'none'",
            },
            injectTo: 'head-prepend',
          },
        ]
      },
    },
  ],
  resolve: {
    alias: {
      '@runtime-app': path.resolve(
        __dirname,
        demo ? './src/demo-app.tsx' : './src/app.tsx',
      ),
      '@': path.resolve(__dirname, './src'),
    },
  },
  server: {
    port: 5173,
    proxy: demo
      ? undefined
      : {
          // Match API routes without intercepting client routes such as "/api-keys".
          '^/api/.*': {
            target: env.VITE_API_PROXY_TARGET || 'http://localhost:3000',
            changeOrigin: true,
          },
        },
  },
})
