import { useState, type ReactNode } from 'react'
import { api } from './api'
import { Alert, useAction, useHotel } from './components'
import { Drawer, Empty, Person, Segmented, StatusPill, shortCode } from './ui'
import { readable, taka } from './text'

type Item = { id: string; status: string; guest: string; guest_photo: string | null; booking: string; branch?: string; created_at: string } & Record<string, unknown>
type Config = {
  list: string; update: string; staffRole?: string
  steps: Record<string, string[]>          // next statuses from each status
  labels: Record<string, string>           // button label per target status
  finished: string[]
  sub: (item: Item) => string
  title: (item: Item) => string
  body: (item: Item) => ReactNode
  amount?: (item: Item) => number
  respond?: boolean                        // open a reply panel instead of one-click buttons
  empty: string
}

const ago = (value: string) => { const minutes = Math.max(1, Math.round((Date.now() - Date.parse(value)) / 60000)); return minutes < 60 ? minutes + 'm ago' : minutes < 1440 ? Math.round(minutes / 60) + 'h ago' : Math.round(minutes / 1440) + 'd ago' }

function RequestBoard({ config }: { config: Config }) {
  const result = useHotel<Item[]>(config.list, { staff: true })
  const action = useAction()
  const [view, setView] = useState<'open' | 'done' | 'all'>('open')
  const [reply, setReply] = useState<Item | null>(null)
  const all = result.data || []
  const isDone = (item: Item) => config.finished.includes(item.status)
  const shown = all.filter(item => view === 'all' || (view === 'done') === isDone(item))
  const run = (item: Item, status: string, note?: string) => action.run(async () => {
    await api(config.update, { id: item.id, status, ...(note !== undefined ? { staff_note: note } : {}) }); setReply(null); result.refresh()
  }, 'Request updated.')
  return <div className="page">
    <div className="page-top"><Segmented label="Show" value={view} onChange={setView} options={[{ key: 'open', label: 'Open', count: all.filter(item => !isDone(item)).length }, { key: 'done', label: 'Done', count: all.filter(isDone).length }, { key: 'all', label: 'All' }]} /></div>
    <Alert>{result.error || action.error}</Alert>
    {result.pending && !all.length ? <p role="status">Loading…</p> : !shown.length ? <Empty title={config.empty} hint="New requests from guests appear here." /> : <div className="req-grid">
      {shown.map((item, i) => { const next = config.steps[item.status] || []; const primary = next.find(status => status !== 'declined'); const decline = next.includes('declined')
        return <article className="req-card" key={item.id} style={{ '--i': i % 12 } as React.CSSProperties}>
          <header><Person name={item.guest} photo={item.guest_photo} sub={shortCode(item.booking) + ' · ' + config.sub(item)} /><StatusPill status={item.status} /></header>
          <h3>{config.title(item)}</h3><div className="req-body">{config.body(item)}</div>
          <footer><span className="hint">{ago(item.created_at)}{config.amount ? ' · ' + taka(config.amount(item)) : ''}</span>
            <div className="row-actions">
              {decline && !config.respond && <button className="button button-secondary" disabled={action.busy} onClick={() => run(item, 'declined')}>Decline</button>}
              {config.respond ? next.length > 0 && <button className="button button-primary" onClick={() => setReply(item)}>Respond</button>
                : primary && <button className="button button-primary" disabled={action.busy} onClick={() => run(item, primary)}>{config.labels[primary]}</button>}
            </div></footer></article> })}
    </div>}
    <Drawer open={!!reply} onClose={() => setReply(null)} title="Respond to request">
      {reply && <form className="fields" onSubmit={event => { event.preventDefault(); const form = new FormData(event.currentTarget); void run(reply, String(form.get('status')), String(form.get('note') || '')) }}>
        <Person name={reply.guest} photo={reply.guest_photo} sub={config.title(reply)} />
        <p className="quote">{String(reply.detail || '')}</p>
        <label>Status<select name="status" defaultValue={config.steps[reply.status]?.[0]}>{(config.steps[reply.status] || []).map(status => <option key={status} value={status}>{readable(status)}</option>)}</select></label>
        <label>Reply to guest<textarea name="note" maxLength={1500} defaultValue={String(reply.staff_note || '')} placeholder="Optional message" /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setReply(null)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Send</button></div>
      </form>}
    </Drawer>
  </div>
}

const lines = (item: Item) => (item.lines as { name: string; quantity: number }[]).map(line => `${line.quantity}× ${line.name}`).join(', ')

export const ServiceRequestsPage = () => <RequestBoard config={{
  list: 'service_orders_list', update: 'service_order_update', empty: 'No service requests', finished: ['completed', 'declined'],
  steps: { submitted: ['scheduled', 'declined'], scheduled: ['completed', 'declined'] }, labels: { scheduled: 'Schedule', completed: 'Complete', declined: 'Declined' },
  sub: item => String(item.branch || '').replace(/^Nestora /, ''), title: item => String(item.name), amount: item => Number(item.price), body: item => item.note ? <p>{String(item.note)}</p> : <p className="hint">No notes</p>,
}} />

export const FoodOrdersPage = () => <RequestBoard config={{
  list: 'food_orders_list', update: 'food_order_update', empty: 'No food orders', finished: ['delivered', 'declined'],
  steps: { submitted: ['accepted', 'declined'], accepted: ['preparing', 'declined'], preparing: ['out_for_delivery'], out_for_delivery: ['delivered'] },
  labels: { accepted: 'Accept', preparing: 'Start preparing', out_for_delivery: 'Send out', delivered: 'Delivered', declined: 'Declined' },
  sub: item => 'Room ' + item.room, title: item => String(item.restaurant), amount: item => Number(item.total), body: item => <p>{lines(item)}</p>,
}} />

export const GuestRequestsPage = () => <RequestBoard config={{
  list: 'requests_list', update: 'request_update', empty: 'No guest requests', respond: true, finished: ['completed', 'declined'],
  steps: { submitted: ['in_progress', 'completed', 'declined'], in_progress: ['completed', 'declined'] }, labels: { in_progress: 'In progress', completed: 'Completed', declined: 'Declined' },
  sub: item => String(item.branch || '').replace(/^Nestora /, ''), title: item => readable(String(item.kind)), body: item => <p className="clamp">{String(item.detail)}</p>,
}} />
