// Shared building blocks for the staff dashboard: people, status pills, segmented filters, slide-over drawers, toasts.
import { useEffect, useState, useSyncExternalStore, type ReactNode } from 'react'
import { readable } from './text'

const palette = ['#4a4cf5', '#0d9488', '#ea580c', '#7c3aed', '#be185d', '#0369a1']
const initialsOf = (name: string) => name.split(/\s+/).filter(Boolean).map(part => part[0]).join('').slice(0, 2).toUpperCase() || '?'

export function Avatar({ name, photo, size = 36 }: { name: string; photo?: string | null; size?: number }) {
  const [failed, setFailed] = useState(false)
  const tint = palette[[...name].reduce((sum, char) => sum + char.charCodeAt(0), 0) % palette.length]
  return photo && !failed
    ? <img className="avatar" src={photo} alt="" width={size} height={size} loading="lazy" referrerPolicy="no-referrer" onError={() => setFailed(true)} style={{ width: size, height: size }} />
    : <span className="avatar initials" aria-hidden style={{ width: size, height: size, background: tint, fontSize: size * .36 }}>{initialsOf(name)}</span>
}

export function Person({ name, photo, sub, size = 38 }: { name: string; photo?: string | null; sub?: ReactNode; size?: number }) {
  return <span className="person"><Avatar name={name} photo={photo} size={size} /><span className="person-text"><b>{name}</b>{sub && <small>{sub}</small>}</span></span>
}

export const shortCode = (code: string) => '#' + code.replace(/^RM-/, '').slice(0, 6)
export const shortDate = (day: string) => new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric', timeZone: 'UTC' }).format(new Date(day + 'T12:00:00Z'))

const tones: Record<string, string> = {
  pending: 'amber', submitted: 'amber', open: 'amber', requested: 'amber', new: 'amber', dirty: 'amber', cancel_requested: 'orange',
  confirmed: 'indigo', scheduled: 'indigo', accepted: 'indigo', assigned: 'indigo', ordered: 'indigo', in_progress: 'indigo', preparing: 'indigo', cleaning: 'indigo', out_for_delivery: 'indigo',
  checked_in: 'green', delivered: 'green', completed: 'green', done: 'green', resolved: 'green', received: 'green', clean: 'green', present: 'green',
  checked_out: 'gray', closed: 'gray',
  cancelled: 'red', rejected: 'red', declined: 'red', absent: 'red', urgent: 'red', high: 'orange', late: 'amber', leave: 'amber',
}
export function StatusPill({ status, label }: { status: string; label?: string }) {
  return <span className={'pill ' + (tones[status] || 'gray')}>{label || readable(status)}</span>
}

export function Segmented<T extends string>({ value, onChange, options, label }: { value: T; onChange: (value: T) => void; options: { key: T; label: string; count?: number }[]; label: string }) {
  return <div className="tabs" role="tablist" aria-label={label}>{options.map(option => <button key={option.key} role="tab" aria-selected={value === option.key} className={value === option.key ? 'on' : ''} onClick={() => onChange(option.key)}>
    {option.label}{option.count !== undefined && <small>{option.count}</small>}</button>)}</div>
}

export function Empty({ title, hint }: { title: string; hint?: string }) {
  return <div className="empty-state"><b>{title}</b>{hint && <p>{hint}</p>}</div>
}

export function Drawer({ open, onClose, title, children }: { open: boolean; onClose: () => void; title: string; children: ReactNode }) {
  const [mounted, setMounted] = useState(open)
  const [shown, setShown] = useState(false)
  useEffect(() => {
    if (open) { setMounted(true); const frame = requestAnimationFrame(() => setShown(true)); return () => cancelAnimationFrame(frame) }
    setShown(false)
    const timer = setTimeout(() => setMounted(false), 260)
    return () => clearTimeout(timer)
  }, [open])
  useEffect(() => {
    if (!open) return
    const close = (event: KeyboardEvent) => { if (event.key === 'Escape') onClose() }
    document.addEventListener('keydown', close)
    return () => document.removeEventListener('keydown', close)
  }, [open, onClose])
  if (!mounted) return null
  return <div className={'drawer-layer' + (shown ? ' shown' : '')}>
    <button className="drawer-scrim" aria-label="Close panel" onClick={onClose} tabIndex={-1} />
    <aside className="drawer" role="dialog" aria-modal="true" aria-label={title}>
      <header><h2>{title}</h2><button className="icon-button" aria-label="Close" onClick={onClose}>×</button></header>
      <div className="drawer-body">{children}</div>
    </aside>
  </div>
}

// ---- toasts ---------------------------------------------------------------------
type ToastItem = { id: number; text: string }
let toasts: ToastItem[] = []
const listeners = new Set<() => void>()
const publish = () => listeners.forEach(listener => listener())
export function toast(text: string) {
  const id = Date.now() + Math.random()
  toasts = [...toasts, { id, text }].slice(-3)
  publish()
  setTimeout(() => { toasts = toasts.filter(item => item.id !== id); publish() }, 3200)
}
export function ToastHost() {
  const list = useSyncExternalStore(callback => { listeners.add(callback); return () => { listeners.delete(callback) } }, () => toasts)
  return <div className="toast-host" role="status" aria-live="polite">{list.map(item => <div className="toast" key={item.id}><i aria-hidden>✓</i>{item.text}</div>)}</div>
}

export function download(filename: string, text: string, type = 'text/csv') {
  const url = URL.createObjectURL(new Blob([text], { type }))
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  document.body.appendChild(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}
export const csv = (rows: (string | number)[][]) => rows.map(line => line.map(cell => '"' + String(cell).replaceAll('"', '""') + '"').join(',')).join('\n')
