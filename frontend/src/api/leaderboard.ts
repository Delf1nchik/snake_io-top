import { apiRequest } from './client'

export type LeaderboardEntry = {
  id: number
  nickname: string
  level: number
  best_score: number
  total_kills: number
}

export function fetchLeaderboard(token: string) {
  return apiRequest<{ entries: LeaderboardEntry[] }>('/leaderboard', { token })
}

export function mergeLeaderboard(entries: LeaderboardEntry[], changes: Iterable<LeaderboardEntry>) {
  const players = new Map(entries.map(entry => [entry.id, entry]))
  for (const change of changes) {
    const old = players.get(change.id)
    // Уведомления от разных процессов могут прийти в обратном порядке.
    players.set(change.id, old ? {
      ...change,
      level: Math.max(old.level, change.level),
      best_score: Math.max(old.best_score, change.best_score),
      total_kills: Math.max(old.total_kills, change.total_kills),
    } : change)
  }
  return [...players.values()].sort((a, b) => b.best_score - a.best_score || a.id - b.id).slice(0, 20)
}

type CableMessage = {
  type?: string
  reconnect?: boolean
  identifier?: string
  message?: LeaderboardEntry
}

export function subscribeToLeaderboard(
  token: string,
  onEntry: (entry: LeaderboardEntry) => void,
  onConnected: () => void,
  onDisconnected: () => void,
) {
  const url = new URL(import.meta.env.VITE_CABLE_URL ?? '/cable', window.location.href)
  if (url.protocol === 'http:') url.protocol = 'ws:'
  if (url.protocol === 'https:') url.protocol = 'wss:'
  const identifier = JSON.stringify({ channel: 'LeaderboardChannel' })
  let stopped = false
  let retries = 0
  let socket: WebSocket | undefined
  let reconnectTimer: number | undefined
  let watchdog: number | undefined

  const connect = () => {
    const ws = new WebSocket(url, ['actioncable-v1-json', 'bearer.' + token])
    socket = ws
    // Action Cable периодически присылает ping. Тайм-аут также ловит
    // соединение, которое осталось открытым после потери сети.
    const touch = () => {
      window.clearTimeout(watchdog)
      watchdog = window.setTimeout(() => ws.close(), 12_000)
    }
    touch()
    ws.onmessage = event => {
      if (stopped) return

      const envelope: CableMessage = JSON.parse(event.data)
      touch()
      if (envelope.type === 'welcome') {
        ws.send(JSON.stringify({ command: 'subscribe', identifier }))
      } else if (envelope.type === 'disconnect' && envelope.reconnect === false) {
        stopped = true
        ws.close()
      } else if (envelope.identifier === identifier) {
        if (envelope.type === 'confirm_subscription') {
          retries = 0
          onConnected()
        } else if (envelope.type === 'reject_subscription') {
          stopped = true
          ws.close()
        } else if (envelope.message) {
          onEntry(envelope.message)
        }
      }
    }
    ws.onclose = () => {
      window.clearTimeout(watchdog)
      onDisconnected()
      if (!stopped) reconnectTimer = window.setTimeout(connect, Math.min(1000 * 2 ** retries++, 15_000))
    }
  }

  connect()
  return () => {
    stopped = true
    window.clearTimeout(reconnectTimer)
    window.clearTimeout(watchdog)
    if (socket) {
      socket.onclose = null
      socket.onmessage = null
      if (socket.readyState === WebSocket.OPEN) socket.send(JSON.stringify({ command: 'unsubscribe', identifier }))
      socket.close()
    }
  }
}
