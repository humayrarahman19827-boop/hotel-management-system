import { useState, type ReactNode } from 'react'
import { CalendarDays, LocateFixed, Users } from 'lucide-react'
import { useNavigate, useSearchParams } from 'react-router'

export const destinations = [
  { id: 'dhaka', city: 'Dhaka', name: 'Nestora City House', image: '/images/dhaka.webp', alt: 'A contemporary brick hotel set among trees', description: 'A quiet address in the heart of the city.' },
  { id: 'cox-bazar', city: 'Cox’s Bazar', name: 'Nestora Bay House', image: '/images/bay.webp', alt: 'A palm-lined hotel pool overlooking the bay', description: 'Sea air, long afternoons, and the Bay of Bengal.' },
  { id: 'sylhet', city: 'Sylhet', name: 'Nestora Tea Estate', image: '/images/sylhet.webp', alt: 'A hotel terrace amid green tea hills', description: 'Slow mornings above the tea gardens.' },
]

export function localDate(date = new Date()) {
  return [date.getFullYear(), String(date.getMonth() + 1).padStart(2, '0'), String(date.getDate()).padStart(2, '0')].join('-')
}

export function nextDate(day: string) {
  const date = new Date(day + 'T12:00:00')
  date.setDate(date.getDate() + 1)
  return localDate(date)
}

export function Field({ label, icon, tone, children }: { label: string; icon: ReactNode; tone: string; children: ReactNode }) {
  return <label className="hero-field"><strong>{label}</strong><span className="hero-control">{children}<i className={'field-icon ' + tone}>{icon}</i></span></label>
}

export function SearchForm({ branches = destinations }: { branches?: { id: string; city: string }[] }) {
  const navigate = useNavigate()
  const [query] = useSearchParams()
  const today = localDate()
  const [arrival, setArrival] = useState(query.get('from') || '')
  const [departure, setDeparture] = useState(query.get('to') || '')
  const [destination, setDestination] = useState(query.get('location') || '')
  const openPicker = (input: HTMLInputElement) => { try { input.showPicker() } catch { /* unsupported */ } }
  return <form id="book" className="hero-search stays-search" onSubmit={event => {
    event.preventDefault()
    const values = new URLSearchParams()
    for (const key of ['budget', 'category', 'capacity', 'edit']) {
      const value = query.get(key)
      if (value) values.set(key, value)
    }
    new FormData(event.currentTarget).forEach((value, key) => { if (value) values.set(key, String(value)) })
    navigate('/stays?' + values.toString())
  }}>
    <Field label="Location" tone="yellow" icon={<LocateFixed size={17} aria-hidden="true" />}>
      <select name="location" value={destination} onChange={event => setDestination(event.target.value)}><option value="">All destinations</option>{branches.map(d => <option value={d.id} key={d.id}>{d.city}, Bangladesh</option>)}</select>
    </Field>
    <Field label="Guest" tone="blue" icon={<Users size={17} aria-hidden="true" />}>
      <select name="guests" defaultValue={query.get('guests') || '2'}>{Array.from({ length: 12 }, (_, i) => <option key={i + 1} value={i + 1}>{i + 1} {i === 0 ? 'Person' : 'People'}</option>)}</select>
    </Field>
    <Field label="Check In" tone="lavender" icon={<CalendarDays size={17} aria-hidden="true" />}>
      <input name="from" type="date" required min={today} value={arrival} onClick={event => openPicker(event.currentTarget)} onChange={event => {
        setArrival(event.target.value)
        if (event.target.value && departure && departure <= event.target.value) setDeparture(nextDate(event.target.value))
      }} />
    </Field>
    <Field label="Check Out" tone="green" icon={<CalendarDays size={17} aria-hidden="true" />}>
      <input name="to" type="date" required min={nextDate(arrival || today)} value={departure} onClick={event => openPicker(event.currentTarget)} onChange={event => setDeparture(event.target.value)} />
    </Field>
    <button className="hero-submit" type="submit">Find a room</button>
  </form>
}
