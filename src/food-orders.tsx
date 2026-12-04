import { useState } from 'react'
import { api } from './api'
import { Alert, formValues, money, readable, useAction, useHotel } from './components'
import type { Restaurant } from './dining'
import type { Reservation } from './reservations'

type FoodOrder = { id: string; restaurant: string; room: string; booking: string; status: string; total: number; note: string; lines: {name: string; quantity: number; price: number}[] }
const transitions: Record<string,string[]> = { submitted:['accepted','declined'], accepted:['preparing','declined'], preparing:['out_for_delivery'], out_for_delivery:['delivered'] }

function OrderForm({ stay, send, busy }: { stay: Reservation; send: (payload: object, form: HTMLFormElement) => void; busy: boolean }) {
  const restaurants = useHotel<Restaurant[]>('dining_menu', { branch_id:stay.branch_id })
  const [choice, setChoice] = useState('')
  const restaurant = restaurants.data?.find(row => row.id === choice) || restaurants.data?.[0]
  return <form className="fields" onSubmit={event => {
    const form = event.currentTarget
    const fields = formValues(event)
    const items = Object.fromEntries((restaurant?.items || []).filter(item => Number(fields[item.id]) > 0).map(item => [item.id, Number(fields[item.id])]))
    send({id:stay.id,restaurant_id:restaurant?.id,room_id:fields.room_id,items,note:fields.note}, form)
  }}>
    <Alert>{restaurants.error}</Alert>
    {restaurants.pending ? <p role="status">Loading menus…</p> : !restaurant && <p>Room delivery is currently unavailable.</p>}
    {restaurant && <>
      <label>Restaurant<select value={restaurant.id} onChange={event => setChoice(event.target.value)}>{restaurants.data?.map(row => <option key={row.id} value={row.id}>{row.name}</option>)}</select></label>
      <label>Deliver to room<select name="room_id" required>{stay.rooms.map(room => <option key={room.id} value={room.id}>{room.number} · {room.category}</option>)}</select></label>
      <div key={restaurant.id}>{restaurant.items.map(item => <div className="menu-row" key={item.id}>
        <div><h3>{item.name}</h3><p>{money(item.price)} · {item.description}</p></div>
        <label className="quantity-label">Quantity<input name={item.id} aria-label={'Quantity for ' + item.name} type="number" min="0" max="20" defaultValue="0" /></label>
      </div>)}</div>
      <label>Notes<textarea name="note" maxLength={500} /></label>
      <button className="button button-primary" disabled={busy || !restaurant.items.length}>Order to room</button>
    </>}
  </form>
}

export function FoodOrders({ stay, staff = false }: { stay?: Reservation; staff?: boolean }) {
  const result = useHotel<FoodOrder[]>('food_orders_list', {id:stay?.id,staff})
  const action = useAction()
  return <section className="panel">
    <h2>{staff ? 'Food orders' : 'Order to your room'}</h2>
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {stay?.status === 'checked_in' && <OrderForm stay={stay} busy={action.busy} send={(payload, form) => {
      void action.run(async () => { await api('food_order_create',{...payload}); form.reset(); result.refresh() }, 'Food order sent.')
    }} />}
    {result.pending ? <p role="status">Loading orders…</p> : !result.data?.length && <p>No food orders yet.</p>}
    <div className="reservation-stack">{result.data?.map(order => <article className="reservation" key={order.id}>
      <div className="panel-heading"><h3>{order.restaurant}</h3><span className="status">{readable(order.status)}</span></div>
      <p>Room {order.room}{staff && ' · ' + order.booking}</p>
      <p>{order.lines.map(line => line.quantity + ' × ' + line.name).join(', ')} · {money(order.total)}</p>
      {order.note && <p>{order.note}</p>}
      {staff && transitions[order.status] && <div className="toolbar">{transitions[order.status].map(status => <button key={status} disabled={action.busy} className="button button-secondary" onClick={() => action.run(async () => {
        await api('food_order_update',{id:order.id,status}); result.refresh()
      }, 'Order updated.')}>{readable(status)}</button>)}</div>}
    </article>)}</div>
  </section>
}

export function FoodDesk() { return <FoodOrders staff /> }