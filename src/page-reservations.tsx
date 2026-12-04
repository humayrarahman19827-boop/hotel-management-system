import { useEffect, useState } from 'react'
import { api } from './api'
import { Alert, useAction, useHotel } from './components'
import { Search } from './icons'
import { Empty, Person, Segmented, StatusPill, shortCode, shortDate } from './ui'
import { taka } from './text'
import type { Reservation } from './reservations'

type Row = Reservation & { guest_photo?: string | null }
const dhakaToday = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Dhaka' }).format(new Date())
const filters = [['all', 'All'], ['pending', 'Pending'], ['arrivals', 'Arriving today'], ['confirmed', 'Upcoming'], ['checked_in', 'In house'], ['checked_out', 'Past'], ['cancelled', 'Cancelled']] as const
const PAGE = 12

export function ReservationsPage() {
  const result = useHotel<Row[]>('reservation_list', { staff: true })
  const action = useAction()
  const [filter, setFilter] = useState<(typeof filters)[number][0]>('all')
  const [query, setQuery] = useState('')
  const [shown, setShown] = useState(PAGE)
  useEffect(() => setShown(PAGE), [filter, query])
  const today = dhakaToday()
  const all = result.data || []
  const arriving = (row: Row) => row.status === 'confirmed' && row.arrival <= today && row.departure > today
  const group = (row: Row) => row.status === 'cancel_requested' ? 'pending' : row.status === 'rejected' ? 'cancelled' : row.status
  const rank = (row: Row) => row.status === 'pending' || row.status === 'cancel_requested' ? 0 : arriving(row) ? 1 : row.status === 'checked_in' ? 2 : row.status === 'confirmed' ? 3 : 4
  const matches = [...all].sort((a, b) => rank(a) - rank(b) || (rank(a) === 3 ? a.arrival.localeCompare(b.arrival) : 0)).filter(row => (filter === 'all' || (filter === 'arrivals' ? arriving(row) : group(row) === filter))
    && (!query || [row.code, row.guest, row.branch].some(value => value.toLowerCase().includes(query.toLowerCase()))))
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); result.refresh() }, done)
  const checkIn = (row: Row) => { if (window.confirm('Check in ' + row.guest + '?')) void run(() => api('record_stay', { id: row.id, event: 'check_in' }), row.guest + ' checked in.') }
  const checkOut = (row: Row) => { if (window.confirm('Check out ' + row.guest + '?')) void run(() => api('record_stay', { id: row.id, event: 'check_out' }), row.guest + ' checked out.') }
  return <div className="page">
    <div className="page-top">
      <Segmented label="Reservation status" value={filter} onChange={setFilter} options={filters.map(([key, label]) => ({ key, label, count: key === 'all' ? all.length : key === 'arrivals' ? all.filter(arriving).length : all.filter(row => group(row) === key).length }))} />
      <label className="search-field"><Search size={16} aria-hidden /><input value={query} onChange={event => setQuery(event.target.value)} placeholder="Search guest or booking" aria-label="Search reservations" /></label>
    </div>
    <Alert>{result.error || action.error}</Alert>
    {result.pending && !all.length ? <p role="status">Loading reservations…</p> : !matches.length ? <Empty title="No reservations here" hint="Try another filter or search." /> : <div className="res-grid">
      {matches.slice(0, shown).map((row, i) => <article className="res-card" key={row.id} style={{ '--i': i % PAGE } as React.CSSProperties}>
        <header><Person name={row.guest} photo={row.guest_photo} sub={shortCode(row.code) + ' · ' + row.branch.replace(/^Nestora /, '')} /><StatusPill status={row.status} label={row.status === 'confirmed' ? 'Upcoming' : undefined} /></header>
        <div className="stay-row">
          <div><small>Check-in</small><b>{shortDate(row.arrival)}</b></div><span className="line" aria-hidden><i>{row.nights}N</i></span><div><small>Check-out</small><b>{shortDate(row.departure)}</b></div>
        </div>
        <div className="chips">{row.rooms.map(room => <span className="chip-room" key={room.id}>{room.category.replace(/ room$/i, '')} · {room.number}</span>)}<span className="chip-room muted">{row.guests} {row.guests === 1 ? 'guest' : 'guests'}</span></div>
        <footer><strong>{taka(row.room_total)}</strong>
          <div className="row-actions">
            {row.status === 'pending' && <><button className="button button-secondary" disabled={action.busy} onClick={() => run(() => api('reservation_admin', { id: row.id, decision: 'rejected' }), 'Reservation rejected.')}>Reject</button>
              <button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('reservation_admin', { id: row.id, decision: 'confirmed' }), 'Reservation confirmed.')}>Confirm</button></>}
            {row.status === 'confirmed' && (row.arrival <= today && row.departure > today ? <button className="button button-primary" disabled={action.busy} onClick={() => checkIn(row)}>Check in</button> : <span className="hint">{row.arrival > today ? 'Arrives ' + shortDate(row.arrival) : 'Stay ended'}</span>)}
            {row.status === 'checked_in' && <button className="button button-primary" disabled={action.busy} onClick={() => checkOut(row)}>Check out</button>}
            {row.status === 'cancel_requested' && <><button className="button button-secondary" disabled={action.busy} onClick={() => run(() => api('cancel_reservation', { id: row.id, review: true, decision: 'decline' }), 'Cancellation declined.')}>Decline</button>
              <button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('cancel_reservation', { id: row.id, review: true, decision: 'approve' }), 'Cancellation approved.')}>Approve</button></>}
          </div></footer>
      </article>)}
    </div>}
    {matches.length > shown && <div className="more"><button className="button button-secondary" onClick={() => setShown(shown + PAGE)}>Show more ({matches.length - shown})</button></div>}
  </div>
}
