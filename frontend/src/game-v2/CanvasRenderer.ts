import { FoodRenderer } from './food.ts'
import { paintBody, tailColor } from './skin.ts'
import type { PlayerPrediction, Point, Snapshot } from './motion.ts'
import { traceBody } from './bodyCurve.ts'
import { botLabel, interpolateBots } from './bots.ts'

export class Camera {
  x = 0
  y = 0
  zoom = 1
  private lastTime?: number

  follow([x, y]: Point, radius: number, time: number) {
    this.x = x
    this.y = y
    const target = 1 / (1 + .045 * Math.max(0, radius - 11))
    const dt = Math.min(100, Math.max(0, time - (this.lastTime ?? time)))
    this.zoom += (target - this.zoom) * (this.lastTime === undefined ? 1 : 1 - Math.exp(-dt / 320))
    this.lastTime = time
  }
}

export class CanvasRenderer {
  private head = '#a3e635'
  private tail = tailColor(this.head)
  private food = new FoodRenderer()
  private pattern?: string
  private boosts = new Map<number, { generation: number; alpha: number; time: number }>()

  private intensity(id: number, generation: number, active: boolean, time: number) {
    let state = this.boosts.get(id)
    if (!state || state.generation !== generation) {
      state = { generation, alpha: 0, time }
      this.boosts.set(id, state)
    }
    const change = Math.max(0, time - state.time) / 160
    state.time = time
    state.alpha = Math.max(0, Math.min(1, state.alpha + (active ? change : -change)))
    return state.alpha
  }
  set skin({ color, name }: { color: string; name?: string }) {
    this.pattern = name
    this.head = color
    this.tail = tailColor(color)
  }

  camera = new Camera()
  private context: CanvasRenderingContext2D

  constructor(canvas: HTMLCanvasElement) {
    this.context = canvas.getContext('2d', { alpha: false })!
  }

  draw(player: PlayerPrediction, map: Snapshot, frames: Snapshot[], time: number) {
    const ctx = this.context
    const canvas = ctx.canvas
    const width = canvas.clientWidth
    const height = canvas.clientHeight
    const dpr = Math.min(devicePixelRatio, 2)
    if (canvas.width !== Math.round(width * dpr) || canvas.height !== Math.round(height * dpr)) {
      canvas.width = Math.round(width * dpr)
      canvas.height = Math.round(height * dpr)
    }
    // В финальном кадре камера, боты и выпавшая еда относятся к одному снимку.
    const center = map.death_reason ? map.snake.body[0] : player.body[0]
    this.camera.follow(center, map.death_reason ? map.snake.radius : player.radius, time)
    const { x, y, zoom } = this.camera
    // Размер поля зрения в мировых единицах. Центр в CSS-пикселях
    // остаётся прежним, поэтому угол мыши не зависит от масштаба.
    const w = width / zoom
    const h = height / zoom
    ctx.setTransform(dpr * zoom, 0, 0, dpr * zoom, 0, 0)
    ctx.fillStyle = '#090f18'
    ctx.fillRect(0, 0, w, h)
    ctx.translate(w / 2 - x, h / 2 - y)
    ctx.fillStyle = '#0e1625'
    ctx.fillRect(0, 0, map.width, map.height)
    ctx.beginPath()
    for (let i = 0; i <= map.width; i += 48) {
      ctx.moveTo(i, 0)
      ctx.lineTo(i, map.height)
    }
    for (let i = 0; i <= map.height; i += 48) {
      ctx.moveTo(0, i)
      ctx.lineTo(map.width, i)
    }
    ctx.lineWidth = 1
    ctx.strokeStyle = '#17253a'
    ctx.stroke()
    ctx.strokeStyle = '#ff9276'
    ctx.lineWidth = 4
    ctx.strokeRect(0, 0, map.width, map.height)

    this.food.draw(ctx, map, this.head, x, y, w, h, map.death_reason ? map.time_ms : time)

    const bots = map.death_reason
      ? interpolateBots([map], map.time_ms, center, w, h)
      : interpolateBots(frames, time, center, w, h)
    for (const bot of bots) {
      const alpha = this.intensity(bot.id, bot.generation, bot.boosting, time)
      this.drawSnake(bot.contour, bot.angle, bot.length, bot.radius, map, bot.color, alpha, time, bot.skin)
      const [hx, hy] = bot.contour[0]
      if (Math.abs(hx - x) <= w / 2 && Math.abs(hy - y) <= h / 2) {
        const label = botLabel(bot.name, bot.role)
        const labelY = hy - bot.radius - 6 / zoom
        ctx.font = `600 ${11 / zoom}px system-ui`
        ctx.textAlign = 'center'
        ctx.strokeStyle = '#090f18'
        ctx.lineWidth = 3 / zoom
        ctx.lineJoin = 'round'
        ctx.strokeText(label.text, hx, labelY)
        ctx.fillStyle = label.color
        ctx.fillText(label.text, hx, labelY)
      }
    }
    if (map.death_reason) return
    const tail = player.body.at(-1)!
    const gradient = ctx.createLinearGradient(...tail, x, y)
    gradient.addColorStop(0, this.tail)
    gradient.addColorStop(1, this.head)
    const alpha = this.intensity(0, 0, map.snake.boosting, time)
    this.drawSnake(player.contour, player.angle, player.visibleLength, player.radius, map, this.head, alpha, time, this.pattern, gradient)
  }

  private drawSnake(points: Point[], angle: number, length: number, radius: number, map: Snapshot, color: string,
    alpha: number, time: number, skin?: string, gradient?: CanvasGradient) {
    const ctx = this.context
    ctx.save()
    ctx.beginPath()
    traceBody(ctx, points, length / map.segment_spacing)
    const diameter = radius * 2
    const scale = radius / 11
    // Используем один путь для ореола, скина и бегущего блика.
    if (alpha > 0) {
      ctx.lineCap = ctx.lineJoin = 'round'
      ctx.strokeStyle = color
      ctx.globalAlpha = .12 * alpha
      ctx.lineWidth = diameter + 14 * scale
      ctx.stroke()
      ctx.globalAlpha = .28 * alpha
      ctx.lineWidth = diameter + 6 * scale
      ctx.stroke()
      ctx.globalAlpha = 1
    }
    paintBody(ctx, color, skin, diameter, gradient)
    if (alpha > 0) {
      ctx.strokeStyle = '#fff'
      ctx.globalAlpha = .55 * alpha
      ctx.lineCap = 'round'
      ctx.lineWidth = 5 * scale
      ctx.setLineDash([22, 86])
      ctx.lineDashOffset = -(time * .2 % 108)
      ctx.stroke()
      ctx.globalAlpha = 1
    }
    ctx.translate(...points[0])
    ctx.rotate(angle)
    ctx.scale(scale, scale)
    for (const side of [-1, 1]) {
      ctx.fillStyle = '#fff'
      ctx.beginPath()
      ctx.arc(4, side * 4.7, 3.8, 0, Math.PI * 2)
      ctx.fill()
      ctx.fillStyle = '#102335'
      ctx.beginPath()
      ctx.arc(5.25, side * 4.7, 2.3, 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.restore()
  }
}
