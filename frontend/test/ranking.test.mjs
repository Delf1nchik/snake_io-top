import test from 'node:test'
import assert from 'node:assert/strict'
import { arenaRanking } from '../src/game-v2/ranking.ts'

test('top ten plus own rank, stable ties and unchanged snapshots', () => {
  const bots = Array.from({ length: 20 }, (_, i) => ({ name: String(i), mass: i + 1 }))
  const rank = mass => arenaRanking({ snake: { mass }, bots }, 'me')
  assert.deepEqual(rank(0).map(r => r.rank), [1,2,3,4,5,6,7,8,9,10,21])
  assert.equal(rank(11).length, 10)
  assert.equal(rank(11)[9].name, 'me')
  assert.equal(rank(21)[0].player, true)
  assert.equal(bots[0].mass, 1)
})
