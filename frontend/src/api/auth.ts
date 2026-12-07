import { apiRequest } from './client'
import type { ProfileResponse, SessionResponse } from '../types'

export type RegisterInput = {
  email: string
  nickname: string
  password: string
  password_confirmation: string
}

export type LoginInput = {
  email: string
  password: string
}

export function register(input: RegisterInput) {
  return apiRequest<SessionResponse>('/auth/register', { method: 'POST', body: input })
}

export function login(input: LoginInput) {
  return apiRequest<SessionResponse>('/auth/login', { method: 'POST', body: input })
}

export function logout(token: string) {
  return apiRequest<void>('/auth/logout', { method: 'DELETE', token })
}

export function fetchProfile(token: string) {
  return apiRequest<ProfileResponse>('/profile', { token })
}
