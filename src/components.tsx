import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import { api } from './api'
import { SiteFooter, SiteHeader } from './chrome'
import { toast } from './ui'

export function Page({ title, children }: { title: string; children: ReactNode }) {
  return <div className="landing-site portal-site"><SiteHeader /><main id="content" className="page shell"><h1>{title}</h1>{children}</main><SiteFooter /></div>
}

export function Alert({ children, success = false }: { children?: ReactNode; success?: boolean }) {
  return children ? <p className={success ? 'notice success' : 'notice'} role={success ? 'status' : 'alert'}>{children}</p> : null
}

export function useAction() {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [message, setMessage] = useState('')
  return { busy, error, message, run: async (action: () => Promise<void>, done = '') => {
    if (busy) return
    setBusy(true)
    setError('')
    setMessage('')
    try { await action(); setMessage(done); if (done) toast(done) }
    catch (failure) { setError(failure instanceof Error ? failure.message : 'Please try again.') }
    finally { setBusy(false) }
  } }
}

export function useHotel<T>(action: string, payload: Record<string, unknown> = {}, enabled = true) {
  const [data, setData] = useState<T>()
  const [error, setError] = useState('')
  const [pending, setPending] = useState(enabled)
  const [version, setVersion] = useState(0)
  const key = JSON.stringify(payload)
  useEffect(() => {
    if (!enabled) return
    let live = true
    setPending(true)
    setError('')
    api<T>(action, JSON.parse(key)).then(result => {
      if (live) setData(result)
    }).catch(failure => {
      if (live) { setError(failure.message); setData(undefined) }
    }).finally(() => {
      if (live) setPending(false)
    })
    return () => { live = false }
  }, [action, key, enabled, version])
  return { data, error, pending, refresh: () => setVersion(current => current + 1) }
}

export function formValues(event: FormEvent<HTMLFormElement>) {
  event.preventDefault()
  return Object.fromEntries(new FormData(event.currentTarget).entries()) as Record<string, string>
}

export const money = (amount: number) => new Intl.NumberFormat('en-BD', { style: 'currency', currency: 'BDT', maximumFractionDigits: 2 }).format(amount)
export const readable = (name: string) => name.replaceAll('_', ' ').replace(/^./, value => value.toUpperCase())