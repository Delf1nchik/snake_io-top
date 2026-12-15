import type { FormEventHandler } from 'react'
import { Link } from 'react-router-dom'
import { AuthCard } from './AuthCard'
import { TextField } from './TextField'
import { Button, Notice } from './UI'
import type { FieldErrors } from '../types'

type AuthFormProps = {
  onSubmit: FormEventHandler<HTMLFormElement>
  pending?: boolean
  formError?: string | null
  fieldErrors?: FieldErrors
  demo?: boolean
}

export function LoginForm({ email, setEmail, password, setPassword, onSubmit, pending, formError, fieldErrors = {}, demo }: AuthFormProps & {
  email: string
  setEmail: (value: string) => void
  password: string
  setPassword: (value: string) => void
}) {
  return (
    <AuthCard
      title="Вход"
      subtitle="Сессия останется после обновления страницы."
      footer={
        <>
          Нет аккаунта?{' '}
          <Link to={demo ? '#register' : '/register'} reloadDocument={demo} className="text-lime-300 hover:text-lime-200">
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
        {formError ? <Notice error>{formError}</Notice> : null}
        <Button type="submit" disabled={pending} className="w-full">
          {pending ? 'Входим…' : 'Войти'}
        </Button>
      </form>
    </AuthCard>
  )
}

export function RegisterForm({ email, setEmail, nickname, setNickname, password, setPassword, passwordConfirmation, setPasswordConfirmation, onSubmit, pending, formError, fieldErrors = {}, demo }: AuthFormProps & {
  email: string
  setEmail: (value: string) => void
  nickname: string
  setNickname: (value: string) => void
  password: string
  setPassword: (value: string) => void
  passwordConfirmation: string
  setPasswordConfirmation: (value: string) => void
}) {
  return (
    <AuthCard
      title="Регистрация"
      subtitle="Ник будет виден в игре. Пароль — от 6 символов."
      footer={
        <>
          Уже есть аккаунт?{' '}
          <Link to={demo ? '#login' : '/login'} reloadDocument={demo} className="text-lime-300 hover:text-lime-200">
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
        {formError ? <Notice error>{formError}</Notice> : null}
        {fieldErrors.base?.[0] ? <p className="text-sm text-rose-300">{fieldErrors.base[0]}</p> : null}
        <Button type="submit" disabled={pending} className="w-full">
          {pending ? 'Создаём…' : 'Создать аккаунт'}
        </Button>
      </form>
    </AuthCard>
  )
}
