import { useCallback, useEffect, useRef, type PointerEvent } from 'react'
import type { GameSnapshot, Point, SnakeSnapshot } from '../types'

type GameCanvasProps = {
  snapshot: GameSnapshot
  onInput: (angle: number, boost: boolean) => void
  pollLatencyMs: { current: number }
}

type SnapshotFrame = {
  from: GameSnapshot
  to: GameSnapshot
  previousSnakes: Map<string, SnakeSnapshot>
  previousPlayer?: SnakeSnapshot
  currentPlayer?: SnakeSnapshot
  startedAt: number
  receivedAt: number
  durationMs: number
}

const SNAPSHOT_INTERVAL_MS = 1000 / 30
const SHOW_RENDER_METRICS = new URLSearchParams(window.location.search).get('debug') === '1'

type RenderMetrics = {
  windowStartedAt: number
  frames: number
  responses: number
  ticks: number
  fps: number
  responsesPerSecond: number
  ticksPerSecond: number
  drawMs: number
}

export function GameCanvas({ snapshot, onInput, pollLatencyMs }: GameCanvasProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null)
  const frameRef = useRef<SnapshotFrame | null>(null)
  const metricsRef = useRef<RenderMetrics | null>(null)
  if (!metricsRef.current) {
    metricsRef.current = {
      windowStartedAt: performance.now(),
      frames: 0,
      responses: 0,
      ticks: 0,
      fps: 0,
      responsesPerSecond: 0,
      ticksPerSecond: 0,
      drawMs: 0,
    }
  }
  const lastCountedTick = useRef<number | null>(null)
  const angleRef = useRef(0)
  const boostRef = useRef(false)

  useEffect(() => {
    metricsRef.current!.responses += 1
    if (lastCountedTick.current !== snapshot.tick) {
      metricsRef.current!.ticks += 1
      lastCountedTick.current = snapshot.tick
    }
    const previousFrame = frameRef.current
    const now = performance.now()
    if (!previousFrame) {
      frameRef.current = createSnapshotFrame(snapshot, snapshot, now, SNAPSHOT_INTERVAL_MS, now)
    } else if (snapshot.tick !== previousFrame.to.tick) {
      // Интерполяция длится столько же, сколько фактически проходило между снапшотами.
      // Это убирает остановки, если сеть или сервер присылают состояние реже 20 раз в секунду.
      const durationMs = Math.max(25, Math.min(250, now - previousFrame.receivedAt))
      frameRef.current = createSnapshotFrame(previousFrame.to, snapshot, now, durationMs, now)
    } else {
      frameRef.current = createSnapshotFrame(
        previousFrame.from,
        snapshot,
        previousFrame.startedAt,
        previousFrame.durationMs,
        previousFrame.receivedAt,
      )
    }
  }, [snapshot])

  const updateAim = useCallback((event: PointerEvent<HTMLCanvasElement>) => {
    const rect = event.currentTarget.getBoundingClientRect()
    angleRef.current = Math.atan2(event.clientY - rect.top - rect.height / 2, event.clientX - rect.left - rect.width / 2)
    onInput(angleRef.current, boostRef.current)
  }, [onInput])

  const setBoost = useCallback((active: boolean) => {
    if (boostRef.current === active) return
    boostRef.current = active
    onInput(angleRef.current, active)
  }, [onInput])

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.code === 'Space') {
        event.preventDefault()
        setBoost(true)
      }
    }
    const onKeyUp = (event: KeyboardEvent) => {
      if (event.code === 'Space') setBoost(false)
    }

    window.addEventListener('keydown', onKeyDown)
    window.addEventListener('keyup', onKeyUp)
    return () => {
      window.removeEventListener('keydown', onKeyDown)
      window.removeEventListener('keyup', onKeyUp)
    }
  }, [setBoost])

  useEffect(() => {
    const canvas = canvasRef.current
    const context = canvas?.getContext('2d', { alpha: false, desynchronized: true })
    if (!canvas || !context) return

    let animationFrame = 0
    let pixelRatio = 1
    let background: CanvasGradient | null = null
    const resize = () => {
      const rect = canvas.getBoundingClientRect()
      // Canvas обычно не должен рисовать в 2x-разрешении: это вчетверо увеличивает число пикселей.
      pixelRatio = Math.min(window.devicePixelRatio || 1, 1.25)
      canvas.width = Math.max(1, Math.round(rect.width * pixelRatio))
      canvas.height = Math.max(1, Math.round(rect.height * pixelRatio))
      background = context.createLinearGradient(0, 0, rect.width, rect.height)
      background.addColorStop(0, '#111b14')
      background.addColorStop(1, '#0b110d')
    }
    const observer = new ResizeObserver(resize)
    observer.observe(canvas)
    resize()

    const draw = (now: number) => {
      const renderStartedAt = performance.now()
      const width = canvas.clientWidth
      const height = canvas.clientHeight
      const frame = frameRef.current
      if (!frame) {
        animationFrame = window.requestAnimationFrame(draw)
        return
      }

      const alpha = Math.min(1, Math.max(0, (now - frame.startedAt) / frame.durationMs))
      const to = frame.to
      const oldHead = frame.previousPlayer?.body[0] ?? frame.currentPlayer?.body[0] ?? { x: 0, y: 0 }
      const newHead = frame.currentPlayer?.body[0] ?? oldHead
      const oldAngle = frame.previousPlayer?.angle ?? frame.currentPlayer?.angle ?? 0
      const newAngle = frame.currentPlayer?.angle ?? oldAngle
      const headDistance = Math.hypot(newHead.x - oldHead.x, newHead.y - oldHead.y)
      const cameraX = interpolateHeadCoordinate(oldHead.x, newHead.x, oldAngle, newAngle, alpha, headDistance, true)
      const cameraY = interpolateHeadCoordinate(oldHead.y, newHead.y, oldAngle, newAngle, alpha, headDistance, false)
      const scale = Math.max(0.42, Math.min(1.05, width / 980, height / 680))

      context.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0)
      context.fillStyle = background ?? '#0b110d'
      context.fillRect(0, 0, width, height)

      drawGrid(context, width, height, { x: cameraX, y: cameraY }, scale)
      drawMapBoundary(context, width, height, to.map, { x: cameraX, y: cameraY }, scale)

      for (const food of to.foods) {
        const x = (food.x - cameraX) * scale + width / 2
        const y = (food.y - cameraY) * scale + height / 2
        if (!isVisible(x, y, width, height, 16)) continue
        const isDeathDrop = food.kind === 'death'
        context.beginPath()
        context.fillStyle = food.color
        context.arc(x, y, Math.max(3, (isDeathDrop ? 8 : 5) * scale), 0, Math.PI * 2)
        context.fill()
        if (isDeathDrop) {
          context.strokeStyle = 'rgba(255, 237, 213, 0.9)'
          context.lineWidth = Math.max(1.5, 2 * scale)
          context.stroke()
        }
      }

      for (const snake of to.snakes) {
        drawSnake(context, snake, frame.previousSnakes.get(snake.id), alpha, cameraX, cameraY, scale, width, height, now)
      }

      if (SHOW_RENDER_METRICS) {
        const metrics = metricsRef.current!
        metrics.frames += 1
        const elapsed = now - metrics.windowStartedAt
        if (elapsed >= 1000) {
          metrics.fps = Math.round((metrics.frames * 1000) / elapsed)
          metrics.responsesPerSecond = Math.round((metrics.responses * 1000) / elapsed)
          metrics.ticksPerSecond = Math.round((metrics.ticks * 1000) / elapsed)
          metrics.frames = 0
          metrics.responses = 0
          metrics.ticks = 0
          metrics.windowStartedAt = now
        }

        context.fillStyle = 'rgba(0, 0, 0, 0.72)'
        context.fillRect(12, height - 42, 390, 30)
        context.fillStyle = '#d9f99d'
        context.font = '12px ui-monospace, monospace'
        context.fillText(
          `RAF ${metrics.fps} fps · Poll ${metrics.responsesPerSecond}/s · Tick ${metrics.ticksPerSecond}/s · RTT ${pollLatencyMs.current}ms`,
          22,
          height - 23,
        )
      }
      metricsRef.current!.drawMs = performance.now() - renderStartedAt

      animationFrame = window.requestAnimationFrame(draw)
    }

    animationFrame = window.requestAnimationFrame(draw)
    return () => {
      window.cancelAnimationFrame(animationFrame)
      observer.disconnect()
    }
  }, [])

  return (
    <canvas
      ref={canvasRef}
      className="game-canvas"
      aria-label="Игровое поле Snake.io. Двигайте мышь или палец, чтобы повернуть змею; удерживайте кнопку или пробел для ускорения."
      onPointerMove={updateAim}
      onPointerDown={(event) => {
        event.currentTarget.setPointerCapture(event.pointerId)
        updateAim(event)
        setBoost(true)
      }}
      onPointerUp={() => setBoost(false)}
      onPointerCancel={() => setBoost(false)}
    />
  )
}

