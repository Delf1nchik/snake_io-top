import { create } from 'zustand'
import type { User } from '../types'

const TOKEN_KEY = 'snake_io_token'

type AuthState = {
  token: string | null
  user: User | null
  ready: boolean
  setSession: (token: string, user: User) => void
  setUser: (user: User) => void
  clear: () => void
}

export const useAuthStore = create<AuthState>((set) => ({
  token: localStorage.getItem(TOKEN_KEY),
  user: null,
  ready: localStorage.getItem(TOKEN_KEY) === null,
  setSession: (token, user) => {
    localStorage.setItem(TOKEN_KEY, token)
    set({ token, user, ready: true })
  },
  setUser: (user) => set({ user, ready: true }),
  clear: () => {
    localStorage.removeItem(TOKEN_KEY)
    set({ token: null, user: null, ready: true })
  },
}))
