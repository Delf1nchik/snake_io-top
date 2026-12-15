import type { BotSnapshot } from './bots.ts'

export type Point = [number, number]
export type Snapshot = {
  bots: BotSnapshot[]
  room_id: string
  tick: number
  time_ms: number
  ack_sequence: number
  width: number
  height: number
  food: [id: number, x: number, y: number, radius: number, mass: number, source?: string, trail?: 1 | null, expiresMs?: number][]
  food_radius: number
  score: number
  result?: { score: number; kills: number; max_mass: number; played_at: string } | null
  death_reason: 'wall' | 'body_collision' | 'head_collision' | null
  boost_multiplier: number
  min_mass: number
  boost_cost: number
  max_segments: number
  segment_spacing: number
  tail_growth_rate: number
  snake: { angle: number; radius: number; body: Point[]; mass: number; boosting: boolean; length: number }
}

const speed = 104
const clamp = (x: number, limit: number) => Math.max(-limit, Math.min(limit, x))
export const arc = (delta: number) => Math.atan2(Math.sin(delta), Math.cos(delta))

export class SnapshotBuffer {
  frames: Snapshot[] = []
  received = 0

  get latest() { return this.frames.at(-1) }

  push(frame: Snapshot, now: number) {
    const last = this.latest
    if (last && (frame.tick <= last.tick || frame.time_ms <= last.time_ms || frame.room_id !== last.room_id)) return false
    this.frames.push(frame)
    if (this.frames.length > 32) this.frames.shift()
    this.received = now
    return true
  }
}

export class RenderClock {
  time = 0
  private previous?: number
  delay = 100
  exhaustions = 0
  private empty = false

  advance(now: number, buffer: SnapshotBuffer) {
    const last = buffer.latest!
    const dt = now - (this.previous ?? now)
    // При возврате на вкладку старый снимок не должен отбрасывать голову назад.
    const reset = this.previous === undefined || (dt > 500 && now - buffer.received < 250)
      || last.time_ms - this.time > 600
    this.previous = now
    const target = last.time_ms + now - buffer.received - this.delay
    // Дрейф часов компенсируем постепенно, чтобы джиттер не возвращал время назад.
    this.time = reset ? target : this.time + dt + clamp(target - this.time - dt, dt * 0.06)
    const empty = this.time > last.time_ms
    if (empty && !this.empty) this.exhaustions++
    this.empty = empty
    this.time = Math.min(this.time, last.time_ms + 180)
    return { reset, dt: Math.min(dt, 50), frozen: this.time >= last.time_ms + 180 }
  }
}

export function interpolate(frames: Snapshot[], time: number) {
  const index = frames.findIndex(frame => frame.time_ms >= time)
  const b = frames[index] ?? frames.at(-1)!
  const a = index > 0 ? frames[index - 1] : b
  const ratio = a === b ? 0 : (time - a.time_ms) / (b.time_ms - a.time_ms)
  const angle = a.snake.angle + arc(b.snake.angle - a.snake.angle) * ratio
  const velocity = speed * (b.snake.boosting ? b.boost_multiplier : 1)
  const distance = Math.min(180, Math.max(0, time - b.time_ms)) * velocity / 1000
  const [x, y] = a.snake.body[0]
  return {
    angle,
    velocity,
    x: x + (b.snake.body[0][0] - x) * ratio + distance * Math.cos(angle),
    y: y + (b.snake.body[0][1] - y) * ratio + distance * Math.sin(angle),
  }
}

export class PlayerPrediction {
  angle = 0
  radius = 11
  body: Point[] = []
  contour: Point[] = []
  correction = 0
  private path: Point[] = []
  private pending = -1
  private length = 0
  private mass = 0
  private massTick = -1

  get visibleLength() { return this.length }

  sent(sequence: number) { this.pending = sequence }

