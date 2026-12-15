import test from 'node:test'
import assert from 'node:assert/strict'
import { foodTint } from '../src/game-v2/food.ts'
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
