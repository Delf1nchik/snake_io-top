import { Card, Loading } from '../components/UI'
import { useQuery } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { fetchProfile } from '../api/auth'
import { useAuthStore } from '../store/authStore'

import { ProfileView } from '../components/ProfileView'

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
    return <Loading/>
  }
  if (profile.isError || !profile.data) {
    return (
      <Card className="max-w-4xl">
        <p className="text-sm text-rose-300">Не удалось загрузить профиль.</p>
        <Link to="/" className="mt-4 inline-block text-sm text-lime-300 hover:text-lime-200">Вернуться в меню</Link>
      </Card>
    )
  }

  return <ProfileView profile={profile.data} action={<Link to="/game-v2" className="btn">Новый матч</Link>} />
}
