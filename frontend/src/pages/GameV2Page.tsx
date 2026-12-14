import { useEffect, useRef, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { GameClient } from '../game-v2/GameClient'
import type { Snapshot } from '../game-v2/motion'
import { useAuthStore } from '../store/authStore'

export function GameV2Page() {
  const token = useAuthStore(state => state.token)
  const canvas = useRef<HTMLCanvasElement>(null)
  const status = useRef<HTMLSpanElement>(null)
  const panel = useRef<HTMLPreElement>(null)
  const hud = useRef<HTMLDivElement>(null)
  const [params] = useSearchParams()
  const debug = params.get('debug') === '1'
  const [match, setMatch] = useState(0)
  const [result, setResult] = useState<Snapshot>()

  useEffect(() => {
    const client = new GameClient(canvas.current!, token!, status.current!, panel.current, hud.current!, setResult)
    client.start()
    return () => client.stop()
  }, [token, debug, match])

  return <section className="fixed inset-0 z-10 bg-[#111e2c] text-slate-100">
    <canvas className="game-canvas" ref={canvas} aria-label="Управляйте змейкой движением мыши" />
    <Link to="/" className="absolute left-5 top-5 rounded-lg bg-slate-950/70 px-4 py-2 text-sm hover:bg-slate-800">← Меню</Link>
    <span ref={status} role="status" className="pointer-events-none absolute top-7 left-1/2 -translate-x-1/2 text-sm">Подключение…</span>
    <div ref={hud} className="pointer-events-none absolute right-4 bottom-5 rounded-lg bg-slate-950/80 px-3 py-2 text-sm tabular-nums" />
    {debug && <pre ref={panel} className="pointer-events-none absolute bottom-5 left-5 rounded-lg bg-slate-950/80 p-3 text-xs leading-5 text-emerald-200" />}
    {result && <div className="absolute inset-0 grid place-items-center bg-slate-950/65">
      <div className="rounded-2xl bg-slate-900 p-7 text-center shadow-xl" role="dialog" aria-labelledby="match-result">
        <h1 id="match-result" className="text-xl font-semibold">Матч завершён</h1>
        <p className="mt-2 text-slate-300">Счёт {result.score}</p>
        <div className="mt-5 flex items-center justify-center gap-4">
          <button autoFocus className="rounded-lg bg-emerald-300 px-4 py-2 font-semibold text-slate-950"
            onClick={() => { setResult(undefined); setMatch(value => value + 1) }}>Играть снова</button>
          <Link className="px-2 py-2 text-slate-100" to="/">В меню</Link>
        </div>
      </div>
    </div>}
  </section>
}
