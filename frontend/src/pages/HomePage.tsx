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

  return (
    <section className="mx-auto w-full max-w-3xl rounded-3xl border border-white/10 bg-[#172018]/90 p-6 shadow-[0_24px_80px_rgba(0,0,0,0.3)] sm:p-9">
      <p className="text-xs font-semibold tracking-[0.22em] text-lime-300 uppercase">Главное меню</p>
      {user ? (
        <>
          <div className="mt-3 flex flex-wrap items-end justify-between gap-4">
            <div>
              <h1 className="text-3xl font-semibold text-lime-50 sm:text-4xl">Привет, {user.nickname}</h1>
              <p className="mt-2 text-sm text-lime-100/65">Тренируйся на арене и собирай массу.</p>
            </div>
            <Link
              to="/game-v2"
              className="rounded-xl bg-lime-300 px-6 py-3 text-sm font-bold text-zinc-950 shadow-[0_8px_24px_rgba(163,230,53,0.16)] transition hover:-translate-y-0.5 hover:bg-lime-200"
            >
              Играть
            </Link>
          </div>
          <dl className="mt-8 grid grid-cols-2 gap-3 sm:grid-cols-4">
            <Stat label="Опыт" value={String(user.xp)} />
            <Stat label="Монеты" value={String(user.coins)} />
            <Stat label="Матчи" value={String(profile.data?.statistics.games_played ?? 0)} />
            <Stat label="Рекорд массы" value={String(profile.data?.statistics.best_mass ?? 0)} />
          </dl>
          <div className="mt-6 flex flex-wrap items-center gap-3">
            <Link
              to="/profile"
              className="rounded-xl border border-lime-200/20 px-4 py-2.5 text-sm font-semibold text-lime-50 transition hover:border-lime-200/45 hover:bg-white/5"
            >
              Профиль и статистика
            </Link>
            <Link to="/leaderboard" className="rounded-xl border border-lime-200/20 px-4 py-2.5 text-sm font-semibold text-lime-50 hover:bg-white/5">
              Таблица лидеров
            </Link>
            <span className="text-xs text-lime-100/40">Сессия сохраняется после обновления страницы.</span>
          </div>
          {profile.isError ? <p className="mt-3 text-sm text-rose-300">Не удалось загрузить статистику.</p> : null}
          {logoutError ? <p className="mt-4 text-sm text-rose-300">{logoutError}</p> : null}
          <button
            type="button"
            onClick={() => mutation.mutate()}
            disabled={mutation.isPending}
            className="mt-6 text-xs text-lime-100/45 transition hover:text-lime-100/80 disabled:opacity-60"
          >
            {mutation.isPending ? 'Выходим…' : 'Выйти из аккаунта'}
          </button>
        </>
      ) : (
        <>
          <h1 className="mt-3 text-3xl font-semibold text-lime-50 sm:text-4xl">Займи место на арене</h1>
          <p className="mt-2 max-w-xl text-sm leading-6 text-lime-100/65">
            Создай аккаунт, чтобы сохранять опыт, результаты матчей и свой рекорд.
          </p>
          <div className="mt-6 flex gap-3">
            <Link
              to="/register"
              className="rounded-xl bg-lime-300 px-5 py-3 text-sm font-bold text-zinc-950 hover:bg-lime-200"
            >
              Регистрация
            </Link>
            <Link
              to="/login"
              className="rounded-xl border border-white/15 px-5 py-3 text-sm font-semibold text-lime-50 hover:bg-white/5"
            >
              Войти
            </Link>
          </div>
        </>
      )}
    </section>
  )
}

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className="rounded-xl bg-black/25 px-3 py-3">
      <dt className="text-xs text-lime-100/50">{label}</dt>
      <dd className="mt-1 truncate font-medium text-lime-50">{value}</dd>
    </div>
  )
}
