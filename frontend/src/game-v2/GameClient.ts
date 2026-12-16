import { PlayerPrediction, RenderClock, SnapshotBuffer } from './motion.ts'
import type { MatchSummary } from '../types'
import type { Snapshot } from './motion.ts'
import { GameTransport, InputController } from './network.ts'
import { CanvasRenderer } from './CanvasRenderer.ts'

export class GameClient {
  private lifetime = new AbortController()
  private network: GameTransport
  private input: InputController
  private renderer: CanvasRenderer
  private buffer = new SnapshotBuffer()
  private player = new PlayerPrediction()
  private clock = new RenderClock()
  private frame = 0
  private controls = new AbortController()
  private timer?: number
  private acknowledged = new Map<number, number>()
  private summary?: MatchSummary
  private saved: (summary: MatchSummary | null) => void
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
  private ended = false
  private nextRanking = 0
  private rank: (state: Snapshot) => void
  private left = false

  constructor(canvas: HTMLCanvasElement, token: string, status: HTMLElement, debug: HTMLElement | null,
    hud: HTMLElement, rank: (state: Snapshot) => void, finished: (snapshot: Snapshot) => void,
    saved: (summary: MatchSummary | null) => void) {
    this.rank = rank
    this.status = status
    this.debug = debug
    this.hud = hud
    status.textContent = 'Подключение…'
    hud.textContent = ''
    if (debug) debug.textContent = ''
    this.finished = finished
    this.saved = saved
    this.input = new InputController(canvas, this.controls.signal)
    this.network = new GameTransport(token, this.lifetime.signal, {
      snapshot: state => this.receive(state),
      saved: summary => {
        this.summary = summary
        if (this.ended) this.complete()
      },
      offline: () => {
        this.input.release()
        this.sentAngle = undefined
        this.acknowledged.clear()
        if (!this.ended) status.textContent = 'Восстанавливаем соединение…'
      },
      failed: code => this.fail(code),
    })
    this.renderer = new CanvasRenderer(canvas)
    window.addEventListener('pagehide', () => this.stop(), { signal: this.lifetime.signal })
  }

  start() {
    // Отложенный старт позволяет отменить пробное монтирование React StrictMode.
    this.timer = window.setTimeout(() => this.open(250), 0)
  }

  private async open(delay: number) {
    try {
      this.renderer.skin = await this.network.start()
      if (!this.lifetime.signal.aborted) this.frame = requestAnimationFrame(this.draw)
    } catch (error) {
      if (this.lifetime.signal.aborted) return
      if (error === 401 || error === 404 || error === 410) return this.fail(error)
      this.status.textContent = 'Восстанавливаем соединение…'
      this.timer = window.setTimeout(() => this.open(Math.min(delay * 2, 5000)), delay)
    }
  }

  private fail(code: number) {
    if (this.ended) return this.complete()
    this.status.textContent = code === 401 ? 'Войдите снова' : 'Комната закрыта. Вернитесь в меню.'
    this.stop()
  }

  private receive(state: Snapshot) {
    const now = performance.now()
    if (this.ended || !this.buffer.push(state, now)) return
    this.status.textContent = ''
    this.received++
    if (now >= this.nextRanking || state.death_reason) {
      this.rank(state)
      this.nextRanking = now + 300
    }
    const sent = this.acknowledged.get(state.ack_sequence)
    if (sent !== undefined) this.rtt = now - sent
    for (const id of this.acknowledged.keys()) if (id <= state.ack_sequence) this.acknowledged.delete(id)
    this.sequence = Math.max(this.sequence, state.ack_sequence)
    const label = `Масса ${state.snake.mass.toFixed(1)}   ·   Счёт ${state.score}   ·   Ускорение ${state.snake.boosting ? 'вкл.' : 'выкл.'}`
    if (this.hud.textContent !== label) this.hud.textContent = label
  }

  private control(state: Snapshot, now: number) {
    if (!this.network.ready || state.death_reason || now - this.sentAt < 40) return
    const boost = this.input.boost
    const angle = this.input.angle ?? this.sentAngle ?? state.snake.angle
    if (angle === this.sentAngle && boost === this.sentBoost && (!boost || now - this.sentAt < 100)) return
    if (!this.network.input(angle, this.sequence + 1, boost)) return
    this.player.sent(++this.sequence)
    this.acknowledged.set(this.sequence, performance.now())
    this.acknowledged.delete(this.sequence - 32)
    this.sentAngle = angle
    this.sentBoost = boost
    this.sentAt = now
  }

  private complete() {
    this.saved(this.summary ?? null)
    this.halt()
  }

  private draw = (now: number) => {
    const latest = this.buffer.latest
    if (latest) {
      const live = this.network.ready && now - this.buffer.received < 350
      if (live) this.control(latest, now)
      else this.input.release()
      this.player.update(this.buffer, this.clock, now, this.input.angle, live && this.input.boost)
      this.renderer.draw(this.player, latest, this.buffer.frames, this.clock.time)
      if (this.debug) this.report(now, latest.tick, this.debug)
      if (latest.death_reason) {
        this.ended = true
        this.controls.abort()
        this.finished(latest)
        // Итог может прийти до последнего кадра или после записи в PostgreSQL.
        if (this.summary) this.complete()
        else this.timer = window.setTimeout(() => this.complete(), 30_000)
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
      'До ACK ' + Math.round(this.rtt) + ' мс   Буфер ' + this.buffer.frames.length + '   Исчерпан ' + this.clock.exhaustions,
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
    this.controls.abort()
    window.clearTimeout(this.timer)
  }
}
