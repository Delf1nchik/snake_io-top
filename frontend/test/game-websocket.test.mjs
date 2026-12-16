import test from 'node:test'
import assert from 'node:assert/strict'
import { deflateSync } from 'node:zlib'
import { GameTransport } from '../src/game-v2/network.ts'

class Socket {
  static OPEN = 1
  readyState = 1
  bufferedAmount = 0
  sent = []

  constructor(url, protocols) {
    this.url = url.href
    this.protocols = protocols
    Socket.instances.push(this)
  }

  send(data) { this.sent.push(JSON.parse(data)) }

  close() {
    this.readyState = 3
    this.onclose?.()
  }

  receive(data) {
    return this.onmessage?.({ data: JSON.stringify({ identifier: this.sent[0]?.identifier, ...data }) })
  }

  async confirm() {
    await this.receive({ type: 'welcome' })
    await this.receive({ type: 'confirm_subscription' })
  }

  frame(tick, room_id = 'test') {
    return this.receive({ message: { snapshot: JSON.stringify({ room_id, tick }) } })
  }
}

async function setup(t) {
  const timers = new Map()
  const controller = new AbortController()
  const paths = [], snapshots = [], saved = [], failures = []
  const originals = { WebSocket, fetch }
  Socket.instances = []
  globalThis.WebSocket = Socket
  globalThis.window = {
    location: { href: 'https://test.example/game-v2' },
    setTimeout(fn, delay) { timers.set(fn, delay); return fn },
    clearTimeout(fn) { timers.delete(fn) },
  }
  globalThis.fetch = async path => {
    paths.push(path)
    return Response.json({ room_id: 'test' })
  }
  t.after(() => {
    controller.abort()
    Object.assign(globalThis, originals)
    delete globalThis.window
  })
  const transport = new GameTransport('jwt', controller.signal, {
    snapshot: state => snapshots.push(state.tick),
    saved: result => saved.push(result),
    failed: code => { failures.push(code); controller.abort() },
    offline: () => {},
  })
  await transport.start()
  const socket = Socket.instances[0]
  return { transport, controller, socket, snapshots, timers, paths, saved, failures }
}

test('WSS, JWT protocol, sync, compressed snapshots and input use one channel', async t => {
  const { transport, socket, snapshots, paths } = await setup(t)
  assert.equal(socket.url, 'wss://test.example/cable')
  assert.deepEqual(socket.protocols, ['actioncable-v1-json', 'bearer.jwt'])
  await socket.confirm()
  assert.deepEqual(JSON.parse(socket.sent[0].identifier), { channel: 'GameV2Channel', room_id: 'test' })
  assert.equal(JSON.parse(socket.sent[1].data).action, 'sync')
  assert.equal(transport.input(0, 1, true), false)
  const deflate = deflateSync(JSON.stringify({ tick: 5, room_id: 'test' })).toString('base64')
  await socket.receive({ message: { deflate } })
  assert.deepEqual(JSON.parse(socket.sent.at(-1).data), { action: 'ack', tick: 5 })
  await socket.frame(4)
  await socket.frame(5)
  await socket.frame(6, 'other')
  assert.deepEqual(snapshots, [5])
  socket.bufferedAmount = 50
  assert.equal(transport.input(1, 2, true), false)
  socket.bufferedAmount = 0
  assert.equal(transport.input(2, 3, true), true)
  assert.deepEqual(JSON.parse(socket.sent.at(-1).data), { action: 'input', angle: 2, sequence: 3, boost: true })
  assert.deepEqual(paths, ['/api/v2/game/start'])
})

test('reconnect discards the old socket, restores final result and cleans up', async t => {
  const { transport, controller, socket, snapshots, timers, paths, saved } = await setup(t)
  await socket.confirm()
  await socket.frame(1)
  socket.close()
  assert.equal(transport.input(0, 2, true), false)
  assert.equal(timers.size, 1)
  const [retry] = timers.keys()
  timers.delete(retry)
  retry()
  const next = Socket.instances[1]
  await next.confirm()
  await socket.frame(2)
  await next.receive({ message: { snapshot: '{"room_id":"test","tick":3,"death_reason":"wall"}' } })
  assert.equal(transport.input(0, 2, true), false)
  await next.receive({ message: { saved: { xp_earned: 3 } } })
  assert.deepEqual(snapshots, [1, 3])
  assert.deepEqual(saved, [{ xp_earned: 3 }])
  controller.abort()
  transport.leave()
  transport.leave()
  assert.deepEqual(paths, ['/api/v2/game/start', '/api/v2/game/test/leave'])
  assert.equal(next.sent.at(-1).command, 'unsubscribe')
  assert.equal(next.onmessage, null)
  assert.equal(next.onclose, null)
  assert.equal(timers.size, 0)
})

test('missing snapshots trigger a single retry even if Cable keeps pinging', async t => {
  const { controller, socket, timers } = await setup(t)
  await socket.confirm()
  await socket.frame(10)
  const [watch] = timers.keys()
  await socket.receive({ type: 'ping', identifier: undefined })
  assert.ok(timers.has(watch))
  watch()
  assert.deepEqual([...timers.values()], [250])
  controller.abort()
  assert.equal(timers.size, 0)
})

test('rejection closes the channel without retries or HTTP fallback', async t => {
  const { socket, timers, failures, paths } = await setup(t)
  await socket.receive({ type: 'welcome' })
  await socket.receive({ type: 'reject_subscription' })
  assert.deepEqual(failures, [404])
  assert.equal(timers.size, 0)
  assert.deepEqual(paths, ['/api/v2/game/start'])
})
