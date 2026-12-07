import { useMutation } from '@tanstack/react-query'
import { type FormEvent, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { register } from '../api/auth'
import { ApiError } from '../api/client'
import { AuthCard } from '../components/AuthCard'
import { TextField } from '../components/TextField'
import { useAuthStore } from '../store/authStore'
import type { FieldErrors } from '../types'

export function RegisterPage() {
  const navigate = useNavigate()
  const setSession = useAuthStore((state) => state.setSession)
  const [email, setEmail] = useState('')
  const [nickname, setNickname] = useState('')
  const [password, setPassword] = useState('')
  const [passwordConfirmation, setPasswordConfirmation] = useState('')
  const [formError, setFormError] = useState<string | null>(null)
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})

  const mutation = useMutation({
    mutationFn: register,
    onSuccess: (session) => {
      setSession(session.token, session.user)
      navigate('/')
    },
    onError: (error) => {
      if (error instanceof ApiError) {
        setFormError(error.fieldErrors ? null : error.message)
        setFieldErrors(error.fieldErrors ?? {})
        return
      }
      setFormError('Не удалось зарегистрироваться')
    },
  })

  function onSubmit(event: FormEvent) {
    event.preventDefault()
    setFormError(null)
    setFieldErrors({})
    mutation.mutate({
      email,
      nickname,
      password,
      password_confirmation: passwordConfirmation,
    })
  }

  return (
    <AuthCard
      title="Регистрация"
      subtitle="Ник будет виден в игре. Пароль — от 6 символов."
      footer={
        <>
          Уже есть аккаунт?{' '}
          <Link to="/login" className="text-lime-300 hover:text-lime-200">
            Войти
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
          label="Ник"
          name="nickname"
          autoComplete="username"
          required
          minLength={3}
          maxLength={20}
          value={nickname}
          error={fieldErrors.nickname?.[0]}
          onChange={(event) => setNickname(event.target.value)}
        />
        <TextField
          label="Пароль"
          name="password"
          type="password"
          autoComplete="new-password"
          required
          minLength={6}
          value={password}
          error={fieldErrors.password?.[0]}
          onChange={(event) => setPassword(event.target.value)}
        />
        <TextField
          label="Пароль ещё раз"
          name="password_confirmation"
          type="password"
          autoComplete="new-password"
          required
          minLength={6}
          value={passwordConfirmation}
          error={fieldErrors.password_confirmation?.[0]}
          onChange={(event) => setPasswordConfirmation(event.target.value)}
        />
        {formError ? <p className="text-sm text-rose-300">{formError}</p> : null}
        {fieldErrors.base?.[0] ? <p className="text-sm text-rose-300">{fieldErrors.base[0]}</p> : null}
        <button
          type="submit"
          disabled={mutation.isPending}
          className="w-full rounded-lg bg-lime-300 px-4 py-2.5 text-sm font-semibold text-zinc-950 transition hover:bg-lime-200 disabled:opacity-60"
        >
          {mutation.isPending ? 'Создаём…' : 'Создать аккаунт'}
        </button>
      </form>
    </AuthCard>
  )
}
