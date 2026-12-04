import { useSearchParams } from 'react-router'
import { Booking } from './booking'
import { Alert, formValues, money, Page, useHotel } from './components'
import { SearchForm, destinations } from './home'

export type Availability = {
  branch_id: string
  branch: string
  city: string
  address: string
  phone: string
  email: string
  category_id: string
  category: string
  description: string
  image: string
  capacity: number
  price: number
  room_ids: string[]
  facilities: string[]
}

type Branch = { id: string; name: string; city: string; address: string }

export function Stays() {
  const [params, setParams] = useSearchParams()
  const query = Object.fromEntries(params)
  const branches = useHotel<Branch[]>('catalog', {resource: 'branches'})
  const categories = useHotel<{id: string; name: string}[]>('catalog', {resource: 'categories'})
  const rooms = useHotel<Availability[]>('availability', query)
  return <Page title="Find your stay">
    <SearchForm key={[query.location, query.from, query.to, query.guests].join('|')} branches={branches.data || destinations} />
    <form className="toolbar filters" onSubmit={event => {
      const filters = formValues(event)
      const next = new URLSearchParams(params)
      for (const [key, value] of Object.entries(filters)) { if (value) next.set(key,value); else next.delete(key) }
      setParams(next)
    }}>
      <label className="input-label">Category<select name="category" defaultValue={query.category || ''} key={String(categories.data?.length || 0)}>
        <option value="">All categories</option>{categories.data?.map(category => <option value={category.id} key={category.id}>{category.name}</option>)}
      </select></label>
      <label className="input-label">Max rate (BDT per night)<input type="number" name="budget" min="0" step="1" defaultValue={query.budget} /></label>
      <label className="input-label">Guests per room<input type="number" name="capacity" min="1" max="12" defaultValue={query.capacity} /></label>
      <button className="button button-secondary">Apply filters</button>
    </form>
    <Alert>{rooms.error}</Alert>
    {rooms.pending ? <p role="status">Checking rooms…</p> : rooms.data?.length === 0 ? <section className="panel"><h2>No matching rooms</h2><p>Try different dates, another destination, or a different nightly budget.</p></section> : null}
    {!rooms.pending && rooms.data && <Booking key={params.toString()} rooms={rooms.data} query={query} renderRoom={(room, selection) => <article className="room-card panel">
        <img src={room.image || '/images/suite.webp'} alt={room.branch + ', ' + room.city} referrerPolicy="no-referrer" width="720" height="420" loading="lazy" />
        <div className="room-card-body">
          <p className="room-location">{room.branch} · {room.city}</p>
          <h2>{room.category}</h2>
          <p>{room.description}</p>
          <p>{room.address}{room.phone && <> · <a href={'tel:' + room.phone}>{room.phone}</a></>}{room.email && <> · <a href={'mailto:' + room.email}>{room.email}</a></>}</p>
          <div className="room-facilities">{room.facilities.map(facility => <span key={facility}>{facility}</span>)}</div>
          <div className="room-price"><strong>{money(room.price)}</strong> / night <span> · Up to {room.capacity} guests</span></div>
          {query.from && query.to && <p>{room.room_ids.length} {room.room_ids.length === 1 ? 'room' : 'rooms'} available</p>}
          {selection}
        </div>
      </article>} />}
  </Page>
}