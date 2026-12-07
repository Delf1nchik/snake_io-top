import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useCallback, useEffect, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { fetchGameState, sendGameInput, startGame } from '../api/game'
import { ApiError } from '../api/client'
import { GameCanvas } from '../components/GameCanvas'
import { useAuthStore } from '../store/authStore'
import type { GameSession } from '../types'

export function GamePage() {
  const navigate = useNavigate()
  const queryClient = useQueryClient()
  const clearSession = useAuthStore((state) => state.clear)
  const token = useAuthStore((state) => state.token)
  const [session, setSession] = useState<GameSession | null>(null)
  const [startError, setStartError] = useState<string | null>(null)
  const [inputError, setInputError] = useState<string | null>(null)
  const [pollError, setPollError] = useState<string | null>(null)
  const startRequested = useRef(false)
  const latestInput = useRef<{ angle: number; boost: boolean } | null>(null)
  const inputInFlight = useRef(false)

  const startMutation = useMutation({
    mutationFn: startGame,
    retry: false,
    onSuccess: (nextSession) => {
      setStartError(null)
      setSession(nextSession)
      queryClient.setQueryData(['game', nextSession.room_id], nextSession)
    },
    onError: (error) => {
      setStartError(error instanceof Error ? error.message : 'Не удалось начать матч')
    },
  })

  const start = startMutation.mutate
  useEffect(() => {
    if (startRequested.current) return
    startRequested.current = true
    start()
  }, [start])

  const gameQuery = useQuery({
    queryKey: ['game', session?.room_id],
    queryFn: fetchGameState,
    enabled: false,
    initialData: session ?? undefined,
    staleTime: Infinity,
  })
  const gameSession = gameQuery.data ?? session
  const snapshot = gameSession?.state
  const isDead = Boolean(snapshot && (snapshot.is_dead || snapshot.status !== 'running'))
  const player = snapshot?.snakes.find((snake) => snake.type === 'player')
  const leaderboard = snapshot
    ? [...snapshot.snakes].filter((snake) => snake.alive).sort((a, b) => b.mass - a.mass).slice(0, 5)
    : []

  useEffect(() => {
    if (isDead) void queryClient.invalidateQueries({ queryKey: ['profile', token] })
  }, [isDead, queryClient, token])

  useEffect(() => {
    const roomId = session?.room_id
    if (!roomId || isDead) return

    let stopped = false
    let timeoutId: number | undefined

    // Следующий опрос запускается сразу после ответа (или через остаток 50 мс),
    // поэтому задержка HTTP больше не прибавляется к интервалу TanStack Query.
    const poll = async () => {
      const requestStartedAt = performance.now()
      try {
        const nextSession = await fetchGameState()
        if (stopped) return

        queryClient.setQueryData(['game', roomId], nextSession)
        setPollError(null)
      } catch (error) {
        if (error instanceof ApiError && error.status === 401) {
          stopped = true
          clearSession()
          navigate('/login', { replace: true })
          return
        }

        if (error instanceof ApiError && error.status < 500 && error.status !== 409) {
          setPollError(error.message)
        } else {
          setPollError('Связь с сервером прервалась, переподключаемся…')
        }
      } finally {
        if (!stopped) {
          const waitMs = Math.max(0, 50 - (performance.now() - requestStartedAt))
          timeoutId = window.setTimeout(() => void poll(), waitMs)
        }
      }
    }

    void poll()
    return () => {
      stopped = true
      if (timeoutId !== undefined) window.clearTimeout(timeoutId)
    }
  }, [session?.room_id, isDead, queryClient, clearSession, navigate])

  const queueInput = useCallback((angle: number, boost: boolean) => {
    latestInput.current = { angle, boost }
  }, [])

  useEffect(() => {
    if (!session) return
    const timer = window.setInterval(() => {
      const input = latestInput.current
      if (!input || inputInFlight.current) return

      latestInput.current = null
      inputInFlight.current = true
      void sendGameInput(input)
        .then(() => setInputError(null))
        .catch((error: unknown) => {
          if (error instanceof ApiError && error.status === 401) {
            clearSession()
            navigate('/login', { replace: true })
            return
          }
          if (error instanceof ApiError && error.status < 500 && error.status !== 409) {
            setInputError(error.message)
          }
        })
        .finally(() => {
          inputInFlight.current = false
        })
    }, 50)

    return () => window.clearInterval(timer)
  }, [session, clearSession, navigate])

  if (!snapshot) {
    return (
      <section className="mx-auto w-full max-w-xl rounded-3xl border border-white/10 bg-[#172018]/90 p-8 text-center">
        <div className="mx-auto h-9 w-9 animate-spin rounded-full border-2 border-lime-200/20 border-t-lime-300" />
        <h1 className="mt-5 text-xl font-semibold text-lime-50">Готовим арену</h1>
        <p className="mt-2 text-sm text-lime-100/55">Подключаем ботов и расставляем еду.</p>
        {startError ? <p className="mt-4 text-sm text-rose-300">{startError}</p> : null}
        <Link to="/" className="mt-5 inline-block text-sm text-lime-300 hover:text-lime-200">Вернуться в меню</Link>
      </section>
    )
  }

  return (
    <section className="w-full max-w-6xl">
      <div className="mb-4 flex items-center justify-between gap-3">
        <div>
          <p className="text-[10px] font-semibold tracking-[0.2em] text-lime-300 uppercase">Snake.io · арена</p>
          <h1 className="mt-1 text-lg font-semibold text-lime-50">Матч с ботами</h1>
        </div>
        <Link to="/" className="rounded-xl border border-white/10 px-4 py-2 text-xs font-semibold text-lime-100/70 hover:bg-white/5">
          В меню
        </Link>
      </div>

      <div className="relative h-[min(74vh,760px)] min-h-[430px] overflow-hidden rounded-3xl border border-lime-100/10 bg-[#0b110d] shadow-[0_30px_90px_rgba(0,0,0,0.42)]">
        <GameCanvas snapshot={snapshot} onInput={queueInput} />

        <div className="pointer-events-none absolute left-4 top-4 flex gap-2 sm:left-6 sm:top-6">
          <HudStat label="Счёт" value={player?.score ?? 0} />
          <HudStat label="Масса" value={player?.mass ?? 0} />
          <HudStat label="Убийства" value={player?.kills ?? 0} />
        </div>

        <aside className="pointer-events-none absolute right-4 top-4 w-40 rounded-2xl border border-white/10 bg-[#101810]/80 p-3 backdrop-blur sm:right-6 sm:top-6 sm:w-48">
          <h2 className="text-[10px] font-bold tracking-[0.18em] text-lime-100/55 uppercase">Топ арены</h2>
          <ol className="mt-2 space-y-2">
            {leaderboard.map((snake, index) => (
              <li key={snake.id} className="flex items-center gap-2 text-xs">
                <span className="w-4 text-right text-lime-100/35">{index + 1}</span>
                <span className="h-2 w-2 rounded-full" style={{ backgroundColor: snake.color }} />
                <span className={`min-w-0 flex-1 truncate ${snake.type === 'player' ? 'font-bold text-lime-200' : 'text-lime-50/75'}`}>
                  {snake.nickname}
                </span>
                <span className="tabular-nums text-lime-100/55">{snake.mass}</span>
              </li>
            ))}
          </ol>
        </aside>

        <div className="pointer-events-none absolute bottom-4 left-1/2 -translate-x-1/2 rounded-full border border-white/10 bg-black/35 px-4 py-2 text-center text-[10px] text-lime-100/65 backdrop-blur sm:bottom-6 sm:text-xs">
          Веди мышь или палец · удерживай для ускорения · пробел — ускорение
        </div>

        {inputError || (pollError && !isDead) ? (
          <p className="pointer-events-none absolute bottom-16 left-1/2 -translate-x-1/2 rounded-lg bg-rose-950/85 px-3 py-2 text-xs text-rose-200">
            {inputError ?? pollError}
          </p>
        ) : null}

        {isDead ? (
          <div className="absolute inset-0 grid place-items-center bg-black/60 p-4 backdrop-blur-sm">
            <div className="w-full max-w-sm rounded-3xl border border-white/10 bg-[#172018]/95 p-7 text-center shadow-2xl">
              <p className="text-xs font-bold tracking-[0.22em] text-rose-300 uppercase">Матч завершён</p>
              <h2 className="mt-3 text-3xl font-semibold text-lime-50">Хороший забег!</h2>
              <p className="mt-2 text-sm text-lime-100/55">Результат сохранится в профиле.</p>
              <div className="mt-6 grid grid-cols-3 gap-2">
                <HudStat label="Счёт" value={player?.score ?? 0} />
                <HudStat label="Масса" value={player?.max_mass ?? 0} />
                <HudStat label="Убийства" value={player?.kills ?? 0} />
              </div>
              {startError ? <p className="mt-4 text-sm text-rose-300">{startError}</p> : null}
              <button
                type="button"
                onClick={() => startMutation.mutate()}
                disabled={startMutation.isPending}
                className="mt-6 w-full rounded-xl bg-lime-300 px-4 py-3 text-sm font-bold text-zinc-950 transition hover:bg-lime-200 disabled:opacity-60"
              >
                {startMutation.isPending ? 'Запускаем…' : 'Играть снова'}
              </button>
              <Link to="/" className="mt-4 inline-block text-sm text-lime-100/60 hover:text-lime-100">
                В меню
              </Link>
            </div>
          </div>
        ) : null}
      </div>
    </section>
  )
}

function HudStat({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-xl border border-white/10 bg-[#101810]/85 px-3 py-2 backdrop-blur">
      <dt className="text-[9px] text-lime-100/50">{label}</dt>
      <dd className="mt-0.5 text-sm font-bold tabular-nums text-lime-50">{value.toLocaleString('ru-RU')}</dd>
    </div>
  )
}
