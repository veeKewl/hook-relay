/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_API_BASE_URL: string
  readonly VITE_WORKSPACE_TOKEN?: string
  readonly VITE_HOOKRELAY_MODE?: 'operator' | 'demo'
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
