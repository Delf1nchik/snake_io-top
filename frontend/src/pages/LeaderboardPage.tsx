import { LeaderboardTable } from '../components/Leaderboard'
import { Back, Card, Loading } from '../components/UI'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { useEffect, useRef, useState } from 'react'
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
    <Card className="max-w-4xl">
      <Back/>
      <div className="mt-5 flex flex-wrap items-baseline justify-between gap-3">
        <h1 className="text-3xl font-semibold text-lime-50">Таблица лидеров</h1>
        <span role="status" className={live ? 'text-sm text-emerald-300' : 'text-sm text-lime-100/55'}>
          {live ? 'Рейтинг обновляется' : 'Подключение к обновлениям…'}
        </span>
      </div>
      {ranking.isPending && <Loading/>}
      {ranking.isError && <p className="mt-6 text-rose-300">
        Не удалось загрузить рейтинг.{' '}
        <button className="underline" onClick={() => void ranking.refetch()}>Повторить</button>
      </p>}
      {ranking.data && <LeaderboardTable entries={ranking.data} />}
    </Card>
  )
}
