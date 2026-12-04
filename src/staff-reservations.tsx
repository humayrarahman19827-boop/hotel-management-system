import { useEffect, useState } from 'react'
import { api } from './api'
import { Alert, money, readable, useAction, useHotel } from './components'
import { Search } from './icons'
import type { Reservation } from './reservations'

const statuses = ['pending', 'confirmed', 'checked_in', 'checked_out', 'cancel_requested', 'cancelled', 'rejected']
const PAGE = 12
const dhakaToday = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Dhaka' }).format(new Date())

// Front-desk reservation table: search, status filter, paging and the staff actions for each booking.
export function StaffReservations() {
  const result = useHotel<Reservation[]>('reservation_list', { staff: true })
  const action = useAction()
  const [filter, setFilter] = useState('')
  const [status, setStatus] = useState('')
  const [page, setPage] = useState(0)
  useEffect(() => setPage(0), [filter, status])
  const today = dhakaToday()
  const all = result.data || []
  const counts = Object.fromEntries(statuses.map(item => [item, all.filter(row => row.status === item).length]))
  const matches = all.filter(row => (!status || row.status === status)
    && (!filter || [row.code, row.branch, row.guest, row.status].some(value => value.toLowerCase().includes(filter.toLowerCase()))))
  const pages = Math.max(1, Math.ceil(matches.length / PAGE))
  const shown = matches.slice(page * PAGE, page * PAGE + PAGE)
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); result.refresh() }, done)
  const decide = (row: Reservation, decision: 'confirmed' | 'rejected') => run(() => api('reservation_admin', { id: row.id, decision }), 'Reservation ' + decision + '.')
  const stay = (row: Reservation) => {
    if (window.confirm('Verify the guest matches booking ' + row.code + ' and continue?')) void run(() => api('record_stay', { id: row.id, event: row.status === 'confirmed' ? 'check_in' : 'check_out' }), 'Stay updated.')
  }
  const review = (row: Reservation, decision: 'approve' | 'decline') => run(() => api('cancel_reservation', { id: row.id, review: true, decision }), 'Cancellation reviewed.')
  return <section className="panel reservations staff-table">
    <div className="panel-heading"><h2>Reservations <span className="count">{all.length}</span></h2></div>
    <div className="table-tools">
      <label className="search-field"><Search size={15} aria-hidden /><input value={filter} onChange={event => setFilter(event.target.value)} placeholder="Search name, booking ID or branch" aria-label="Search reservations" /></label>
      <div className="tabs" role="tablist" aria-label="Status">
        <button role="tab" aria-selected={!status} className={!status ? 'on' : ''} onClick={() => setStatus('')}>All</button>
        {statuses.filter(item => counts[item]).map(item => <button key={item} role="tab" aria-selected={status === item} className={status === item ? 'on' : ''} onClick={() => setStatus(item)}>{readable(item)} <small>{counts[item]}</small></button>)}
      </div>
    </div>
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {result.pending ? <p role="status">Loading reservations…</p> : !matches.length ? <p className="empty">No matching reservations.</p> : <div className="table-scroll"><table>
      <thead><tr><th scope="col">Booking</th><th scope="col">Guest</th><th scope="col">Branch</th><th scope="col">Stay</th><th scope="col">Rooms</th><th scope="col">Total</th><th scope="col">Status</th><th scope="col">Actions</th></tr></thead>
      <tbody>{shown.map(row => <tr key={row.id}>
        <td title={row.code}><b>{row.code.slice(0, 11)}</b></td><td>{row.guest}</td><td>{row.branch.replace(/^Nestora /, '')}</td>
        <td>{row.arrival} → {row.departure}<small className="sub">{row.nights} {row.nights === 1 ? 'night' : 'nights'} · {row.guests} {row.guests === 1 ? 'guest' : 'guests'}</small></td>
        <td>{row.rooms.map(room => room.category + ' ' + room.number).join(', ')}</td><td>{money(row.room_total)}</td>
        <td><span className="status">{readable(row.status)}</span></td>
        <td><div className="row-actions">
          {row.status === 'pending' && <><button className="button button-primary" disabled={action.busy} onClick={() => decide(row, 'confirmed')}>Confirm</button><button className="button button-secondary" disabled={action.busy} onClick={() => decide(row, 'rejected')}>Reject</button></>}
          {row.status === 'confirmed' && (row.arrival <= today && row.departure > today ? <button className="button button-primary" disabled={action.busy} onClick={() => stay(row)}>Check in</button>
            : <span className="hint">{row.arrival > today ? 'Arrives ' + row.arrival : 'Stay ended'}</span>)}
          {row.status === 'checked_in' && <button className="button button-primary" disabled={action.busy} onClick={() => stay(row)}>Check out</button>}
          {row.status === 'cancel_requested' && <><button className="button button-primary" disabled={action.busy} onClick={() => review(row, 'approve')}>Approve</button><button className="button button-secondary" disabled={action.busy} onClick={() => review(row, 'decline')}>Decline</button></>}
        </div></td></tr>)}</tbody></table></div>}
    {matches.length > PAGE && <nav className="pager" aria-label="Pages"><span>{page * PAGE + 1}–{Math.min(matches.length, page * PAGE + PAGE)} of {matches.length}</span>
      <button className="button button-secondary" disabled={page === 0} onClick={() => setPage(page - 1)}>Previous</button>
      <button className="button button-secondary" disabled={page >= pages - 1} onClick={() => setPage(page + 1)}>Next</button></nav>}
  </section>
}
