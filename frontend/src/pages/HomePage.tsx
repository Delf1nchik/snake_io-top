import { useMutation } from '@tanstack/react-query'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { logout } from '../api/auth'
import { ApiError } from '../api/client'
import { useAuthStore } from '../store/authStore'

export function HomePage() {
  const user = useAuthStore((state) => state.user)
  const token = useAuthStore((state) => state.token)
  const clear = useAuthStore((state) => state.clear)
  const [logoutError, setLogoutError] = useState<string | null>(null)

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
    <section className="mx-auto w-full max-w-lg rounded-2xl border border-white/10 bg-[#1a2216]/90 p-6">
      <p className="text-xs font-semibold tracking-[0.2em] text-lime-300 uppercase">Аккаунт</p>
      {user ? (
        <>
          <h1 className="mt-3 text-3xl font-semibold text-lime-50">Вы вошли</h1>
          <p className="mt-2 text-sm text-lime-100/70">
            Сессия хранится в браузере. Обновление страницы не разлогинивает.
          </p>
          <dl className="mt-6 grid grid-cols-2 gap-3 text-sm">
            <Stat label="Ник" value={user.nickname} />
            <Stat label="Email" value={user.email} />
            <Stat label="Опыт" value={String(user.xp)} />
            <Stat label="Монеты" value={String(user.coins)} />
          </dl>
          {logoutError ? <p className="mt-4 text-sm text-rose-300">{logoutError}</p> : null}
          <button
            type="button"
            onClick={() => mutation.mutate()}
            disabled={mutation.isPending}
            className="mt-6 rounded-lg border border-white/15 px-4 py-2.5 text-sm font-semibold text-lime-50 hover:bg-white/5 disabled:opacity-60"
          >
            {mutation.isPending ? 'Выходим…' : 'Выйти'}
          </button>
        </>
      ) : (
        <>
          <h1 className="mt-3 text-3xl font-semibold text-lime-50">Вы не вошли</h1>
          <p className="mt-2 text-sm text-lime-100/70">
            Создайте аккаунт или войдите, чтобы сессия сохранилась в этом браузере.
          </p>
          <div className="mt-6 flex gap-3">
            <Link
              to="/register"
              className="rounded-lg bg-lime-300 px-4 py-2.5 text-sm font-semibold text-zinc-950 hover:bg-lime-200"
            >
              Регистрация
            </Link>
            <Link
              to="/login"
              className="rounded-lg border border-white/15 px-4 py-2.5 text-sm font-semibold text-lime-50 hover:bg-white/5"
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
