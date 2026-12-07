import type { InputHTMLAttributes } from 'react'

type TextFieldProps = InputHTMLAttributes<HTMLInputElement> & {
  label: string
  error?: string
}

export function TextField({ label, error, id, ...props }: TextFieldProps) {
  const fieldId = id ?? props.name
  return (
    <label className="block" htmlFor={fieldId}>
      <span className="mb-1.5 block text-xs font-semibold tracking-wide text-lime-100/70 uppercase">
        {label}
      </span>
      <input
        id={fieldId}
        className="w-full rounded-lg border border-white/10 bg-black/30 px-3 py-2.5 text-sm text-lime-50 outline-none transition focus:border-lime-300/70"
        {...props}
      />
      {error ? <span className="mt-1 block text-xs text-rose-300">{error}</span> : null}
    </label>
  )
}
