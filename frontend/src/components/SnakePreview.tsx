import { useEffect, useRef } from 'react'
import { paintBody, tailColor } from '../game-v2/skin'

export function SnakePreview({ color, name }: { color: string; name?: string }) {
  const ref = useRef<HTMLCanvasElement>(null)
  useEffect(() => {
    const ctx = ref.current!.getContext('2d')!
    ctx.save()
    ctx.scale(3, 3)
    ctx.clearRect(0, 0, 220, 104)
    const gradient = ctx.createLinearGradient(22, 74, 182, 40)
    gradient.addColorStop(0, tailColor(color))
    gradient.addColorStop(1, color)
    ctx.beginPath()
    ctx.moveTo(182, 40)
    ctx.quadraticCurveTo(182, 78, 151, 78)
    ctx.bezierCurveTo(109, 78, 141, 25, 86, 25)
    ctx.bezierCurveTo(31, 25, 72, 74, 22, 74)
    paintBody(ctx, color, name, 22, gradient)
    function dot(x: number, y: number, radius: number, fill: string) {
      ctx.fillStyle = fill
      ctx.beginPath()
      ctx.arc(x, y, radius, 0, Math.PI * 2)
      ctx.fill()
    }
    for (const x of [177.3, 186.7]) {
      dot(x, 36, 3.8, '#fff')
      dot(x, 34.75, 2.3, '#102335')
    }
    dot(182, 12, 4, '#ffd271')
    ctx.restore()
  }, [color, name])
  return <canvas ref={ref} width={660} height={312} aria-hidden="true" className="preview"/>
}
