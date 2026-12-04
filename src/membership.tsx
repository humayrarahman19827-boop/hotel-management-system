import { Link } from 'react-router'
import { api } from './api'
import { Alert, readable, useAction, useHotel } from './components'

type Tier = { id: string; name: string; min_points: number; discount_percent: number; benefits: string }
type Membership = { member: boolean; points?: number; tier?: Tier; next_tier?: Tier | null; ledger?: { id: string; points: number; reason: string; created_at: string }[] }
type Offer = { code: string; title: string; description: string; percent: number; valid_until: string; member_only: boolean }
type Note = { id: string; title: string; body: string; link: string | null; read: boolean; created_at: string }

export function Notifications() {
  const result = useHotel<{ unread: number; items: Note[] }>('notifications_list')
  const action = useAction()
  const stamp = new Intl.DateTimeFormat('en-BD', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Dhaka' })
  return <section className="panel"><div className="panel-heading"><h2>Notifications{!!result.data?.unread && <span className="status badge">{result.data.unread} new</span>}</h2>
    {!!result.data?.unread && <button className="button button-secondary" disabled={action.busy} onClick={() => action.run(async () => { await api('notifications_read', {}); result.refresh() })}>Mark all as read</button>}</div>
    <Alert>{result.error || action.error}</Alert>
    {result.pending ? <p role="status">Loading notifications…</p> : !result.data?.items.length && <p>Booking, cancellation and payment updates will appear here.</p>}
    <div className="reservation-stack">{result.data?.items.slice(0, 8).map(note => <article className={'reservation' + (note.read ? '' : ' unread')} key={note.id}>
      <h3>{note.link ? <Link to={note.link}>{note.title}</Link> : note.title}</h3><p>{note.body}</p><small>{stamp.format(new Date(note.created_at))}</small>
    </article>)}</div>
  </section>
}

export function MembershipPanel() {
  const membership = useHotel<Membership>('membership_get')
  const offers = useHotel<Offer[]>('offers_list')
  const tiers = useHotel<Tier[]>('catalog', { resource: 'membership_tiers' })
  const action = useAction()
  const data = membership.data
  return <section className="panel"><h2>Membership and offers</h2>
    <Alert>{membership.error || offers.error || action.error}</Alert>
    {membership.pending ? <p role="status">Loading membership…</p> : data?.member ? <>
      <p><strong>{data.tier?.name} member</strong> · {data.points} points · {data.tier?.discount_percent}% off your bills</p>
      {data.next_tier && <p>{data.next_tier.min_points - (data.points || 0)} more points to reach {data.next_tier.name} ({data.next_tier.discount_percent}% off).</p>}
      {!!data.ledger?.length && <details><summary>Recent points activity</summary><ul>{data.ledger.map(row => <li key={row.id}>{row.points > 0 ? '+' : ''}{row.points} · {row.reason}</li>)}</ul></details>}
    </> : <>
      <p>Join free to earn one point for every 100 BDT you pay and unlock member discounts.</p>
      <button className="button button-primary" disabled={action.busy} onClick={() => action.run(async () => { await api('membership_join', {}); membership.refresh() })}>Join the membership</button>
    </>}
    {!!tiers.data?.length && <p className="page-description">{[...tiers.data].sort((a, b) => a.min_points - b.min_points).map(tier => `${tier.name}: ${tier.min_points}+ points, ${tier.discount_percent}% off`).join(' · ')}</p>}
    <h3>Current offers</h3>
    {offers.pending ? <p role="status">Loading offers…</p> : !offers.data?.length && <p>No offers are running right now.</p>}
    <div className="reservation-stack">{offers.data?.map(offer => <article className="reservation" key={offer.code}>
      <div className="panel-heading"><h3>{offer.title}</h3><span className="status">{offer.percent}% off</span></div>
      <p>{offer.description} Use code <strong>{offer.code}</strong> on your bill until {offer.valid_until}.{offer.member_only && ' ' + readable('members only') + '.'}</p>
    </article>)}</div>
  </section>
}
