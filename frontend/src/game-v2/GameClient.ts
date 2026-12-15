import { PlayerPrediction, RenderClock, SnapshotBuffer } from './motion.ts'
import type { Snapshot } from './motion.ts'
import { HttpTransport, InputController } from './network.ts'
import { CanvasRenderer } from './CanvasRenderer.ts'

export class GameClient {
  private lifetime = new AbortController()
  private network: HttpTransport
  private input: InputController
  private renderer: CanvasRenderer
  private buffer = new SnapshotBuffer()
  private player = new PlayerPrediction()
  private clock = new RenderClock()
  private frame = 0
  private timers = new Set<number>()
  private status: HTMLElement
  private debug: HTMLElement | null
  private received = 0
  private rtt = 0
  private lastTick = 0
  private lastReport = 0
  private lastFrame = 0
  private frames: number[] = []
  private peakCorrection = 0
  private sequence = 0
  private sentAngle?: number
  private sentBoost = false
  private sentAt = 0
  private hud: HTMLElement
  private finished: (snapshot: Snapshot) => void
  private inputEnded = false
  private nextRanking = 0
  private rank: (state: Snapshot) => void
  private left = false

  constructor(canvas: HTMLCanvasElement, token: string, status: HTMLElement, debug: HTMLElement | null,
    hud: HTMLElement, rank: (state: Snapshot) => void, finished: (snapshot: Snapshot) => void) {
    this.rank = rank
    this.status = status
    this.debug = debug
    this.hud = hud
    status.textContent = 'Подключение…'
    hud.textContent = ''
    if (debug) debug.textContent = ''
    this.finished = finished
    this.network = new HttpTransport(token, this.lifetime.signal)
    this.input = new InputController(canvas, this.lifetime.signal)
    this.renderer = new CanvasRenderer(canvas)
    window.addEventListener('pagehide', () => this.stop(), { signal: this.lifetime.signal })
  }

  start() {
    this.loop(async () => {
      if (!this.network.room) this.renderer.skin = await this.network.start()
      const start = performance.now()
      const state = await this.network.state(this.buffer.latest?.tick ?? 0)
      const now = performance.now()
      this.rtt = now - start
      if (state && state.room_id === this.network.room && this.buffer.push(state, now)) {
        this.received++
        if (now >= this.nextRanking || state.death_reason) {
          this.rank(state)
          this.nextRanking = now + 300
        }
        this.sequence = Math.max(this.sequence, state.ack_sequence)
        const label = `Масса ${state.snake.mass.toFixed(1)}   ·   Счёт ${state.score}   ·   Ускорение ${state.snake.boosting ? 'вкл.' : 'выкл.'}`
        if (this.hud.textContent !== label) this.hud.textContent = label
      }
      this.status.textContent = this.buffer.latest ? '' : 'Ожидание снимка…'
    }, 35)
    this.loop(async () => {
      const state = this.buffer.latest
      if (!state || this.inputEnded || state.death_reason) return
      const boost = this.input.boost
      const angle = this.input.angle ?? this.sentAngle ?? state.snake.angle
      const now = performance.now()
      if (angle === this.sentAngle && boost === this.sentBoost && (!boost || now - this.sentAt < 100)) return
      const sequence = ++this.sequence
      this.player.sent(sequence)
      try {
        await this.network.input(angle, sequence, boost)
      } catch (error) {
        // Запрос управления может узнать о гибели раньше запроса снимка.
        if (error !== 410) throw error
        this.inputEnded = true
        return
      }
      this.sentAngle = angle
      this.sentBoost = boost
      this.sentAt = now
    }, 40)
    this.frame = requestAnimationFrame(this.draw)
  }

  private loop(task: () => Promise<void>, interval: number) {
    let backoff = 0
    const run = async () => {
      const started = performance.now()
      try {
        await task()
        backoff = 0
      } catch (error) {
        if (this.lifetime.signal.aborted) return
        if (error === 401 || error === 404 || error === 410) {
          this.status.textContent = error === 401 ? 'Войдите снова' : 'Комната закрыта. Вернитесь в меню.'
          this.stop()
          return
        }
        backoff = Math.min(1500, backoff * 2 || 100)
        if (error !== 409) this.status.textContent = 'Восстанавливаем соединение…'
      }
      if (this.lifetime.signal.aborted) return
      schedule(backoff || Math.max(0, interval - (performance.now() - started)))
    }
    const schedule = (delay: number) => {
      const timer = window.setTimeout(() => {
        this.timers.delete(timer)
        void run()
      }, delay)
      this.timers.add(timer)
    }
    schedule(0)
  }

  private draw = (now: number) => {
    const latest = this.buffer.latest
    if (latest) {
      this.player.update(this.buffer, this.clock, now, this.input.angle, this.input.boost)
      this.renderer.draw(this.player, latest, this.buffer.frames, this.clock.time)
      if (this.debug) this.report(now, latest.tick, this.debug)
      if (latest.death_reason) {
        this.halt()
        this.finished(latest)
        return
      }
    }
    this.frame = requestAnimationFrame(this.draw)
  }

  private report(now: number, tick: number, panel: HTMLElement) {
    if (!this.lastFrame) {
      this.lastReport = this.lastFrame = now
      this.lastTick = tick
      this.received = 0
      return
    }
    this.frames.push(now - this.lastFrame)
    this.lastFrame = now
    this.peakCorrection = Math.max(this.player.correction, this.peakCorrection)
    const seconds = (now - this.lastReport) / 1000
    if (seconds < 1) return
    const frames = this.frames.sort((a, b) => a - b)
    const percentile = (fraction: number) => frames[Math.ceil(frames.length * fraction) - 1].toFixed(1)
    panel.textContent = [
      Math.round(frames.length / seconds) + ' FPS   p95/p99 ' + percentile(.95) + '/' + percentile(.99) + ' мс',
      'Тики ' + ((tick - this.lastTick) / seconds).toFixed(1) + ' Гц   Снимки ' + (this.received / seconds).toFixed(1) + '/с',
      'RTT ' + Math.round(this.rtt) + ' мс   Буфер ' + this.buffer.frames.length + '   Исчерпан ' + this.clock.exhaustions,
      'Макс. коррекция за кадр ' + this.peakCorrection.toFixed(2),
    ].join('\n')
    this.peakCorrection = this.received = frames.length = 0
    this.lastReport = now
    this.lastTick = tick
  }

  stop() {
    this.halt()
    if (this.left) return
    this.left = true
    this.network.leave()
  }

  private halt() {
    if (this.lifetime.signal.aborted) return
    this.lifetime.abort()
    cancelAnimationFrame(this.frame)
    this.timers.forEach(timer => clearTimeout(timer))
    this.timers.clear()
  }
}
