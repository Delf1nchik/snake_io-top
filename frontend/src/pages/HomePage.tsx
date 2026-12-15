import { Button, Card, Notice } from '../components/UI'
import { SnakePreview } from '../components/SnakePreview'
import { useMutation, useQuery } from '@tanstack/react-query'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchProfile, logout } from '../api/auth'
import { ApiError } from '../api/client'
import { useAuthStore } from '../store/authStore'

export function HomePage() {
  const user = useAuthStore((state) => state.user)
  const token = useAuthStore((state) => state.token)
  const clear = useAuthStore((state) => state.clear)
  const [logoutError, setLogoutError] = useState<string | null>(null)
  const profile = useQuery({
    queryKey: ['profile', token],
    queryFn: () => fetchProfile(token!),
    enabled: Boolean(token),
    retry: false,
    staleTime: 30_000,
  })

  const mutation = useMutation({
    mutationFn: () => logout(token!),
    onSuccess: () => {
      setLogoutError(null)
      clear()
    },
    onError: (error) => {
      if (error instanceof ApiError && (error.status === 401 || error.status === 0)) {
        clear()
        return
      }
      setLogoutError(error instanceof Error ? error.message : 'Не удалось выйти')
    },
  })

  return <Card className="max-w-4xl lobby">
    <div className="hero">
      <div>
        <p className="eyebrow">Арена · 20 соперников</p>
        <h1>{user ? user.nickname : 'Snake.io'}</h1>
        {user ? <>
          <p>Уровень {user.level}　·　{user.xp % 100} / 100 XP</p>
          <progress value={user.xp % 100} max="100" aria-label="Опыт до следующего уровня"/>
          <Link className="btn play" to="/game-v2">▶　Играть</Link>
        </> : <>
          <p>Собирай еду, обходи соперников и расти.</p>
          <div className="flex flex-wrap gap-2 mt-6">
            <Link className="btn" to="/register">Регистрация</Link>
            <Link className="btn secondary" to="/login">Войти</Link>
          </div>
        </>}
      </div>
      <SnakePreview color="#a3e635"/>
    </div>
    {user && <>
      {profile.data && <p className="text-sm text-slate-300">Всего {user.xp} XP　·　Рекорд массы {profile.data.statistics.best_mass}</p>}
      <nav className="tiles">
        <Link to="/profile"><small>Матчи · {profile.data?.statistics.games_played ?? '—'}</small>Профиль ↗</Link>
        <Link to="/shop"><small className="balance">{user.coins} монет</small>Магазин ↗</Link>
        <Link to="/leaderboard"><small>Топ-20</small>Таблица лидеров ↗</Link>
      </nav>
      <div className="flex justify-between gap-4 items-center flex-wrap mt-6 text-xs text-slate-400">
        <span>Мышь — поворот　·　ЛКМ или пробел — ускорение</span>
        <Button className="secondary" disabled={mutation.isPending} onClick={() => mutation.mutate()}>Выйти из аккаунта</Button>
      </div>
      {profile.isError && <Notice error>Не удалось загрузить статистику</Notice>}
      {logoutError && <Notice error>{logoutError}</Notice>}
    </>}
  </Card>
}