function createSnapshotFrame(
  from: GameSnapshot,
  to: GameSnapshot,
  startedAt: number,
  durationMs: number,
  receivedAt: number,
): SnapshotFrame {
  return {
    from,
    to,
    previousSnakes: new Map(from.snakes.map((snake) => [snake.id, snake])),
    previousPlayer: from.snakes.find((snake) => snake.type === 'player'),
    currentPlayer: to.snakes.find((snake) => snake.type === 'player'),
    startedAt,
    durationMs,
    receivedAt,
  }
}

function drawGrid(
  context: CanvasRenderingContext2D,
  width: number,
  height: number,
  camera: Point,
  scale: number,
) {
  const worldLeft = camera.x - width / (2 * scale)
  const worldTop = camera.y - height / (2 * scale)
  const worldRight = camera.x + width / (2 * scale)
  const worldBottom = camera.y + height / (2 * scale)
  const step = 80

  context.beginPath()
  context.strokeStyle = 'rgba(190, 242, 100, 0.065)'
  context.lineWidth = 1
  for (let x = Math.floor(worldLeft / step) * step; x <= worldRight; x += step) {
    const screenX = (x - camera.x) * scale + width / 2
    context.moveTo(screenX, 0)
    context.lineTo(screenX, height)
  }
  for (let y = Math.floor(worldTop / step) * step; y <= worldBottom; y += step) {
    const screenY = (y - camera.y) * scale + height / 2
    context.moveTo(0, screenY)
    context.lineTo(width, screenY)
  }
  context.stroke()
}

