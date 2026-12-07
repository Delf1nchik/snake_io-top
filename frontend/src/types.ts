export type User = {
  id: number
  email: string
  nickname: string
  xp: number
  coins: number
}

export type SessionResponse = {
  token: string
  user: User
}

export type FieldErrors = Record<string, string[]>
