import { useMutation } from '@tanstack/react-query'
import { type FormEvent, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { login } from '../api/auth'
import { ApiError } from '../api/client'
import { AuthCard } from '../components/AuthCard'
import { TextField } from '../components/TextField'
import { useAuthStore } from '../store/authStore'
import type { FieldErrors } from '../types'

export function LoginPage() {
  const navigate = useNavigate()
  const setSession = useAuthStore((state) => state.setSession)
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [formError, setFormError] = useState<string | null>(null)
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})

  const mutation = useMutation({
    mutationFn: login,
    onSuccess: (session) => {
      setSession(session.token, session.user)
      navigate('/')
    },
    onError: (error) => {
      if (error instanceof ApiError) {
        setFormError(error.message)
        setFieldErrors(error.fieldErrors ?? {})
        return
      }
      setFormError('Не удалось войти')
    },
  })

  function onSubmit(event: FormEvent) {
    event.preventDefault()
    setFormError(null)
    setFieldErrors({})
    mutation.mutate({ email, password })
  }

  return (
    <AuthCard
      title="Вход"
      subtitle="Сессия останется после обновления страницы."
      footer={
        <>
          Нет аккаунта?{' '}
          <Link to="/register" className="text-lime-300 hover:text-lime-200">
            Регистрация
          </Link>
        </>
      }
    >
      <form className="space-y-4" onSubmit={onSubmit}>
        <TextField
          label="Email"
          name="email"
          type="email"
          autoComplete="email"
          required
          value={email}
          error={fieldErrors.email?.[0]}
          onChange={(event) => setEmail(event.target.value)}
        />
        <TextField
          label="Пароль"
          name="password"
          type="password"
          autoComplete="current-password"
          required
          minLength={6}
          value={password}
          error={fieldErrors.password?.[0]}
          onChange={(event) => setPassword(event.target.value)}
        />
        {formError ? <p className="text-sm text-rose-300">{formError}</p> : null}
        <button
          type="submit"
          disabled={mutation.isPending}
          className="w-full rounded-lg bg-lime-300 px-4 py-2.5 text-sm font-semibold text-zinc-950 transition hover:bg-lime-200 disabled:opacity-60"
        >
          {mutation.isPending ? 'Входим…' : 'Войти'}
        </button>
      </form>
    </AuthCard>
  )
}
