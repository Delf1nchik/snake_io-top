import { RegisterForm } from '../components/AuthForms'
import { useMutation } from '@tanstack/react-query'
import { type FormEvent, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { register } from '../api/auth'
import { ApiError } from '../api/client'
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

  return <RegisterForm email={email} setEmail={setEmail} nickname={nickname} setNickname={setNickname} password={password} setPassword={setPassword} passwordConfirmation={passwordConfirmation} setPasswordConfirmation={setPasswordConfirmation}
    onSubmit={onSubmit} pending={mutation.isPending} fieldErrors={fieldErrors} formError={formError} />
}
