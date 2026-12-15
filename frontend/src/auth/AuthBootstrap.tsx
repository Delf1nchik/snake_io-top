import { useQuery } from '@tanstack/react-query'
import { useEffect, type ReactNode } from 'react'
import { useMatch } from 'react-router-dom'
import { fetchProfile } from '../api/auth'
import { useAuthStore } from '../store/authStore'

export function AuthBootstrap({ children }: { children: ReactNode }) {
  const publicKit = useMatch('/ui-kit') !== null
  const token = useAuthStore((state) => state.token)
  const setUser = useAuthStore((state) => state.setUser)
  const clear = useAuthStore((state) => state.clear)

  const profile = useQuery({
    queryKey: ['profile', token],
    queryFn: () => fetchProfile(token!),
    enabled: Boolean(token) && !publicKit,
    retry: false,
  })

  useEffect(() => {
    if (!token || publicKit) return
    if (profile.data) setUser(profile.data.user)
    if (profile.isError) clear()
  }, [token, publicKit, profile.data, profile.isError, setUser, clear])

  const ready = useAuthStore((state) => state.ready)
  if (!ready && !publicKit) {
    return (
      <div className="grid min-h-screen place-items-center text-sm text-lime-100/70">
        Проверяем сессию…
      </div>
    )
  }

  return children
}