  update(buffer: SnapshotBuffer, clock: RenderClock, now: number, target?: number, boost = false) {
    const latest = buffer.latest!
    const { dt, reset, frozen } = clock.advance(now, buffer)
    if (latest.ack_sequence >= this.pending) this.pending = -1
    this.correction = 0
    if (latest.death_reason && this.body.length) return
    if (this.massTick !== latest.tick) {
      this.massTick = latest.tick
      this.mass = latest.snake.mass
    }
    if (reset || !this.body.length) {
      this.body = latest.snake.body.slice()
      this.path = this.body.slice()
      this.angle = latest.snake.angle
      this.radius = latest.snake.radius
      this.length = latest.snake.length
      this.sampleBody(latest.max_segments, latest.segment_spacing)
      return
    }
    if (frozen || dt <= 0) return

    const sample = interpolate(buffer.frames, clock.time)
    const seconds = dt / 1000
    const active = boost && this.mass - latest.min_mass >= latest.boost_cost * .05 - 1e-9
    if (active) this.mass -= latest.boost_cost * seconds
    const velocity = speed * (active ? latest.boost_multiplier : 1)
    this.angle += clamp(arc((target ?? latest.snake.angle) - this.angle), 3.6 * seconds)
    const [x, y] = this.body[0]
    const nextX = x + Math.cos(this.angle) * velocity * seconds
    const nextY = y + Math.sin(this.angle) * velocity * seconds
    // Возвращаем опережение относительно задержанного кадра. До подтверждения
    // команды уменьшаем притяжение к старой траектории. Скорость поправки ограничена.
    const lead = Math.min(clock.delay, Math.max(0, clock.time + clock.delay - buffer.frames[0].time_ms))
    const dx = sample.x + Math.cos(sample.angle) * sample.velocity * lead / 1000 - nextX
    const dy = sample.y + Math.sin(sample.angle) * sample.velocity * lead / 1000 - nextY
    const error = Math.hypot(dx, dy)
    const gain = Math.min(1 - Math.exp(-seconds * (this.pending < 0 ? 8 : 4)), 36 * seconds / (error || 1))
    this.correction = error * gain
    this.length += clamp(latest.snake.length - this.length, latest.tail_growth_rate * seconds)
    this.radius += (latest.snake.radius - this.radius) * (1 - Math.exp(-seconds * 30))
    this.follow([nextX + dx * gain, nextY + dy * gain], latest.max_segments, latest.segment_spacing)
  }

  private follow(head: Point, maxSegments: number, spacing: number) {
    // Расставляем тело по пути отображаемой головы с заданным шагом.
    // Мелкие приращения объединяем, чтобы длина истории не зависела от FPS.
    if (Math.hypot(head[0] - this.path[1][0], head[1] - this.path[1][1]) < 2) this.path[0] = head
    else this.path.unshift(head)
    this.path.length = Math.min(this.path.length, Math.ceil(maxSegments * spacing))
    this.sampleBody(maxSegments, spacing)
  }

  private sampleBody(maxSegments: number, spacing: number) {
    const tailIndex = Math.min(maxSegments - 1, Math.ceil(this.length / spacing))
    this.body.length = tailIndex + 1
    this.contour.length = tailIndex + 2
    this.body[0] = this.contour[0] = this.path[0]
    let walked = 0
    let edge = 1
    const sample = (distance: number): Point => {
      for (; edge < this.path.length; edge++) {
        const [x, y] = this.path[edge - 1]
        const dx = this.path[edge][0] - x
        const dy = this.path[edge][1] - y
        const length = Math.hypot(dx, dy)
        if (length && walked + length >= distance) {
          const t = (distance - walked) / length
          return [x + dx * t, y + dy * t]
        }
        walked += length
      }
      // Начальная траектория может заканчиваться у хвоста.
      const [x, y] = this.path.at(-1)!
      const [px, py] = this.path.at(-2)!
      const tangent = Math.atan2(y - py, x - px)
      const remaining = distance - walked
      return [x + Math.cos(tangent) * remaining, y + Math.sin(tangent) * remaining]
    }
    for (let i = 1; i < tailIndex; i++) {
      this.body[i] = this.contour[i] = sample(i * spacing)
    }
    // Держим опорные точки за видимым концом, чтобы рост не менял форму кривой.
    this.body[tailIndex] = sample(this.length)
    this.contour[tailIndex] = sample(tailIndex * spacing)
    this.contour[tailIndex + 1] = sample((tailIndex + 1) * spacing)
  }
}
