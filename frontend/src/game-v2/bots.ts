import { arc, type Point, type Snapshot } from './motion.ts'

const roles = {
  aggressor: { title: 'Агрессор', color: '#ff8585' },
  cautious: { title: 'Осторожный', color: '#7dd3fc' },
  gatherer: { title: 'Собиратель', color: '#86efac' },
  explorer: { title: 'Исследователь', color: '#d8a8ff' },
}

export function botLabel(name: string, role?: keyof typeof roles) {
  const badge = role && roles[role]
  return badge ? { text: name + ' · ' + badge.title, color: badge.color }
    : { text: name, color: '#e2e8f0' }
}

export type BotSnapshot = {
  id: number
  generation: number
  skin?: string
  color: string
  name: string
  role?: keyof typeof roles
  angle: number
  radius: number
  length: number
  body: Point[]
  boosting: boolean
  score: number
  mass: number
}

// Продлеваем опорные точки вдоль касательной, чтобы при росте хвоста
// число точек в соседних снимках могло отличаться.
function support(bot: BotSnapshot, i: number, spacing: number): Point {
  const last = bot.body.length - 1
  if (i < last) return bot.body[i]
  const [x, y] = bot.body[last]
  const [px, py] = bot.body[last - 1]
  const scale = (i * spacing - bot.length) / (Math.hypot(x - px, y - py) || 1)
  return [x + (x - px) * scale, y + (y - py) * scale]
}

export function interpolateBots(frames: Snapshot[], time: number, camera: Point, w: number, h: number) {
  const next = frames.findIndex(frame => frame.time_ms > time)
  const a = next < 0 ? frames.at(-1)! : frames[Math.max(0, next - 1)]
  const b = frames[next] ?? a
  const ratio = a === b ? 0 : (time - a.time_ms) / (b.time_ms - a.time_ms)
  const spacing = a.segment_spacing
  const result = []
  for (const bot of a.bots ?? []) {
    const peer = a === b ? bot : b.bots.find(item => item.id === bot.id && item.generation === bot.generation)
    const target = peer ?? bot
    const margin = Math.max(bot.length, target.length) + 60
    const [hx, hy] = bot.body[0]
    if (Math.abs(hx - camera[0]) > w / 2 + margin || Math.abs(hy - camera[1]) > h / 2 + margin) continue

    const length = bot.length + (target.length - bot.length) * ratio
    const startRadius = bot.radius ?? 11
    const radius = startRadius + ((target.radius ?? startRadius) - startRadius) * ratio
    const angle = bot.angle + arc(target.angle - bot.angle) * ratio
    const ahead = Math.min(100, Math.max(0, time - b.time_ms)) * .104 * (bot.boosting ? a.boost_multiplier : 1)
    const dx = Math.cos(angle) * ahead
    const dy = Math.sin(angle) * ahead
    const contour: Point[] = []
    for (let i = 0; i <= Math.ceil(length / spacing) + 1; i++) {
      const [x, y] = support(bot, i, spacing)
      const [tx, ty] = support(target, i, spacing)
      contour.push([x + (tx - x) * ratio + dx, y + (ty - y) * ratio + dy])
    }
    result.push({ contour, angle, length, radius, color: bot.color, skin: bot.skin, name: bot.name, role: bot.role,
      id: bot.id, generation: bot.generation, boosting: bot.boosting })
  }
  return result
}
