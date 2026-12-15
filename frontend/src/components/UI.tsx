import { useEffect, useRef, type ComponentProps, type ReactNode } from 'react'
import { Link } from 'react-router-dom'

export function Button({ className = '', ...props }: ComponentProps<'button'>) {
  return <button className={'btn ' + className} {...props} />
}

export function Card({ children, className = '' }: { children: ReactNode; className?: string }) {
  return <section className={'panel ' + className}>{children}</section>
}

export function Back() {
  return <Link className="btn secondary" to="/">← Главное меню</Link>
}

export function CoinBalance({ coins }: { coins?: number }) {
  return <b className="balance">{coins ?? '—'} монет</b>
}

export function Notice({ children, error = false }: { children: ReactNode; error?: boolean }) {
  return <p role={error ? 'alert' : 'status'} className={'notice ' + (error ? 'error' : '')}>{children}</p>
}

export function Loading() {
  return <p className="loading" role="status">Загрузка…</p>
}

export function Modal({ title, children, close }: { title: string; children: ReactNode; close?: () => void }) {
  const ref = useRef<HTMLDialogElement>(null)
  useEffect(() => {
    const dialog = ref.current!
    dialog.showModal()
    return () => dialog.close()
  }, [])
  return <dialog ref={ref} aria-label={title} onCancel={event => { event.preventDefault(); close?.() }}>
    <Card><h2 className="text-2xl font-bold mb-4">{title}</h2>{children}</Card>
  </dialog>
}
