import { Camera, CanvasRenderer } from '../src/game-v2/CanvasRenderer.ts'
import { InputController } from '../src/game-v2/network.ts'
import test from 'node:test'
import assert from 'node:assert/strict'
import { SnapshotBuffer, RenderClock, PlayerPrediction, interpolate } from '../src/game-v2/motion.ts'
import { traceBody } from '../src/game-v2/bodyCurve.ts'
import { botLabel, interpolateBots } from '../src/game-v2/bots.ts'

test('bot movement and length interpolate only within one generation', () => {
  const first = snapshot(1)
  const second = snapshot(2)
  first.bots = [{...first.snake, id: 1, generation: 1, role: 'cautious', radius: 19}]
  second.bots = [{...second.snake, id: 1, generation: 1, length: 128.8, body: [...second.snake.body, [-118.4, 0]]}]
  const draw = time => interpolateBots([first, second], time, [0, 0], 800, 600)
  second.bots[0].radius = 19.1
  assert.equal(draw(75)[0].radius, 19.05)
  assert.ok(Math.abs(draw(75)[0].contour[0][0] - 7.8) < .001)
  assert.equal(draw(75)[0].role, 'cautious')
  assert.equal(draw(75)[0].length, 127.4)
  second.bots[0].generation++
  assert.equal(draw(75)[0].radius, 19)
  assert.equal(draw(75)[0].contour[0][0], 5.2)
  assert.equal(draw(100)[0].contour[0][0], 10.4)
  second.bots = []
  assert.deepEqual(draw(100), [])
  assert.deepEqual(interpolateBots([first], 50, [2000, 2000], 800, 600), [])
})

test('bot label uses the server role and keeps older snapshots readable', () => {
  const roles = [
    ['aggressor', 'Агрессор', '#ff8585'], ['cautious', 'Осторожный', '#7dd3fc'],
    ['gatherer', 'Собиратель', '#86efac'], ['explorer', 'Исследователь', '#d8a8ff'],
  ]
  for (const [role, title, color] of roles) {
    assert.deepEqual(botLabel('Иней', role), { text: 'Иней · ' + title, color })
  }
  assert.equal(botLabel('Иней').text, 'Иней')
})

test('clips a rounded tail without changing the existing curve as length crosses a segment boundary', () => {
  const points = [[0, 0], [14, 0], [26, 7], [33, 19], [33, 33], [27, 46]]
  function draw(length) {
    const curves = []
    traceBody({ moveTo() {}, quadraticCurveTo: (...args) => curves.push(args) }, points, length)
    return curves
  }
  const before = draw(2.999)
  const after = draw(3.001)
  assert.deepEqual(before.slice(0, -1), after.slice(0, -1))
  assert.ok(Math.hypot(before.at(-1)[2] - after.at(-1)[2], before.at(-1)[3] - after.at(-1)[3]) < .04)
  assert.deepEqual(draw(2.5), draw(2.501).slice(0, -1))
})

function snapshot(tick, angle = 0) {
  return {
    room_id: 'a', tick, time_ms: tick * 50, ack_sequence: tick - 1,
    boost_multiplier: 1.9, boost_cost: 2, min_mass: 10, max_segments: 64, segment_spacing: 14, tail_growth_rate: 56,
    snake: {angle, radius: 11, mass: 20, boosting: false, length: 126, body: Array.from({length: 10}, (_, i) => [tick * 5.2 - i * 14, 0])},
  }
}

test('zoom eases both ways and mouse angles stay relative to the CSS center', t => {
  const camera = new Camera()
  const canvas = new EventTarget()
  canvas.getBoundingClientRect = () => ({ left: 13, top: 17, width: 800, height: 600 })
  const controller = new AbortController()
  globalThis.window = new EventTarget()
  globalThis.document = new EventTarget()
  t.after(() => {
    controller.abort()
    delete globalThis.window
    delete globalThis.document
  })
  const input = new InputController(canvas, controller.signal)
  camera.follow([700, 1000], 11, 0)
  assert.equal(camera.zoom, 1)
  for (let time = 16; time <= 2400; time += 16) {
    const before = camera.zoom
    camera.follow([700 + time / 10, 1000], 24, time)
    assert.ok(camera.zoom < before && before - camera.zoom < .02)
    canvas.dispatchEvent(Object.assign(new Event('pointermove'), {
      clientX: 413 + 120 * camera.zoom, clientY: 317 - 90 * camera.zoom,
    }))
    assert.ok(Math.abs(input.angle - Math.atan2(-90, 120)) < 1e-10)
  }
  assert.ok(camera.zoom > .63 && camera.zoom < .64)
  const before = camera.zoom
  camera.follow([940, 1000], 11, 2416)
  assert.ok(camera.zoom > before && camera.zoom < before + .02)
})

