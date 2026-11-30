export type ApplicationEnvironment = 'development' | 'staging' | 'production'
export type ApplicationStatus = 'active' | 'archived'

export interface Application {
  id: string
  name: string
  description: string | null
  environment: ApplicationEnvironment
  status: ApplicationStatus
  created_at: string
  updated_at: string
  archived_at: string | null
}

export interface ApiErrorShape {
  error: {
    code: string
    message: string
    details?: Record<string, string[]>
  }
}

export interface ListMeta {
  next_cursor: string | null
  limit: number
}

export interface ListResponse<T> {
  data: T[]
  meta: ListMeta
}

export interface ItemResponse<T> {
  data: T
  /** Present alongside `data` only for the archive/restore no-op cases (already_archived/already_active). */
  error?: { code: string; message: string }
}
