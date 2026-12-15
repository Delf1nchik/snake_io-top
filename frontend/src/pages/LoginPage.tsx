import { LoginForm } from '../components/AuthForms'
import { useMutation } from '@tanstack/react-query'
import { type FormEvent, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { login } from '../api/auth'
import { ApiError } from '../api/client'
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

  return <LoginForm email={email} setEmail={setEmail} password={password} setPassword={setPassword}
    onSubmit={onSubmit} pending={mutation.isPending} fieldErrors={fieldErrors} formError={formError} />
}
