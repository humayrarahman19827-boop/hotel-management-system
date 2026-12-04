import { api } from './api'
import { Alert, formValues, money, readable, useAction, useHotel } from './components'
import type { Reservation } from './reservations'

type Service = { id: string; name: string; price: number; description: string }
type ServiceOrder = { id: string; name: string; price: number; note: string; status: string; booking: string; branch: string }
const transitions: Record<string,string[]> = { submitted:['scheduled','declined'], scheduled:['completed','declined'] }

export function HotelServices({ stay, staff = false }: { stay?: Reservation; staff?: boolean }) {
  const canOrder = Boolean(stay && ['confirmed','checked_in'].includes(stay.status))
  const services = useHotel<Service[]>('catalog',{ resource:'services' },canOrder)
  const orders = useHotel<ServiceOrder[]>('service_orders_list',{id:stay?.id,staff})
  const action = useAction()
  return <section className="panel"><h2>{staff ? 'Service requests' : 'Hotel services'}</h2>
    <Alert>{services.error || orders.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {canOrder && <form className="fields" onSubmit={event => {
      const form = event.currentTarget
      const fields = formValues(event)
      void action.run(async () => { await api('service_order_create',{id:stay?.id,...fields}); form.reset(); orders.refresh() },'Service requested.')
    }}>
      <label>Service<select name="service_id" required>
        <option value="">{services.pending ? 'Loading services…' : 'Select a service'}</option>{services.data?.map(item => <option key={item.id} value={item.id}>{item.name} · {money(item.price)} · {item.description}</option>)}
      </select></label>
      <label>Notes<textarea name="note" maxLength={800} /></label>
      <button className="button button-primary" disabled={action.busy || !services.data?.length}>Request service</button>
    </form>}
    {orders.pending ? <p role="status">Loading service requests…</p> : !orders.data?.length && <p>No service requests yet.</p>}
    <div className="reservation-stack">{orders.data?.map(order => <article className="reservation" key={order.id}>
      <div className="panel-heading"><h3>{order.name}</h3><span className="status">{readable(order.status)}</span></div>
      {staff && <p>{order.branch} · {order.booking}</p>}<p>{money(order.price)}{order.note && ' · ' + order.note}</p>
      {staff && transitions[order.status] && <div className="toolbar">{transitions[order.status].map(status => <button key={status} className="button button-secondary" disabled={action.busy} onClick={() => action.run(async () => {
        await api('service_order_update',{id:order.id,status}); orders.refresh()
      },'Service request updated.')}>{readable(status)}</button>)}</div>}
    </article>)}</div>
  </section>
}

export function ServicesDesk() { return <HotelServices staff /> }