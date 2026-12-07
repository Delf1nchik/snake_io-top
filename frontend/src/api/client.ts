import type { FieldErrors } from '../types'

const API_URL = import.meta.env.VITE_API_URL ?? 'http://localhost:3000/api/v1'

export class ApiError extends Error {
  status: number
  fieldErrors?: FieldErrors

  constructor(message: string, status: number, fieldErrors?: FieldErrors) {
    super(message)
    this.status = status
    this.fieldErrors = fieldErrors
  }
}

type RequestOptions = {
  method?: string
  body?: unknown
  token?: string | null
}

export async function apiRequest<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const headers = new Headers({ Accept: 'application/json' })
  if (options.body !== undefined) headers.set('Content-Type', 'application/json')
  if (options.token) headers.set('Authorization', `Bearer ${options.token}`)

  let response: Response
  try {
    response = await fetch(`${API_URL}${path}`, {
      method: options.method ?? 'GET',
      headers,
      body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
    })
  } catch {
    throw new ApiError('Сервер недоступен. Запустите Rails на порту 3000.', 0)
  }

  if (response.status === 204) return undefined as T

  const data = (await response.json().catch(() => ({}))) as {
    error?: string
    errors?: FieldErrors
  }

  if (!response.ok) {
    const message = data.error ?? firstFieldError(data.errors) ?? 'Запрос не выполнен'
    throw new ApiError(message, response.status, data.errors)
  }

  return data as T
}

function firstFieldError(errors?: FieldErrors) {
  if (!errors) return undefined
  const first = Object.values(errors).find((messages) => messages.length > 0)
  return first?.[0]
}
