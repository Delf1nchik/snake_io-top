import type { Snapshot } from './motion.ts'
import type { MatchSummary } from '../types'

const gameApi = (import.meta.env?.VITE_API_URL ?? '/api/v1').replace(/\/v1\/?$/, '/v2/game')

export class InputController {
  angle?: number
  private mouse = false
  private space = false

  get boost() { return this.mouse || this.space }

  release() { this.mouse = this.space = false }

  constructor(canvas: HTMLCanvasElement, signal: AbortSignal) {
    canvas.addEventListener('pointermove', event => {
      if (event.pointerType === 'mouse' && (event.buttons & 1) === 0) this.mouse = false
      const bounds = canvas.getBoundingClientRect()
      const x = event.clientX - bounds.left - bounds.width / 2
      const y = event.clientY - bounds.top - bounds.height / 2
      if (Math.hypot(x, y) > 5) this.angle = Math.atan2(y, x)
    }, { signal })
    canvas.addEventListener('pointerdown', event => {
      if (event.pointerType === 'mouse' && event.button === 0) this.mouse = true
    }, { signal })
    window.addEventListener('pointerup', event => {
      if (event.button === 0) this.mouse = false
    }, { signal })
    window.addEventListener('pointercancel', () => { this.mouse = false }, { signal })
    window.addEventListener('keydown', event => {
      if (event.code !== 'Space' || event.target instanceof HTMLAnchorElement) return
      event.preventDefault()
      if (!event.repeat) this.space = true
    }, { signal })
    window.addEventListener('keyup', event => {
      if (event.code === 'Space') this.space = false
    }, { signal })
    const release = () => this.release()
    window.addEventListener('blur', release, { signal })
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) release()
    }, { signal })
  }
}

type Event = {
  snapshot?: string
  deflate?: string
  saved?: MatchSummary
  error?: string
}

type Handlers = {
  snapshot: (state: Snapshot) => void
  saved: (summary: MatchSummary) => void
  offline: () => void
  failed: (status: number) => void
}

async function decode(message: Event): Promise<Snapshot> {
  if (message.snapshot) return JSON.parse(message.snapshot)
  const bytes = Uint8Array.from(atob(message.deflate!), char => char.charCodeAt(0))
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate'))
  return new Response(stream).json()
}

export class GameTransport {
  private socket?: WebSocket
  private identifier = ''
  private token: string
  private signal: AbortSignal
  private handlers: Handlers
  private retry?: number
  private watchdog?: number
  private attempts = 0
  private confirmed = false
  private room = ''
  ready = false

  constructor(token: string, signal: AbortSignal, handlers: Handlers) {
    this.token = token
    this.signal = signal
    this.handlers = handlers
    signal.addEventListener('abort', () => this.close(), { once: true })
  }

  private post(path: string, leave = false) {
    const timeout = AbortSignal.timeout(4000)
    return fetch(gameApi + path, {
      method: 'POST', headers: { Authorization: 'Bearer ' + this.token },
      keepalive: leave, signal: leave ? timeout : AbortSignal.any([this.signal, timeout]),
    })
  }

  async start() {
    const response = await this.post('/start')
    if (!response.ok) throw response.status
    const session = await response.json()
    this.room = session.room_id
    this.identifier = JSON.stringify({ channel: 'GameV2Channel', room_id: this.room })
    this.connect()
    return { color: session.skin_color ?? '#a3e635', name: session.skin_name }
  }

  private connect() {
    if (this.signal.aborted || this.socket) return
    const url = new URL(import.meta.env?.VITE_CABLE_URL ?? '/cable', window.location.href)
    if (url.protocol === 'http:') url.protocol = 'ws:'
    if (url.protocol === 'https:') url.protocol = 'wss:'
    const ws = new WebSocket(url, ['actioncable-v1-json', 'bearer.' + this.token])
    this.socket = ws
    const identifier = this.identifier
    let lastTick = -1
    this.watch(8000)
    ws.onclose = () => this.reconnect()
    ws.onmessage = async event => {
      try {
        const envelope = JSON.parse(event.data)
        if (envelope.type === 'welcome') {
          ws.send(JSON.stringify({ command: 'subscribe', identifier }))
        } else if (envelope.type === 'disconnect') {
          if (envelope.reconnect === false) this.handlers.failed(401)
          else this.reconnect()
        } else if (envelope.identifier === identifier) {
          if (envelope.type === 'reject_subscription') return this.handlers.failed(404)
          if (envelope.type === 'confirm_subscription') {
            this.confirmed = true
            this.send({ action: 'sync' })
            return
          }
          const message: Event = envelope.message
          if (message.error) {
            if (message.error !== 'stale') this.handlers.failed(410)
          } else if (message.saved) {
            this.handlers.saved(message.saved)
          } else {
            const state = await decode(message)
            // Распаковка асинхронна. Ответ от прежнего сокета уже не актуален.
            if (this.socket !== ws || state.room_id !== this.room) return
            this.send({ action: 'ack', tick: state.tick })
            if (state.tick <= lastTick) return
            lastTick = state.tick
            this.attempts = 0
            this.ready = !state.death_reason
            this.watch(this.ready ? 2500 : 5000)
            this.handlers.snapshot(state)
          }
        }
      } catch {
        if (this.socket === ws) this.reconnect()
      }
    }
  }

  private watch(ms: number) {
    // Ping Cable не гарантирует, что подписка Redis ещё доставляет снимки.
    window.clearTimeout(this.watchdog)
    this.watchdog = window.setTimeout(() => this.reconnect(), ms)
  }

  private send(data: object) {
    if (!this.confirmed || this.socket?.readyState !== WebSocket.OPEN) return false
    this.socket.send(JSON.stringify({ command: 'message', identifier: this.identifier, data: JSON.stringify(data) }))
    return true
  }

  input(angle: number, sequence: number, boost: boolean) {
    if (!this.ready || this.socket?.bufferedAmount) return false
    return this.send({ action: 'input', angle, sequence, boost })
  }

  private reconnect() {
    this.close()
    if (this.signal.aborted) return
    this.handlers.offline()
    this.retry = window.setTimeout(() => this.connect(), Math.min(250 * 2 ** this.attempts++, 5000))
  }

  private close() {
    window.clearTimeout(this.watchdog)
    window.clearTimeout(this.retry)
    const ws = this.socket
    this.socket = undefined
    this.ready = false
    if (ws) {
      ws.onmessage = ws.onclose = null
      if (this.confirmed && ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ command: 'unsubscribe', identifier: this.identifier }))
      }
      ws.close()
    }
    this.confirmed = false
  }

  leave() {
    if (this.room) void this.post('/' + this.room + '/leave', true).catch(() => {})
    this.room = ''
  }
}
