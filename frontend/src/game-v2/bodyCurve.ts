import type { Point } from './motion.ts'

const blend = ([ax, ay]: Point, [bx, by]: Point, t: number): Point =>
  [ax + (bx - ax) * t, ay + (by - ay) * t]

export function traceBody(
  path: Pick<CanvasRenderingContext2D, 'moveTo' | 'quadraticCurveTo'>,
  points: Point[],
  visibleSegments: number,
) {
  let from = points[0]
  path.moveTo(...from)
  let start = 0
  for (let i = 1; i < points.length - 1; i++) {
    const control = points[i]
    const end = i + .5
    const to = blend(control, points[i + 1], .5)
    if (visibleSegments < end) {
      // Обрезаем ту же кривую де Кастельжо, не пересчитывая уже видимую часть.
      const t = (visibleSegments - start) / (end - start)
      const partialControl = blend(from, control, t)
      const partialEnd = blend(partialControl, blend(control, to, t), t)
      path.quadraticCurveTo(...partialControl, ...partialEnd)
      break
    }
    path.quadraticCurveTo(...control, ...to)
    from = to
    start = end
    if (visibleSegments === end) break
  }
}
