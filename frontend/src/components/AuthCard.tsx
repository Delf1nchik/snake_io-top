import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'

export function AuthCard({
  title,
  subtitle,
  children,
  footer,
}: {
  title: string
  subtitle: string
  children: ReactNode
  footer: ReactNode
}) {
  return (
    <div className="mx-auto w-full max-w-md rounded-2xl border border-white/10 bg-[#1a2216]/90 p-6 shadow-[0_20px_60px_rgba(0,0,0,0.35)]">
      <Link to="/" className="text-xs font-semibold tracking-[0.2em] text-lime-300 uppercase">
        Snake.io
      </Link>
      <h1 className="mt-3 text-2xl font-semibold text-lime-50">{title}</h1>
      <p className="mt-1 text-sm text-lime-100/60">{subtitle}</p>
      <div className="mt-6">{children}</div>
      <div className="mt-5 text-sm text-lime-100/70">{footer}</div>
    </div>
  )
}
