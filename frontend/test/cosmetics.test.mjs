import test from 'node:test'
import assert from 'node:assert/strict'
import { FoodRenderer, foodTint } from '../src/game-v2/food.ts'
import { paintBody, patterns } from '../src/game-v2/skin.ts'
import { CanvasRenderer } from '../src/game-v2/CanvasRenderer.ts'

test('boost fades per snake and resets on respawn', () => {
  const renderer = new CanvasRenderer({ getContext: () => ({}) })
  assert.equal(renderer.intensity(1, 1, false, 0), 0)
  assert.equal(renderer.intensity(1, 1, true, 80), .5)
  assert.equal(renderer.intensity(1, 1, true, 160), 1)
  assert.equal(renderer.intensity(1, 1, false, 240), .5)
  assert.equal(renderer.intensity(1, 2, false, 250), 0)
  assert.equal(renderer.intensity(0, 0, false, 250), 0)
})

test('food palettes are stable and drops inherit the owner color', () => {
  for (const mass of [2, 4, 8, 16]) {
    assert.notEqual(foodTint(1, mass), foodTint(2, mass))
    assert.equal(foodTint(1, mass), foodTint(1, mass))
  }
  assert.equal(foodTint(1, 10, 'player', '#aabbcc'), '#aabbcc')
  assert.equal(foodTint(2, 10, '#112233', '#aabbcc'), '#112233')
})

test('only expiring food fades and opacity is restored after each draw', () => {
  const renderer = new FoodRenderer()
  for (const key of ['#abcdef:9:drop', '#ffffff:3:trail', '#60d6ff:4', '#abcdef:8:drop']) {
    renderer.sprites.set(key, {})
  }
  const alpha = []
  const ctx = { globalAlpha: 1, drawImage() { alpha.push(this.globalAlpha) } }
  const map = { food: [
    [1, 0, 0, 9, 20, '#abcdef', null, 60_000],
    [2, 0, 0, 3, 0.4, '#ffffff', 1],
    [0, 0, 0, 4, 2],
    [3, 0, 0, 8, 20, '#abcdef'],
  ] }
  for (const [time, expected] of [[58_000, [1, 1, 1, 1]], [59_000, [.5, 1, 1, 1]], [60_000, [1, 1, 1]]]) {
    renderer.draw(ctx, map, '#abcdef', 0, 0, 800, 600, time)
    assert.deepEqual(alpha.splice(0), expected)
    assert.equal(ctx.globalAlpha, 1)
  }
})

test('different repeatable patterns keep the original body width and a fixed phase', () => {
  function strokes(name) {
    const layers = []
    paintBody({
      setLineDash(dash) { this.dash = dash },
      stroke() { layers.push([this.strokeStyle, this.lineWidth, this.dash, this.lineDashOffset]) },
    }, '#abc123', name, 22)
    return layers
  }
  assert.equal(strokes('Океан').length, 1)
  const signatures = new Set()
  for (const name of Object.keys(patterns)) {
    const layers = strokes(name)
    assert.ok(layers.length > 1)
    assert.deepEqual(layers, strokes(name))
    assert.ok(layers.every(([,width]) => width > 0 && width <= 22))
    signatures.add(JSON.stringify(layers))
  }
  assert.equal(signatures.size, 8)
})
