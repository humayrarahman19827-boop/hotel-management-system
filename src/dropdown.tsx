// Custom dropdown that replaces the browser's native select list.
import { useEffect, useRef, useState, type KeyboardEvent } from 'react'
import { Avatar } from './ui'

export type Option = { value: string; label: string; photo?: string | null }

export function Dropdown({ value, onChange, options, label, placeholder = 'Select', className = '' }: { value: string; onChange: (value: string) => void; options: Option[]; label: string; placeholder?: string; className?: string }) {
  const [open, setOpen] = useState(false)
  const [active, setActive] = useState(-1)
  const root = useRef<HTMLDivElement>(null)
  const current = options.find(option => option.value === value)
  useEffect(() => {
    if (!open) return
    const away = (event: MouseEvent) => { if (!root.current?.contains(event.target as Node)) setOpen(false) }
    document.addEventListener('mousedown', away)
    return () => document.removeEventListener('mousedown', away)
  }, [open])
  const choose = (option: Option) => { onChange(option.value); setOpen(false) }
  const keys = (event: KeyboardEvent) => {
    if (event.key === 'Escape') setOpen(false)
    else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') { event.preventDefault(); setOpen(true); setActive(index => (index + (event.key === 'ArrowDown' ? 1 : -1) + options.length) % options.length) }
    else if (event.key === 'Enter' && open && active >= 0) { event.preventDefault(); choose(options[active]) }
  }
  return <div className={'dropdown ' + className + (open ? ' open' : '')} ref={root} onKeyDown={keys}>
    <button type="button" className="dropdown-trigger" aria-haspopup="listbox" aria-expanded={open} aria-label={label} onClick={() => { setOpen(!open); setActive(options.findIndex(option => option.value === value)) }}>
      {current?.photo !== undefined && <Avatar name={current.label} photo={current.photo} size={22} />}
      <span>{current ? current.label : placeholder}</span>
      <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden><path d="m6 9 6 6 6-6" /></svg>
    </button>
    {open && <ul className="dropdown-menu" role="listbox" aria-label={label}>{options.map((option, index) =>
      <li key={option.value} role="option" aria-selected={option.value === value} className={(option.value === value ? 'on ' : '') + (index === active ? 'active' : '')} onMouseEnter={() => setActive(index)} onClick={() => choose(option)}>
        {option.photo !== undefined && <Avatar name={option.label} photo={option.photo} size={24} />}<span>{option.label}</span>
        {option.value === value && <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden><path d="m5 12 5 5L20 7" /></svg>}</li>)}</ul>}
  </div>
}
