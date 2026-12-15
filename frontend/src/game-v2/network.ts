import type { Snapshot } from './motion.ts'
import type { MatchSummary } from '../types'

const gameApi = (import.meta.env?.VITE_API_URL ?? '/api/v1').replace(/\/v1\/?$/, '/v2/game')

export async function waitForMatchResult(room: string, token: string): Promise<MatchSummary> {
  for (let attempt = 0; ; attempt++) {
    try {
      const response = await fetch(gameApi + '/' + room + '/result', {
        headers: { Authorization: 'Bearer ' + token },
        cache: 'no-store',
        signal: AbortSignal.timeout(2500),
      })
      if (response.status === 200) return await response.json()
      throw response.status
    } catch (error) {
      if (attempt === 30 || !(error === 202 || Number(error) >= 500 || error instanceof Error)) throw error
      await new Promise(resolve => setTimeout(resolve, 1000))
    }
  }
}

export class InputController {
  angle?: number
  private mouse = false
  private space = false

  get boost() { return this.mouse || this.space }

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
    const release = () => { this.mouse = this.space = false }
    window.addEventListener('blur', release, { signal })
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) release()
    }, { signal })
  }
}

export class HttpTransport {
  private headers: Headers
  private signal: AbortSignal
  room = ''

  constructor(token: string, signal: AbortSignal) {
    this.signal = signal
    this.headers = new Headers({ Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' })
  }

  private async request(path: string, body?: object) {
    const response = await fetch(gameApi + path, {
      method: body ? 'POST' : 'GET', headers: this.headers,
      body: body && JSON.stringify(body), cache: 'no-store',
      signal: AbortSignal.any([this.signal, AbortSignal.timeout(2500)]),
    })
    if (!response.ok) throw response.status
    if (response.status !== 204) return response.json()
  }

  async start() {
    const session = await this.request('/start', {})
    this.room = session.room_id
    return { color: session.skin_color ?? '#a3e635', name: session.skin_name }
  }

  state(tick: number): Promise<Snapshot | undefined> {
    return this.request('/' + this.room + '/state?after_tick=' + tick)
  }

  input(angle: number, sequence: number, boost: boolean) {
    return this.request('/' + this.room + '/input', { angle, sequence, boost })
  }

  leave() {
    if (!this.room) return
    void fetch(gameApi + '/' + this.room + '/leave', {
      method: 'POST', headers: this.headers, keepalive: true, signal: AbortSignal.timeout(2500),
    }).catch(() => {})
  }
}