test('full body remains visible and radius follows the server without a jump', () => {
  const buffer = new SnapshotBuffer()
  const player = new PlayerPrediction()
  const clock = new RenderClock()
  for (const tick of [1, 2]) {
    const frame = snapshot(tick)
    frame.max_segments = 80
    frame.snake.length = 1106
    frame.snake.radius = tick === 1 ? 24 : 23.9
    frame.snake.body = Array.from({ length: 80 }, (_, i) => [tick * 5.2 - i * 14, 0])
    buffer.push(frame, tick * 50)
    player.update(buffer, clock, tick * 50)
    assert.equal(player.body.length, 80)
    assert.ok(Math.abs(player.body[0][0] - player.body.at(-1)[0] - 1106) < 1e-6)
  }
  assert.ok(player.radius < 24 && player.radius > 23.9)
})

test('rejects repeated, reordered and foreign snapshots and bounds history', () => {
  const buffer = new SnapshotBuffer()
  for (let i = 0; i < 50; i++) assert.ok(buffer.push(snapshot(i), i * 50))
  assert.equal(buffer.frames.length, 32)
  assert.equal(buffer.push(snapshot(48), 4000), false)
  assert.equal(buffer.push(snapshot(49), 4000), false)
  assert.equal(buffer.push({...snapshot(51), room_id: 'b'}, 4000), false)
  assert.equal(buffer.received, 2450)
})

test('interpolates missing ticks and turns across zero by the shorter arc', () => {
  const pose = interpolate([snapshot(1, -0.1), snapshot(3, 2 * Math.PI + 0.1)], 100)
  assert.ok(Math.abs(pose.x - 10.4) < 1e-8)
  assert.ok(Math.abs(pose.angle) < 1e-8)
  assert.equal(interpolate([snapshot(1)], 800).x, 5.2 + 104 * .18)
})

test('limits extrapolation and recovers after a suspended tab', () => {
  const buffer = new SnapshotBuffer()
  const clock = new RenderClock()
  buffer.push(snapshot(2), 0)
  clock.advance(0, buffer)
  assert.equal(clock.time, 0)
  assert.equal(clock.advance(400, buffer).frozen, true)
  assert.equal(clock.exhaustions, 1)
  buffer.push(snapshot(42), 2000)
  assert.equal(clock.advance(2000, buffer).reset, true)
  assert.equal(clock.time, 2000)
})

test('turns immediately and bounds correction, displacement and body spacing through jitter', () => {
  const player = new PlayerPrediction()
  const buffer = new SnapshotBuffer()
  const clock = new RenderClock()
  buffer.push(snapshot(1), 0)
  player.update(buffer, clock, 0)
  player.sent(3)
  for (let t = 10; t <= 1500; t += 10) {
    if (t % 150 === 0) buffer.push(snapshot(t / 50 + 1), t)
    const [x, y] = player.body[0]
    player.update(buffer, clock, t, t < 300 ? 1 : 0)
    if (t === 10) assert.ok(player.body[0][1] > 0)
    const distance = Math.hypot(player.body[0][0] - x, player.body[0][1] - y)
    assert.ok(distance > .67 && distance < 1.41)
    assert.ok(player.correction <= .361)
    for (let i = 1; i < 10; i++) {
      const [a, b] = player.body[i]
      const [c, d] = player.body[i - 1]
      assert.ok(Math.hypot(a - c, b - d) <= 14.001)
    }
  }
  assert.ok(Math.abs(player.body[0][1]) < 1)
})

test('a stale snapshot after a pause never rewinds the player', () => {
  const player = new PlayerPrediction()
  const buffer = new SnapshotBuffer()
  const clock = new RenderClock()
  buffer.push(snapshot(1), 0)
  player.update(buffer, clock, 0)
  player.update(buffer, clock, 40)
  const head = player.body[0]
  player.update(buffer, clock, 2000)
  assert.deepEqual(player.body[0], head)
  buffer.push(snapshot(41), 2010)
  player.update(buffer, clock, 2010)
  assert.deepEqual(player.body[0], snapshot(41).snake.body[0])
})

