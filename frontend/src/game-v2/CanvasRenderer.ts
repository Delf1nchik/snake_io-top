import { FoodRenderer } from './food.ts'
import { paintBody, tailColor } from './skin.ts'
import type { PlayerPrediction, Point, Snapshot } from './motion.ts'
import { traceBody } from './bodyCurve.ts'
import { botLabel, interpolateBots } from './bots.ts'

export class Camera {
  x = 0
  y = 0
  follow([x, y]: Point) {
    this.x = x
    this.y = y
  }
}

export class CanvasRenderer {
  private head = '#a3e635'
  private tail = tailColor(this.head)
  private food = new FoodRenderer()
  private pattern?: string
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
    const w = canvas.clientWidth
    const h = canvas.clientHeight
    const dpr = Math.min(devicePixelRatio, 2)
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
      canvas.width = Math.round(w * dpr)
      canvas.height = Math.round(h * dpr)
    }
    // В финальном кадре камера, боты и выпавшая еда относятся к одному снимку.
    const center = map.death_reason ? map.snake.body[0] : player.body[0]
    this.camera.follow(center)
    const { x, y } = this.camera
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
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

    this.food.draw(ctx, map, this.head, x, y, w, h)

    const bots = map.death_reason
      ? interpolateBots([map], map.time_ms, center, w, h)
      : interpolateBots(frames, time, center, w, h)
    for (const bot of bots) {
      this.drawSnake(bot.contour, bot.angle, bot.length, map, bot.color, bot.skin)
      const [hx, hy] = bot.contour[0]
      if (Math.abs(hx - x) <= w / 2 && Math.abs(hy - y) <= h / 2) {
        const label = botLabel(bot.name, bot.role)
        ctx.font = '600 11px system-ui'
        ctx.textAlign = 'center'
        ctx.strokeStyle = '#090f18'
        ctx.lineWidth = 3
        ctx.lineJoin = 'round'
        ctx.strokeText(label.text, hx, hy - 17)
        ctx.fillStyle = label.color
        ctx.fillText(label.text, hx, hy - 17)
      }
    }
    if (map.death_reason) return
    const tail = player.body.at(-1)!
    const gradient = ctx.createLinearGradient(...tail, x, y)
    gradient.addColorStop(0, this.tail)
    gradient.addColorStop(1, this.head)
    this.drawSnake(player.contour, player.angle, player.visibleLength, map, this.head, this.pattern, gradient)
  }

  private drawSnake(points: Point[], angle: number, length: number, map: Snapshot, color: string, skin?: string, gradient?: CanvasGradient) {
    const ctx = this.context
    ctx.save()
    ctx.beginPath()
    traceBody(ctx, points, length / map.segment_spacing)
    paintBody(ctx, color, skin, map.snake.radius * 2, gradient)
    ctx.translate(...points[0])
    ctx.rotate(angle)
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
