import { Link, useParams } from 'react-router'
import { api } from './api'
import { Alert, money, Page, readable, useAction, useHotel } from './components'
import { HotelServices } from './hotel-services'
import { FoodOrders } from './food-orders'
import { GuestRequests } from './requests'
import { Bill } from './billing'
import { GuestFeedback } from './feedback'
import { localDate } from './home'
import { StayTiming, type Reservation } from './reservations'
import { useAppSelector } from './store'

export function StayDetails() {
  const { id } = useParams()
  const { profile, ready } = useAppSelector(state => state.account)
  const result = useHotel<Reservation[]>('reservation_list', { id }, !!profile && !!id)
  const action = useAction()
  const stay = result.data?.[0]
  const canChange = stay && ['pending','confirmed'].includes(stay.status)
  return <Page title={stay?.branch || 'Reservation details'}>
    <div className="toolbar"><Link className="button button-secondary" to="/account">My account</Link></div>
    {!ready || (profile && result.pending) ? <p role="status">Loading reservation…</p> : !profile ? <Link to="/account">Sign in to view your stays</Link> : null}
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {profile && !result.pending && !stay && !result.error && <p>Reservation unavailable.</p>}
    {stay && <div className="panel-grid"><section className="panel">
      <div className="panel-heading"><h2>{stay.code}</h2><span className="status">{readable(stay.status)}</span></div>
      <p>{stay.arrival} to {stay.departure} · {stay.nights} {stay.nights === 1 ? 'night' : 'nights'} · {stay.guests} guests</p>
      <StayTiming item={stay} />
      <div className="stay-rooms">{stay.rooms.map(room => <p key={room.id}>{room.category}{['checked_in','checked_out'].includes(stay.status) ? ' · Room ' + room.number : ''} · {money(room.nightly_rate)} / night</p>)}</div>
      <p><strong>Room total</strong> {money(stay.room_total)}</p>
      {canChange && <div className="toolbar">
        {stay.arrival > localDate() && <Link className="button button-secondary" to={'/stays?' + new URLSearchParams({location:stay.branch_id,from:stay.arrival,to:stay.departure,guests:String(stay.guests),edit:stay.id})}>Change dates or rooms</Link>}
        <button className="button button-secondary" disabled={action.busy} onClick={() => {
          if (window.confirm('Cancel this reservation or send it to the hotel for review?')) void action.run(async () => {
            await api('cancel_reservation',{ id }); result.refresh()
          }, 'Cancellation updated.')
        }}>Cancel reservation</button>
      </div>}
      {canChange && <p className="page-description">Cancel free of charge up to two days before check-in. Later cancellations may require hotel approval.</p>}
    </section><GuestRequests stay={stay} /><FoodOrders stay={stay} /><HotelServices stay={stay} /><Bill stay={stay} /><GuestFeedback stay={stay} /></div>}
  </Page>
}