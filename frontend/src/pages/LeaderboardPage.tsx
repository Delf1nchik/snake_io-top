import { useQuery, useQueryClient } from '@tanstack/react-query'
import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchLeaderboard, mergeLeaderboard, subscribeToLeaderboard, type LeaderboardEntry } from '../api/leaderboard'
import { useAuthStore } from '../store/authStore'

export function LeaderboardPage() {
  const token = useAuthStore(state => state.token)
  const client = useQueryClient()
  const pending = useRef<LeaderboardEntry[]>([])
  const [live, setLive] = useState(false)
  const ranking = useQuery({
    queryKey: ['leaderboard', token],
    enabled: Boolean(token),
    queryFn: async () => {
      const { entries } = await fetchLeaderboard(token!)
      const merged = mergeLeaderboard(entries, pending.current)
      pending.current = []
      return merged
    },
  })

  useEffect(() => {
    if (!token) return

    const key = ['leaderboard', token]
    return subscribeToLeaderboard(token, entry => {
      const state = client.getQueryState(key)
      if (!state?.data || state.fetchStatus === 'fetching') pending.current.push(entry)
      client.setQueryData<LeaderboardEntry[]>(key, existing => existing && mergeLeaderboard(existing, [entry]))
    }, () => {
      setLive(true)
      // Redis не воспроизводит уведомления, пропущенные при разрыве связи.
      void client.invalidateQueries({ queryKey: key })
    }, () => setLive(false))
  }, [client, token])

  return (
    <section className="w-full max-w-3xl rounded-3xl border border-white/10 bg-[#172018]/90 p-6 shadow-xl sm:p-9">
      <Link to="/" className="text-sm font-semibold text-lime-300 hover:text-lime-200">← Главное меню</Link>
      <div className="mt-5 flex flex-wrap items-baseline justify-between gap-3">
        <h1 className="text-3xl font-semibold text-lime-50">Таблица лидеров</h1>
        <span role="status" className={live ? 'text-sm text-emerald-300' : 'text-sm text-lime-100/55'}>
          {live ? 'Рейтинг обновляется' : 'Подключение к обновлениям…'}
        </span>
      </div>
      {ranking.isPending && <p className="mt-6 text-lime-100/60">Загружаем рейтинг…</p>}
      {ranking.isError && <p className="mt-6 text-rose-300">
        Не удалось загрузить рейтинг.{' '}
        <button className="underline" onClick={() => void ranking.refetch()}>Повторить</button>
      </p>}
      {ranking.data && <div className="mt-6 overflow-x-auto">
        <table className="w-full text-left text-sm tabular-nums">
          <thead className="text-lime-100/55">
            <tr>
              <th className="px-2 py-3" scope="col">Место</th>
              <th className="px-2 py-3" scope="col">Игрок</th>
              <th className="px-2 py-3 text-right" scope="col">Уровень</th>
              <th className="px-2 py-3 text-right" scope="col">Лучший счёт</th>
              <th className="px-2 py-3 text-right" scope="col">Убийства</th>
            </tr>
          </thead>
          <tbody>
            {ranking.data.map((entry, index) => <tr key={entry.id} className="border-t border-white/10">
              <td className="px-2 py-3 text-lime-100/65">{index + 1}</td>
              <th scope="row" className="px-2 py-3 font-semibold">{entry.nickname}</th>
              <td className="px-2 py-3 text-right">{entry.level}</td>
              <td className="px-2 py-3 text-right font-semibold text-lime-300">{entry.best_score}</td>
              <td className="px-2 py-3 text-right">{entry.total_kills}</td>
            </tr>)}
          </tbody>
        </table>
      </div>}
    </section>
  )
}
