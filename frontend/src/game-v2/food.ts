import type { Snapshot } from './motion.ts'

const fadeMs = 2000

const palettes: Record<number, string[]> = {
  2: ['#60d6ff', '#6ee7c2', '#999fff', '#88eaff'],
  4: ['#fc89b9', '#cd8bff', '#ee73f2'],
  8: ['#ff8250', '#ff6269', '#ffab53'],
  16: ['#fff388', '#ffe040', '#fff8c4'],
}

export function foodTint(id: number, mass: number, source: string | undefined, player: string) {
  if (source) return source === 'player' ? player : source
  const colors = palettes[mass] ?? palettes[2]
  return colors[id % colors.length]
}

// Стоимость градиента оплачивается один раз на сочетание цвета и радиуса.
export class FoodRenderer {
  private sprites = new Map<string, HTMLCanvasElement>()

  draw(ctx: CanvasRenderingContext2D, map: Snapshot, player: string, x: number, y: number, w: number, h: number,
    time: number) {
    const opacity = ctx.globalAlpha
    for (const [id, fx, fy, radius = map.food_radius, mass = 2, source, trail, expiresMs] of map.food) {
      const extent = source && !trail ? radius * 2 : radius
      if (Math.abs(fx - x) > w / 2 + extent || Math.abs(fy - y) > h / 2 + extent) continue
      // TTL идёт по времени симуляции. Старые снимки без срока остаются непрозрачными.
      const fade = expiresMs === undefined ? 1 : Math.min(1, (expiresMs - time) / fadeMs)
      if (fade <= 0) continue
      const color = foodTint(id, mass, source, player)
      const key = color + ':' + radius + (trail ? ':trail' : source ? ':drop' : '')
      let sprite = this.sprites.get(key)
      if (!sprite) {
        sprite = document.createElement('canvas')
        sprite.width = sprite.height = extent * 4
        const brush = sprite.getContext('2d')!
        brush.scale(2, 2)
        brush.translate(extent, extent)
        if (source && !trail) {
          const halo = brush.createRadialGradient(0, 0, radius, 0, 0, extent)
          halo.addColorStop(0, color + '80')
          halo.addColorStop(1, color + '00')
          brush.fillStyle = halo
          brush.fillRect(-extent, -extent, extent * 2, extent * 2)
        }
        brush.fillStyle = color
        brush.beginPath()
        if (trail) {
          brush.rotate(Math.PI / 4)
          brush.rect(-radius * .7, -radius * .7, radius * 1.4, radius * 1.4)
        } else {
          brush.arc(0, 0, radius, 0, Math.PI * 2)
        }
        brush.fill()
        brush.fillStyle = source ? '#fff' : '#ffffffa0'
        const offset = source ? 0 : -radius * .25
        brush.beginPath()
        brush.arc(offset, offset, radius * (source && !trail ? .56 : .32), 0, Math.PI * 2)
        brush.fill()
        this.sprites.set(key, sprite)
      }
      if (fade < 1) ctx.globalAlpha = opacity * fade
      ctx.drawImage(sprite, fx - extent, fy - extent, extent * 2, extent * 2)
      if (fade < 1) ctx.globalAlpha = opacity
    }
  }
}
