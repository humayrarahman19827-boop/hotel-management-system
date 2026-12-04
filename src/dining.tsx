import { Link, useSearchParams } from 'react-router'
import { Alert, money, Page, useHotel } from './components'

export type MenuItem = { id: string; name: string; description: string; price: number }
export type Restaurant = { id: string; branch: string; branch_id: string; city: string; name: string; description: string; hours: string; items: MenuItem[] }

export function Dining() {
  const [query] = useSearchParams()
  const result = useHotel<Restaurant[]>('dining_menu', {branch_id:query.get('branch') || undefined})
  return <Page title="Dining at Nestora">
    <img className="dining-banner" src="/images/dining.webp" alt="A Nestora dining room opening onto the garden" width="720" height="350" />
    <div className="toolbar"><Link className="button button-secondary" to="/account">My account</Link></div>
    <Alert>{result.error}</Alert>
    {result.pending ? <p role="status">Loading menus…</p> : !result.data?.length && !result.error && <p>There are no menus available for this branch.</p>}
    <div className="panel-grid">{result.data?.map(restaurant => <section className="panel" key={restaurant.id}>
      <h2>{restaurant.name}</h2><p>{restaurant.branch} · {restaurant.city}</p>
      <p>{restaurant.description} {restaurant.hours && ' · ' + restaurant.hours}</p>
      <div className="dining-menu">{restaurant.items.map(item => <article className="menu-row" key={item.id}>
        <div><h3>{item.name}</h3><p>{item.description}</p></div><strong>{money(item.price)}</strong>
      </article>)}</div>
    </section>)}</div>
  </Page>
}