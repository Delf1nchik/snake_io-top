import { useEffect, useRef, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { GameClient } from '../game-v2/GameClient'
import type { Snapshot } from '../game-v2/motion'
import { waitForMatchResult } from '../game-v2/network'
import { useAuthStore } from '../store/authStore'
import type { MatchSummary } from '../types'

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
  const queryClient = useQueryClient()
  const saved = useQuery<MatchSummary | null>({ queryKey: ['game-v2-result', token, result?.room_id], enabled: false })

  useEffect(() => {
    if (!token) return

    const client = new GameClient(canvas.current!, token, status.current!, panel.current, hud.current!, snapshot => {
      setResult(snapshot)
      // Дожидаемся записи и обновляем профиль даже при быстром выходе в меню.
      const key = ['game-v2-result', token, snapshot.room_id]
      void waitForMatchResult(snapshot.room_id, token).then(
        savedMatch => {
          queryClient.setQueryData(key, savedMatch)
          void queryClient.invalidateQueries({ queryKey: ['profile', token] })
        },
        () => queryClient.setQueryData(key, null),
      )
    })
    client.start()
    return () => client.stop()
  }, [token, debug, match, queryClient])

  const stats = saved.data ?? result?.result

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
        {stats && <p className="mt-1 text-slate-300">Убийства {stats.kills} · Макс. масса {stats.max_mass}</p>}
        <p role="status" className="mt-2 text-sm text-emerald-200">
          {saved.data ? `+${saved.data.xp_earned} XP · +${saved.data.coins_earned} монет`
            : saved.data === null ? 'Проверьте награды в истории матчей позже' : 'Сохраняем результат…'}
        </p>
        <div className="mt-5 flex items-center justify-center gap-4">
          <button autoFocus className="rounded-lg bg-emerald-300 px-4 py-2 font-semibold text-slate-950"
            onClick={() => { setResult(undefined); setMatch(value => value + 1) }}>Играть снова</button>
          <Link className="px-2 py-2 text-slate-100" to="/">В меню</Link>
        </div>
      </div>
    </div>}
  </section>
}
