import { ShopPage } from './pages/ShopPage'
import type { ReactNode } from 'react'
import { Link, Navigate, Route, Routes } from 'react-router-dom'
import { useAuthStore } from './store/authStore'
import { HomePage } from './pages/HomePage'
import { LoginPage } from './pages/LoginPage'
import { LeaderboardPage } from './pages/LeaderboardPage'
import { GamePage } from './pages/GamePage'
import { GameV2Page } from './pages/GameV2Page'
import { ProfilePage } from './pages/ProfilePage'
import { RegisterPage } from './pages/RegisterPage'
import { UiKitPage } from './pages/UiKitPage'

export default function App() {
  return (
    <div className="min-h-screen text-lime-50">
      <div className="relative mx-auto flex min-h-screen w-full max-w-7xl flex-col px-4 py-6 sm:px-6 sm:py-8">
        <header className="mb-10 flex items-center justify-between">
          <Link to="/" className="brand"><i/>snake<span>.io</span></Link>
          <SessionBadge />
        </header>
        <main className="flex flex-1 items-start justify-center">
          <Routes>
            <Route path="/" element={<HomePage />} />
            <Route path="/ui-kit" element={<UiKitPage />} />
            <Route path="/login" element={<GuestOnly><LoginPage /></GuestOnly>} />
            <Route path="/register" element={<GuestOnly><RegisterPage /></GuestOnly>} />
            <Route path="/game" element={<AuthenticatedOnly><GamePage /></AuthenticatedOnly>} />
            <Route path="/game-v2" element={<AuthenticatedOnly><GameV2Page /></AuthenticatedOnly>} />
            <Route path="/shop" element={<AuthenticatedOnly><ShopPage /></AuthenticatedOnly>} />
            <Route path="/profile" element={<AuthenticatedOnly><ProfilePage /></AuthenticatedOnly>} />
            <Route path="/leaderboard" element={<AuthenticatedOnly><LeaderboardPage /></AuthenticatedOnly>} />
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </main>
      </div>
    </div>
  )
}

function AuthenticatedOnly({ children }: { children: ReactNode }) {
  const user = useAuthStore((state) => state.user)
  if (!user) return <Navigate to="/login" replace />
  return children
}

function SessionBadge() {
  const user = useAuthStore((state) => state.user)
  return (
    <span className="rounded-full border border-white/10 px-3 py-1 text-xs text-lime-100/80">
      {user ? `${user.nickname} · ур. ${user.level}` : 'гость'}
    </span>
  )
}

function GuestOnly({ children }: { children: ReactNode }) {
  const user = useAuthStore((state) => state.user)
  if (user) return <Navigate to="/" replace />
  return children
}
