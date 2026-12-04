import { useState } from 'react'
import { Link } from 'react-router'
import { api } from './api'
import { Alert, money, readable, useAction, useHotel } from './components'

export type Reservation = {
  id: string
  code: string
  guest: string
  guest_id: string
  branch: string
  branch_id: string
  arrival: string
  departure: string
  guests: number
  nights: number
  room_total: number
  status: string
  checked_in_at?: string
  checked_out_at?: string
  rooms: { id: string; category: string; number: string; nightly_rate: number }[]
}

export function ReservationList({ staff = false }: { staff?: boolean }) {
  const result = useHotel<Reservation[]>('reservation_list', { staff })
  const action = useAction()
  const [filter, setFilter] = useState('')
  const matches = (result.data || []).filter(row => !filter || [row.code, row.branch, row.guest, row.status].some(value => value.toLowerCase().includes(filter.toLowerCase())))
  return <section className="panel reservations">
    <div className="panel-heading"><h2>{staff ? 'Reservations' : 'Your stays'}</h2>
      {staff && <label className="input-label">Find a reservation<input value={filter} onChange={event => setFilter(event.target.value)} placeholder="Name, booking ID, or status" /></label>}
    </div>
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {result.pending && <p role="status">Loading reservations…</p>}
    {!result.pending && !matches.length && <p>{staff ? 'No matching reservations.' : 'Your reservations will appear here.'}</p>}
    <div className="reservation-stack">
      {matches.map(item => <article className="reservation" key={item.id}>
        <div className="panel-heading"><div><h3>{staff ? item.branch : <Link to={'/account/stays/' + item.id}>{item.branch}</Link>}</h3><p>{item.code}{staff && ' · ' + item.guest}</p></div><span className="status">{readable(item.status)}</span></div>
        <p>{item.arrival} to {item.departure} · {item.nights} {item.nights === 1 ? 'night' : 'nights'} · {item.guests} guests</p>
        <p>{item.rooms.map(room => room.category + (staff || ['checked_in','checked_out'].includes(item.status) ? ' ' + room.number : '')).join(', ')} · {money(item.room_total)}</p>
        <StayTiming item={item} />
        {staff && ['confirmed','checked_in'].includes(item.status) && <div className="toolbar"><button className="button button-primary" disabled={action.busy} onClick={() => {
          if (window.confirm('Verify the guest matches booking ' + item.code + ' and continue?')) void action.run(async () => {
            await api('record_stay', { id: item.id, event: item.status === 'confirmed' ? 'check_in' : 'check_out' }); result.refresh()
          }, 'Stay updated.')
        }}>{item.status === 'confirmed' ? 'Check in guest' : 'Check out guest'}</button></div>}
        {staff && item.status === 'pending' && <div className="toolbar">{(['confirmed','rejected'] as const).map(decision => <button className={'button ' + (decision === 'confirmed' ? 'button-primary' : 'button-secondary')} key={decision} disabled={action.busy} onClick={() => action.run(async () => {
          await api('reservation_admin', { id: item.id, decision }); result.refresh()
        }, 'Reservation ' + decision + '.')}>{decision === 'confirmed' ? 'Confirm' : 'Reject'}</button>)}</div>}
        {staff && item.status === 'cancel_requested' && <div className="toolbar">{(['approve','decline'] as const).map(decision => <button className="button button-secondary" key={decision} disabled={action.busy} onClick={() => action.run(async () => {
          await api('cancel_reservation', { id: item.id, review: true, decision }); result.refresh()
        }, 'Cancellation reviewed.')}>{decision === 'approve' ? 'Approve cancellation' : 'Decline cancellation'}</button>)}</div>}
      </article>)}
    </div>
    {!staff && <Link to="/stays" className="text-button">Find a room</Link>}
  </section>
}
export function StayTiming({ item }: { item: Reservation }) {
  const time = new Intl.DateTimeFormat('en-BD', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Dhaka' })
  if (!item.checked_in_at) return null
  const minutes = item.checked_out_at ? Math.max(0, Math.floor((Date.parse(item.checked_out_at) - Date.parse(item.checked_in_at)) / 60000)) : null
  return <dl className="stay-timing">
    <div><dt>Checked in</dt><dd>{time.format(new Date(item.checked_in_at))}</dd></div>
    {item.checked_out_at && <div><dt>Checked out</dt><dd>{time.format(new Date(item.checked_out_at))}</dd></div>}
    {minutes !== null && <div><dt>Stay duration</dt><dd>{Math.floor(minutes / 60)}h {minutes % 60}m</dd></div>}
  </dl>
}