test('predicts a held boost and extends a new segment gradually from the tail', () => {
  const player = new PlayerPrediction()
  const clock = new RenderClock()
  const buffer = new SnapshotBuffer()
  buffer.push(snapshot(1), 0)
  player.update(buffer, clock, 0)
  const initialHead = player.body[0][0]
  player.update(buffer, clock, 10, 0, true)
  assert.ok(player.body[0][0] - initialHead > 1.6)

  const grown = snapshot(2)
  grown.snake.body.push([grown.snake.body.at(-1)[0] - 14, 0])
  grown.snake.length = 140
  buffer.push(grown, 50)
  player.update(buffer, clock, 50, 0, false)
  assert.equal(player.body.length, 11)
  const gap = player.body.at(-2)[0] - player.body.at(-1)[0]
  assert.ok(Math.abs(gap - 2.24) < .001)

  const depleted = snapshot(3)
  depleted.snake.mass = depleted.min_mass
  buffer.push(depleted, 100)
  const before = player.body[0][0]
  player.update(buffer, clock, 100, 0, true)
  assert.ok(player.body[0][0] - before < 7.01)
})

test('grows a continuous tail across whole segment boundaries', () => {
  const player = new PlayerPrediction()
  const clock = new RenderClock()
  const buffer = new SnapshotBuffer()
  const frame = snapshot(1)
  buffer.push(frame, 0)
  player.update(buffer, clock, 0)
  for (let t = 10; t <= 400; t += 10) {
    if (t % 50 === 0) {
      const state = snapshot(t / 50 + 1)
      state.snake.length = 154
      buffer.push(state, t)
    }
    const tailOffset = player.body[0][0] - player.body.at(-1)[0]
    player.update(buffer, clock, t)
    const added = player.body[0][0] - player.body.at(-1)[0] - tailOffset
    assert.ok(added >= -1e-8 && added <= .560001)
  }
  assert.ok(player.body.length > 11)
})

test('a terminal snapshot stops prediction even after a long pause', () => {
  const player = new PlayerPrediction()
  const clock = new RenderClock()
  const buffer = new SnapshotBuffer()
  buffer.push(snapshot(1), 0)
  player.update(buffer, clock, 0)
  const head = player.body[0]
  buffer.push({...snapshot(51), death_reason: 'wall'}, 2500)
  player.update(buffer, clock, 2500, 1, true)
  assert.deepEqual(player.body[0], head)
  assert.equal(player.correction, 0)
})

test('a delayed bot can look clear at the instant of server contact and the final frame uses one snapshot', () => {
  const prior = snapshot(1)
  const terminal = { ...snapshot(3), death_reason: 'body_collision' }
  const bot = x => ({
    ...prior.snake, id: 1, generation: 1, name: 'Иней', role: 'gatherer',
    color: '#abc123', body: Array.from({ length: 10 }, (_, i) => [x, 200 + i * 14]),
  })
  // За 100 мс ускоренный бот сдвигается на 19,76 единицы.
  prior.bots = [bot(459.76)]
  terminal.bots = [bot(440)]
  terminal.snake.body[0] = [418, 200]
  terminal.snake.radius = 11
  terminal.food = []
  terminal.width = 1000
  terminal.height = 600
  const frames = [prior, terminal]
  assert.ok(interpolateBots(frames, prior.time_ms, [418, 200], 800, 600)[0].contour[0][0] - 418 > 22)
  assert.equal(terminal.bots[0].body[0][0] - 418, 22)

  const labels = []
  const context = new Proxy({
    fillText: (...args) => labels.push(args),
    canvas: { clientWidth: 800, clientHeight: 600, width: 800, height: 600 },
  }, { get: (target, key) => target[key] ?? (() => {}) })
  const renderer = new CanvasRenderer({ getContext: () => context })
  const oldDpr = globalThis.devicePixelRatio
  globalThis.devicePixelRatio = 1
  try {
    renderer.draw({ body: [[416, 200]] }, terminal, frames, prior.time_ms)
    assert.equal(renderer.camera.x, 418)
    assert.deepEqual(labels, [['Иней · Собиратель', 440, 183]])
  } finally {
    globalThis.devicePixelRatio = oldDpr
  }
})

test('smoothing pulls a body bend inward relative to the server capsule axis', () => {
  const turn = 14 * Math.PI / 180
  const dx = 14 * Math.cos(turn)
  const dy = 14 * Math.sin(turn)
  const curves = []
  traceBody({ moveTo() {}, quadraticCurveTo: (...args) => curves.push(args) },
    [[-2 * dx, 2 * dy], [-dx, dy], [0, 0], [dx, dy], [2 * dx, 2 * dy]], 3)
  // Серверная ось содержит вершину (0, 0). Середина квадратичной
  // кривой между (-dx/2, dy/2) и (dx/2, dy/2) лежит выше на dy/4.
  const [cx, cy, x, y] = curves[1]
  assert.deepEqual([cx, cy, x, y], [0, 0, dx / 2, dy / 2])
  const visualGapAtTangency = dy / 4
  assert.ok(visualGapAtTangency > .84 && visualGapAtTangency < .85)
})
