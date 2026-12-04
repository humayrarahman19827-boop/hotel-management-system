import { useRef, useState, type ReactNode } from 'react'
import { Link, useLocation, useNavigate } from 'react-router'
import { api } from './api'
import { Alert, money, useAction } from './components'
import type { Availability } from './stays'
import { useAppSelector } from './store'

type GroupProps = { room: Availability; quantity: number; cap: number; setQuantity: (value: number) => void }
type BookingProps = {
  rooms: Availability[]
  query: Record<string, string>
  renderRoom: (room: Availability, selection: ReactNode) => ReactNode
}

function Quantity({ room, quantity, cap, setQuantity }: GroupProps) {
  return <label className="input-label booking-quantity">Rooms to reserve
    <select value={quantity} aria-label={'Rooms to reserve at ' + room.branch + ', ' + room.category} onChange={event => setQuantity(Number(event.target.value))}>
      {Array.from({ length: Math.max(quantity, cap) + 1 }, (_, i) => <option key={i} value={i}>{i}</option>)}
    </select>
  </label>
}

export function Booking({ rooms, query, renderRoom }: BookingProps) {
  const [picked, setPicked] = useState<Record<string, number>>({})
  const location = useLocation()
  const navigate = useNavigate()
  const profile = useAppSelector(state => state.account.profile)
  const request = useRef<string>(undefined)
  const action = useAction()
  const groupKey = (room: Availability) => room.branch_id + '-' + room.category_id
  const chosen = rooms.map(room => ({ room, count: Math.min(picked[groupKey(room)] || 0, room.room_ids.length) })).filter(row => row.count > 0)
  const branch = chosen[0]?.room.branch_id
  const dated = Boolean(query.from && query.to)
  const occupancy = Number(query.guests || 2)
  const nights = dated ? (Date.parse(query.to) - Date.parse(query.from)) / 86400000 : 0
  const enough = chosen.reduce((total, row) => total + row.room.capacity * row.count, 0) >= occupancy
  return <>
    {dated && chosen.length > 0 && <section className="panel booking-summary">
      <div><h2>{query.edit ? 'Change reservation' : 'Your room selection'}</h2><p>{chosen.reduce((total, row) => total + row.count, 0)} {chosen.reduce((total, row) => total + row.count, 0) === 1 ? 'room' : 'rooms'} · {nights} {nights === 1 ? 'night' : 'nights'} · {money(chosen.reduce((total, row) => total + row.room.price * row.count * nights, 0))}</p></div>
      {profile ? <button className="button button-primary" disabled={!enough || action.busy} onClick={() => action.run(async () => {
        const updated = await api<{id: string}>(query.edit ? 'modify_reservation' : 'create_reservation', {
          id: query.edit, branch_id: branch, from: query.from, to: query.to, guests: occupancy,
          room_ids: chosen.flatMap(row => row.room.room_ids.slice(0, row.count)),
          request_id: request.current ??= crypto.randomUUID(),
        })
        navigate('/account/stays/' + updated.id)
      })}>{query.edit ? 'Save reservation changes' : 'Request reservation'}</button> : <Link className="button button-primary" to={'/account?next=' + encodeURIComponent(location.pathname + location.search)}>Sign in to book</Link>}
      {(!enough || action.error) && <Alert>{action.error || 'Select rooms with space for all ' + occupancy + ' guests.'}</Alert>}
    </section>}
    <div className="room-grid">{rooms.map(room => {
      const key = groupKey(room)
      const count = Math.min(picked[key] || 0, room.room_ids.length)
      const totalOther = chosen.filter(row => groupKey(row.room) !== key).reduce((total, row) => total + row.count, 0)
      const selection = dated ? <Quantity room={room} quantity={count} cap={Math.min(room.room_ids.length, 12 - (branch === room.branch_id ? totalOther : 0))} setQuantity={value => {
        if (action.busy) return
        request.current = undefined
        setPicked(previous => ({ ...(branch && branch !== room.branch_id ? {} : previous), [key]: value }))
      }} /> : null
      return <div className="room-grid-item" key={key}>{renderRoom(room, selection)}</div>
    })}</div>
  </>
}