function drawMapBoundary(
  context: CanvasRenderingContext2D,
  width: number,
  height: number,
  map: GameSnapshot['map'],
  camera: Point,
  scale: number,
) {
  const x = (0 - camera.x) * scale + width / 2
  const y = (0 - camera.y) * scale + height / 2
  context.strokeStyle = 'rgba(190, 242, 100, 0.55)'
  context.lineWidth = 3
  context.strokeRect(x, y, map.width * scale, map.height * scale)
}

function drawSnake(
  context: CanvasRenderingContext2D,
  snake: SnakeSnapshot,
  previous: SnakeSnapshot | undefined,
  alpha: number,
  cameraX: number,
  cameraY: number,
  scale: number,
  width: number,
  height: number,
  now: number,
) {
  if (snake.body.length === 0) return
  context.globalAlpha = snake.alive ? 1 : 0.32

  // Точки сегментов интерполируются прямо в Canvas path, а квадратичные кривые скрывают углы
  // между редкими серверными точками без создания массивов на каждом кадре.
  context.beginPath()
  context.lineCap = 'round'
  context.lineJoin = 'round'
  context.lineWidth = Math.max(9, 25 * scale)
  context.strokeStyle = 'rgba(3, 8, 5, 0.85)'
  const firstPoint = snake.body[0]
  const oldFirstPoint = previous?.body[0] ?? firstPoint
  context.moveTo(
    (oldFirstPoint.x + (firstPoint.x - oldFirstPoint.x) * alpha - cameraX) * scale + width / 2,
    (oldFirstPoint.y + (firstPoint.y - oldFirstPoint.y) * alpha - cameraY) * scale + height / 2,
  )
  for (let index = 1; index < snake.body.length; index += 1) {
    const point = snake.body[index]
    const oldPoint = previous?.body[index] ?? point
    const x = (oldPoint.x + (point.x - oldPoint.x) * alpha - cameraX) * scale + width / 2
    const y = (oldPoint.y + (point.y - oldPoint.y) * alpha - cameraY) * scale + height / 2
    if (index === snake.body.length - 1) {
      context.lineTo(x, y)
    } else {
      const nextPoint = snake.body[index + 1]
      const oldNextPoint = previous?.body[index + 1] ?? nextPoint
      const nextX = (oldNextPoint.x + (nextPoint.x - oldNextPoint.x) * alpha - cameraX) * scale + width / 2
      const nextY = (oldNextPoint.y + (nextPoint.y - oldNextPoint.y) * alpha - cameraY) * scale + height / 2
      context.quadraticCurveTo(x, y, (x + nextX) / 2, (y + nextY) / 2)
    }
  }
  context.stroke()

  context.lineWidth = Math.max(7, 19 * scale)
  context.strokeStyle = snake.color
  context.stroke()

  const head = snake.body[0]
  const oldHead = previous?.body[0] ?? head
  const oldAngle = previous?.angle ?? snake.angle
  const headDistance = Math.hypot(head.x - oldHead.x, head.y - oldHead.y)
  const headX = (interpolateHeadCoordinate(oldHead.x, head.x, oldAngle, snake.angle, alpha, headDistance, true) - cameraX) * scale + width / 2
  const headY = (interpolateHeadCoordinate(oldHead.y, head.y, oldAngle, snake.angle, alpha, headDistance, false) - cameraY) * scale + height / 2
  const headAngle = interpolateAngle(oldAngle, snake.angle, alpha)
  context.beginPath()
  context.fillStyle = snake.color
  context.arc(headX, headY, Math.max(7, 12 * scale), 0, Math.PI * 2)
  context.fill()
  const eyeOffset = Math.max(3, 5 * scale)
  const eyeRadius = Math.max(1.5, 2.4 * scale)
  const forwardX = Math.cos(headAngle)
  const forwardY = Math.sin(headAngle)
  const sideX = -forwardY
  const sideY = forwardX
  for (const side of [-1, 1]) {
    const eyeX = headX + forwardX * eyeOffset + sideX * side * eyeOffset
    const eyeY = headY + forwardY * eyeOffset + sideY * side * eyeOffset
    context.beginPath()
    context.fillStyle = '#f8fafc'
    context.arc(eyeX, eyeY, eyeRadius, 0, Math.PI * 2)
    context.fill()
    context.beginPath()
    context.fillStyle = '#152017'
    context.arc(eyeX + forwardX * 0.8, eyeY + forwardY * 0.8, Math.max(1, eyeRadius * 0.45), 0, Math.PI * 2)
    context.fill()
  }
  if (snake.boost) drawBoostEffect(context, headX, headY, headAngle, scale, now)
  context.globalAlpha = 1
}

