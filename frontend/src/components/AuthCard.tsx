import { Card, Back } from './UI'
import type { ReactNode } from 'react'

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
    <Card className="max-w-md">
      <Back/>
      <h1 className="mt-3 text-2xl font-semibold text-lime-50">{title}</h1>
      <p className="mt-1 text-sm text-lime-100/60">{subtitle}</p>
      <div className="mt-6">{children}</div>
      <div className="mt-5 text-sm text-lime-100/70">{footer}</div>
    </Card>
  )
}
