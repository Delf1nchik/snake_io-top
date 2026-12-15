import { useQuery } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { fetchProfile } from '../api/auth'
import { useAuthStore } from '../store/authStore'

const dateFormatter = new Intl.DateTimeFormat('ru-RU', {
  dateStyle: 'medium',
  timeStyle: 'short',
})

export function ProfilePage() {
  const token = useAuthStore((state) => state.token)
  const profile = useQuery({
    queryKey: ['profile', token],
    queryFn: () => fetchProfile(token!),
    enabled: Boolean(token),
    retry: false,
    staleTime: 30_000,
  })

  if (profile.isPending) {
    return <p className="text-sm text-lime-100/60">Загружаем профиль…</p>
  }
  if (profile.isError || !profile.data) {
    return (
      <section className="w-full max-w-3xl rounded-3xl border border-white/10 bg-[#172018]/90 p-8">
        <p className="text-sm text-rose-300">Не удалось загрузить профиль.</p>
        <Link to="/" className="mt-4 inline-block text-sm text-lime-300 hover:text-lime-200">Вернуться в меню</Link>
      </section>
    )
  }

  const { user, statistics, recent_matches: matches } = profile.data

  return (
    <section className="w-full max-w-3xl rounded-3xl border border-white/10 bg-[#172018]/90 p-6 shadow-[0_24px_80px_rgba(0,0,0,0.3)] sm:p-9">
      <Link to="/" className="text-xs font-semibold tracking-[0.18em] text-lime-300 uppercase hover:text-lime-200">
        ← Главное меню
      </Link>
      <div className="mt-5 flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="text-xs font-semibold tracking-[0.2em] text-lime-100/45 uppercase">Профиль игрока</p>
          <h1 className="mt-2 text-3xl font-semibold text-lime-50">{user.nickname}</h1>
          <p className="mt-1 text-sm text-lime-100/55">{user.email}</p>
        </div>
        <Link to="/game-v2" className="rounded-xl bg-lime-300 px-5 py-3 text-sm font-bold text-zinc-950 hover:bg-lime-200">
          Новый матч
        </Link>
      </div>

      <dl className="mt-8 grid grid-cols-2 gap-3 sm:grid-cols-4">
        <Stat label="Уровень" value={user.level} />
        <Stat label="Опыт" value={user.xp} />
        <Stat label="Монеты" value={user.coins} />
        <Stat label="Матчи" value={statistics.games_played} />
        <Stat label="Всего убийств" value={statistics.total_kills} />
        <Stat label="Лучший счёт" value={statistics.best_score} />
        <Stat label="Рекорд массы" value={statistics.best_mass} />
      </dl>

      <div className="mt-9">
        <div className="flex items-center justify-between gap-3">
          <h2 className="text-lg font-semibold text-lime-50">Последние матчи</h2>
          <span className="text-xs text-lime-100/40">10 последних результатов</span>
        </div>
        {matches.length === 0 ? (
          <p className="mt-4 rounded-2xl border border-white/8 bg-black/15 px-4 py-6 text-sm text-lime-100/55">
            Здесь появятся результаты после первого матча.
          </p>
        ) : (
          <div className="mt-4 space-y-2">
            {matches.map((match) => (
              <article key={match.id} className="grid grid-cols-2 gap-2 rounded-2xl border border-white/8 bg-black/15 px-4 py-3 sm:grid-cols-6 sm:items-center">
                <span className="col-span-2 text-xs text-lime-100/45 sm:col-span-1">
                  {dateFormatter.format(new Date(match.played_at))}
                </span>
                <Metric label="Счёт" value={match.score} />
                <Metric label="Макс. масса" value={match.max_mass} />
                <Metric label="Убийства" value={match.kills} />
                <Metric label="XP" value={match.xp_earned} />
                <Metric label="Монеты" value={match.coins_earned} />
              </article>
            ))}
          </div>
        )}
      </div>
    </section>
  )
}

function Stat({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-2xl border border-white/5 bg-black/20 px-4 py-4">
      <dt className="text-xs text-lime-100/45">{label}</dt>
      <dd className="mt-2 text-2xl font-semibold tabular-nums text-lime-50">{value.toLocaleString('ru-RU')}</dd>
    </div>
  )
}

function Metric({ label, value }: { label: string; value: number }) {
  return (
    <div>
      <span className="block text-[10px] text-lime-100/40">{label}</span>
      <span className="text-sm font-semibold tabular-nums text-lime-50">{value.toLocaleString('ru-RU')}</span>
    </div>
  )
}
