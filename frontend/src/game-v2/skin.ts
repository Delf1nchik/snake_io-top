export function tailColor(color: string) {
  return '#' + color.slice(1).replace(/../g, channel =>
    Math.round(parseInt(channel, 16) * .55).toString(16).padStart(2, '0'))
}

type Band = [color: string, width: number, dash: number[], offset: number]

// Ширина слоя в долях диаметра, длины и смещение вдоль оси тела.
// Начало пути всегда в голове. Изменение длины хвоста не меняет фазу узора.
export const patterns: Record<string, Band[]> = {
  Тигр: [['#291927', 1, [6, 12, 3, 10], -10], ['#ffe2ac', .3, [4, 27], -17]],
  Кобра: [['#083638', .72, [], 0], ['#fff0ad', 1, [3, 4, 3, 26], -13], ['#34edbe', .18, [], 0]],
  Радуга: ['#ff9442', '#ffec52', '#7bee70', '#3bdaff', '#766fff', '#df65ff']
    .map((color, i): Band => [color, 1, [18.4, 107.6], -18 * (i + 1)]),
  Киберпанк: [['#23143e', .72, [], 0], ['#ff36c8', .28, [], 0], ['#80ffff', 1, [3, 4, 2, 33], -16]],
  Камуфляж: [['#304734', 1, [16, 11, 6, 20], -12], ['#cfbc82', .65, [8, 24, 13, 17], -8],
    ['#52622c', .4, [17, 26], -20]],
  Лава: [['#44172b', .9, [23, 4, 11, 6], -12], ['#ffbe36', .43, [10, 4, 3, 8], -7],
    ['#fff398', .18, [7, 18], -8]],
  Галактика: [['#241652', .82, [], 0], ['#c561ff', .52, [17, 30], -11],
    ['#80eaff', .24, [4, 22], -7], ['#fff', .14, [2, 10, 2, 21], -16]],
  Пчела: [['#261f27', 1, [13, 15], -12]],
}

export function paintBody(ctx: CanvasRenderingContext2D, color: string, name: string | undefined,
  diameter: number, gradient?: CanvasGradient) {
  const bands = name && Object.hasOwn(patterns, name) ? patterns[name] : undefined
  ctx.lineJoin = ctx.lineCap = 'round'
  ctx.strokeStyle = bands ? color : gradient ?? color
  ctx.lineWidth = diameter
  ctx.stroke()
  if (!bands) return

  ctx.lineCap = 'butt'
  for (const [tint, width, dash, offset] of bands) {
    ctx.strokeStyle = tint
    ctx.lineWidth = diameter * width
    ctx.setLineDash(dash)
    ctx.lineDashOffset = offset
    ctx.stroke()
  }
}