function drawBoostEffect(
  context: CanvasRenderingContext2D,
  headX: number,
  headY: number,
  angle: number,
  scale: number,
  now: number,
) {
  // Короткие пульсирующие следы за головой показывают ускорение без тяжёлых теней.
  const pulse = (Math.sin(now / 55) + 1) / 2
  const forwardX = Math.cos(angle)
  const forwardY = Math.sin(angle)
  const sideX = -forwardY
  const sideY = forwardX

  context.save()
  context.globalAlpha = 0.48 + pulse * 0.22
  context.strokeStyle = '#d9f99d'
  context.lineWidth = Math.max(1.5, 2 * scale)
  context.lineCap = 'round'
  for (let streak = -1; streak <= 1; streak += 1) {
    const offset = streak * 6 * scale
    context.beginPath()
    context.moveTo(
      headX - forwardX * 15 * scale + sideX * offset,
      headY - forwardY * 15 * scale + sideY * offset,
    )
    context.lineTo(
      headX - forwardX * (25 + pulse * 9) * scale + sideX * offset,
      headY - forwardY * (25 + pulse * 9) * scale + sideY * offset,
    )
    context.stroke()
  }
  context.beginPath()
  context.arc(headX, headY, (14 + pulse * 3) * scale, 0, Math.PI * 2)
  context.stroke()
  context.restore()
}

function interpolateHeadCoordinate(
  start: number,
  end: number,
  startAngle: number,
  endAngle: number,
  alpha: number,
  distance: number,
  horizontal: boolean,
) {
  const t2 = alpha * alpha
  const t3 = t2 * alpha
  const startTangent = (horizontal ? Math.cos(startAngle) : Math.sin(startAngle)) * distance
  const endTangent = (horizontal ? Math.cos(endAngle) : Math.sin(endAngle)) * distance
  return (2 * t3 - 3 * t2 + 1) * start +
    (t3 - 2 * t2 + alpha) * startTangent +
    (-2 * t3 + 3 * t2) * end +
    (t3 - t2) * endTangent
}

function interpolateAngle(start: number, end: number, alpha: number) {
  const tau = Math.PI * 2
  const difference = ((end - start + Math.PI) % tau + tau) % tau - Math.PI
  return start + difference * alpha
}

function isVisible(x: number, y: number, width: number, height: number, margin: number) {
  return x > -margin && y > -margin && x < width + margin && y < height + margin
}
