import { Link } from 'react-router-dom'
import type { User } from '../types'

export function LevelProgress({ user }: { user: Pick<User, 'level' | 'xp'> }) {
  return <>
    <p>Уровень {user.level}　·　{user.xp % 100} / 100 XP</p>
    <progress value={user.xp % 100} max="100" aria-label="Опыт до следующего уровня" />
  </>
}

export function LobbyNavigation({ matches, coins, local = false }: {
  matches?: number
  coins: number
  local?: boolean
}) {
  return <nav className="tiles">
    <Link to={local ? '#profile' : '/profile'} reloadDocument={local}><small>Матчи · {matches ?? '—'}</small>Профиль ↗</Link>
    <Link to={local ? '#shop' : '/shop'} reloadDocument={local}><small className="balance">{coins} монет</small>Магазин ↗</Link>
    <Link to={local ? '#leaderboard' : '/leaderboard'} reloadDocument={local}><small>Топ-20</small>Таблица лидеров ↗</Link>
  </nav>
}
