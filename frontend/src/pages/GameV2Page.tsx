import { Button, Modal } from '../components/UI'
import { arenaRanking } from '../game-v2/ranking'
import { useEffect, useRef, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { GameClient } from '../game-v2/GameClient'
import type { Snapshot } from '../game-v2/motion'
import { waitForMatchResult } from '../game-v2/network'
import { useAuthStore } from '../store/authStore'
import type { MatchSummary } from '../types'

const deathLabels = {
  wall: 'Столкновение с границей арены',
  body_collision: 'Столкновение с телом соперника',
  head_collision: 'Столкновение головами',
}

export function GameV2Page() {
  const token = useAuthStore(state => state.token)
  const nickname = useAuthStore(state => state.user?.nickname ?? 'Вы')
  const [rows, setRows] = useState<ReturnType<typeof arenaRanking>>([])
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

    const client = new GameClient(canvas.current!, token, status.current!, panel.current, hud.current!,
      state => setRows(arenaRanking(state, nickname)), snapshot => {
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
  }, [nickname, token, debug, match, queryClient])

  const stats = saved.data ?? result?.result

  return <section className="fixed inset-0 z-10 bg-[#111e2c] text-slate-100">
    <canvas className="game-canvas" ref={canvas} aria-label="Управляйте змейкой движением мыши" />
    <Link to="/" className="absolute left-5 top-5 rounded-lg bg-slate-950/70 px-4 py-2 text-sm hover:bg-slate-800">← Меню</Link>
    <span ref={status} role="status" className="pointer-events-none absolute top-7 left-1/2 -translate-x-1/2 text-sm">Подключение…</span>
    <div ref={hud} className="game-hud" />
    {!result && rows.length > 0 && <aside className="arena-board" aria-label="Рейтинг арены">
      <strong>Арена <span>Масса</span></strong>
      {rows.map(row => <div key={row.rank} className={row.player ? 'mine' : ''}>
        <span>{row.rank}</span><b>{row.name}</b><span>{row.mass.toFixed(1)}</span>
      </div>)}
    </aside>}
    {debug && <pre ref={panel} className="pointer-events-none absolute bottom-5 left-5 rounded-lg bg-slate-950/80 p-3 text-xs leading-5 text-emerald-200" />}
    {result && <Modal title="Матч завершён">
        {result.death_reason && <p className="mb-2 text-sm text-slate-300">{deathLabels[result.death_reason]}</p>}
        <p className="text-3xl font-bold">Счёт {result.score}</p>
        {stats && <p className="mt-1 text-slate-300">Убийства {stats.kills} · Макс. масса {stats.max_mass}</p>}
        <p role="status" className="mt-2 text-sm text-emerald-200">
          {saved.data ? `+${saved.data.xp_earned} XP · +${saved.data.coins_earned} монет`
            : saved.data === null ? 'Проверьте награды в истории матчей позже' : 'Сохраняем результат…'}
        </p>
        <div className="mt-5 flex items-center justify-center gap-4">
          <Button autoFocus
            onClick={() => { setRows([]); setResult(undefined); setMatch(value => value + 1) }}>Играть снова</Button>
          <Link className="btn secondary" to="/">В меню</Link>
        </div>
    </Modal>}
  </section>
}
