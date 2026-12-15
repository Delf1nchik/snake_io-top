import type { Ref } from 'react'
import type { arenaRanking } from '../game-v2/ranking'
import type { Snapshot } from '../game-v2/motion'
import type { MatchSummary } from '../types'
import { Link } from 'react-router-dom'
import { Button, Modal } from './UI'

const deathLabels = {
  wall: 'Столкновение с границей арены',
  body_collision: 'Столкновение с телом соперника',
  head_collision: 'Столкновение головами',
}

export function GameHud({ elementRef, label }: { elementRef?: Ref<HTMLDivElement>; label?: string }) {
  return <div ref={elementRef} className="game-hud">{label}</div>
}

export function ArenaBoard({ rows }: { rows: ReturnType<typeof arenaRanking> }) {
  return <aside className="arena-board" aria-label="Рейтинг арены">
      <strong>Арена <span>Масса</span></strong>
      {rows.map(row => <div key={row.rank} className={row.player ? 'mine' : ''}>
        <span>{row.rank}</span><b>{row.name}</b><span>{row.mass.toFixed(1)}</span>
      </div>)}
    </aside>
}

export function MatchEnd({ result, saved, onReplay, onMenu, onClose }: {
  result: Pick<Snapshot, 'score' | 'death_reason' | 'result'>
  saved?: MatchSummary | null
  onReplay: () => void
  onMenu?: () => void
  onClose?: () => void
}) {
  const stats = saved ?? result.result
  return <Modal title="Матч завершён" close={onClose}>
        {result.death_reason && <p className="mb-2 text-sm text-slate-300">{deathLabels[result.death_reason]}</p>}
        <p className="text-3xl font-bold">Счёт {result.score}</p>
        {stats && <p className="mt-1 text-slate-300">Убийства {stats.kills} · Макс. масса {stats.max_mass}</p>}
        <p role="status" className="mt-2 text-sm text-emerald-200">
          {saved ? `+${saved.xp_earned} XP · +${saved.coins_earned} монет`
            : saved === null ? 'Проверьте награды в истории матчей позже' : 'Сохраняем результат…'}
        </p>
        <div className="mt-5 flex items-center justify-center gap-4">
          <Button autoFocus
            onClick={onReplay}>Играть снова</Button>
          {onMenu ? <Button className="secondary" onClick={onMenu}>В меню</Button>
            : <Link className="btn secondary" to="/">В меню</Link>}
        </div>
    </Modal>
}

export function HudStat({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-xl border border-white/10 bg-[#101810]/85 px-3 py-2 backdrop-blur">
      <dt className="text-[9px] text-lime-100/50">{label}</dt>
      <dd className="mt-0.5 text-sm font-bold tabular-nums text-lime-50">{value.toLocaleString('ru-RU')}</dd>
    </div>
  )
}
