const PREFIX = 'hookrelay:'

export function loadCollection<T>(key: string, fallback: T[]): T[] {
  try {
    const raw = localStorage.getItem(PREFIX + key)
    if (!raw) return fallback
    return JSON.parse(raw) as T[]
  } catch {
    return fallback
  }
}

export function saveCollection<T>(key: string, value: T[]): void {
  try {
    localStorage.setItem(PREFIX + key, JSON.stringify(value))
  } catch {
    // localStorage unavailable (private mode, quota) — state stays in memory only
  }
}

export function loadValue<T>(key: string, fallback: T): T {
  try {
    const raw = localStorage.getItem(PREFIX + key)
    if (!raw) return fallback
    return JSON.parse(raw) as T
  } catch {
    return fallback
  }
}

export function saveValue<T>(key: string, value: T): void {
  try {
    localStorage.setItem(PREFIX + key, JSON.stringify(value))
  } catch {
    // ignore
  }
}

export function clearAll(): void {
  for (const key of Object.keys(localStorage)) {
    if (key.startsWith(PREFIX)) localStorage.removeItem(key)
  }
}

/** Demo state is scoped to this tab; storage denial never prevents simulation. */
export function readDemoStorage(): unknown {
  try {
    return JSON.parse(sessionStorage.getItem('hookrelay:portfolio:v1') ?? 'null')
  } catch {
    return null
  }
}

export function writeDemoStorage(value: unknown): void {
  try {
    sessionStorage.setItem('hookrelay:portfolio:v1', JSON.stringify(value))
  } catch {
    /* The simulator retains its in-memory snapshot. */
  }
}
