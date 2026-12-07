import { useCallback, useEffect, useRef, type PointerEvent } from 'react'
import type { GameSnapshot, Point, SnakeSnapshot } from '../types'

type GameCanvasProps = {
  snapshot: GameSnapshot
  onInput: (angle: number, boost: boolean) => void
}

type SnapshotFrame = {
  from: GameSnapshot
  to: GameSnapshot
  startedAt: number
}

export function GameCanvas({ snapshot, onInput }: GameCanvasProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null)
  const frameRef = useRef<SnapshotFrame>({ from: snapshot, to: snapshot, startedAt: performance.now() })
  const angleRef = useRef(0)
  const boostRef = useRef(false)

  useEffect(() => {
    const frame = frameRef.current
    if (snapshot.tick !== frame.to.tick) {
      frameRef.current = { from: frame.to, to: snapshot, startedAt: performance.now() }
    } else {
      frame.to = snapshot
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
    const context = canvas?.getContext('2d')
    if (!canvas || !context) return

    let animationFrame = 0
    let pixelRatio = 1
    const resize = () => {
      const rect = canvas.getBoundingClientRect()
      pixelRatio = Math.min(window.devicePixelRatio || 1, 2)
      canvas.width = Math.max(1, Math.round(rect.width * pixelRatio))
      canvas.height = Math.max(1, Math.round(rect.height * pixelRatio))
    }
    const observer = new ResizeObserver(resize)
    observer.observe(canvas)
    resize()

    const draw = (now: number) => {
      const width = canvas.clientWidth
      const height = canvas.clientHeight
      const frame = frameRef.current
      const alpha = Math.min(1, Math.max(0, (now - frame.startedAt) / 100))
      const to = frame.to
      const fromPlayer = frame.from.snakes.find((snake) => snake.type === 'player')
      const toPlayer = to.snakes.find((snake) => snake.type === 'player')
      const oldHead = fromPlayer?.body[0] ?? toPlayer?.body[0] ?? { x: 0, y: 0 }
      const newHead = toPlayer?.body[0] ?? oldHead
      const camera = interpolatePoint(oldHead, newHead, alpha)
      const scale = Math.max(0.42, Math.min(1.05, width / 980, height / 680))
      const toScreen = (point: Point) => ({
        x: (point.x - camera.x) * scale + width / 2,
        y: (point.y - camera.y) * scale + height / 2,
      })

      context.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0)
      const background = context.createLinearGradient(0, 0, width, height)
      background.addColorStop(0, '#111b14')
      background.addColorStop(1, '#0b110d')
      context.fillStyle = background
      context.fillRect(0, 0, width, height)

      drawGrid(context, width, height, camera, scale)
      drawMapBoundary(context, width, height, to.map, camera, scale)

      for (const food of to.foods) {
        const point = toScreen(food)
        if (!isVisible(point.x, point.y, width, height, 16)) continue
        context.beginPath()
        context.fillStyle = food.color
        context.shadowColor = food.color
        context.shadowBlur = 12
        context.arc(point.x, point.y, Math.max(3, 5 * scale), 0, Math.PI * 2)
        context.fill()
      }
      context.shadowBlur = 0

      for (const snake of to.snakes) {
        const previous = frame.from.snakes.find((item) => item.id === snake.id)
        const points = snake.body.map((point, index) => interpolatePoint(previous?.body[index] ?? point, point, alpha))
        drawSnake(context, snake, points, toScreen, scale, width, height)
      }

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

function interpolatePoint(from: Point, to: Point, alpha: number): Point {
  return {
    x: from.x + (to.x - from.x) * alpha,
    y: from.y + (to.y - from.y) * alpha,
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
  body: Point[],
  toScreen: (point: Point) => Point,
  scale: number,
  width: number,
  height: number,
) {
  if (body.length === 0) return
  const points = body.map(toScreen)
  if (!points.some((point) => isVisible(point.x, point.y, width, height, 30))) return
  context.globalAlpha = snake.alive ? 1 : 0.32

  context.beginPath()
  context.lineCap = 'round'
  context.lineJoin = 'round'
  context.lineWidth = Math.max(9, 25 * scale)
  context.strokeStyle = 'rgba(3, 8, 5, 0.85)'
  context.moveTo(points[0].x, points[0].y)
  for (const point of points.slice(1)) context.lineTo(point.x, point.y)
  context.stroke()

  context.beginPath()
  context.lineWidth = Math.max(7, 19 * scale)
  context.strokeStyle = snake.color
  context.shadowColor = snake.type === 'player' ? snake.color : 'transparent'
  context.shadowBlur = snake.type === 'player' ? 16 : 0
  context.moveTo(points[0].x, points[0].y)
  for (const point of points.slice(1)) context.lineTo(point.x, point.y)
  context.stroke()
  context.shadowBlur = 0

  const head = points[0]
  context.beginPath()
  context.fillStyle = snake.color
  context.arc(head.x, head.y, Math.max(7, 12 * scale), 0, Math.PI * 2)
  context.fill()
  const eyeOffset = Math.max(3, 5 * scale)
  const eyeRadius = Math.max(1.5, 2.4 * scale)
  for (const side of [-1, 1]) {
    context.beginPath()
    context.fillStyle = '#f8fafc'
    context.arc(head.x + eyeOffset, head.y + side * eyeOffset, eyeRadius, 0, Math.PI * 2)
    context.fill()
    context.beginPath()
    context.fillStyle = '#152017'
    context.arc(head.x + eyeOffset + 0.8, head.y + side * eyeOffset, Math.max(1, eyeRadius * 0.45), 0, Math.PI * 2)
    context.fill()
  }
  context.globalAlpha = 1
}

function isVisible(x: number, y: number, width: number, height: number, margin: number) {
  return x > -margin && y > -margin && x < width + margin && y < height + margin
}
