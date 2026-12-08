import { apiRequest } from './client'
import { useAuthStore } from '../store/authStore'
import type { GameSession } from '../types'

export function startGame() {
  return apiRequest<GameSession>('/game/start', { method: 'POST', token: currentToken() })
}

export function fetchGameState() {
  return apiRequest<GameSession>('/game/state', { token: currentToken() })
}

export function sendGameInput(input: { angle: number; boost: boolean; sequence: number }) {
  return apiRequest<void>('/game/input', { method: 'POST', body: input, token: currentToken() })
}

function currentToken() {
  return useAuthStore.getState().token
}
