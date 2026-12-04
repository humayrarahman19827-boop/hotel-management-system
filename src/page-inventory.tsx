import { useState } from 'react'
import { api } from './api'
import { Alert, useAction, useHotel } from './components'
import { Drawer, Empty, Segmented, StatusPill } from './ui'
import { readable, taka } from './text'

type Item = { id: string; name: string; branch: string; category: string; unit: string; quantity: number; reorder_level: number; supplier: string | null; low: boolean; open_request: boolean }
type Purchase = { id: string; item: string; unit: string; branch: string; supplier: string | null; quantity: number; status: string; cost: number }

export function InventoryPage() {
  const items = useHotel<Item[]>('inventory_list', {})
  const purchases = useHotel<Purchase[]>('purchase_list')
  const action = useAction()
  const [view, setView] = useState<'all' | 'low'>('all')
  const [adjust, setAdjust] = useState<Item | null>(null)
  const [receiving, setReceiving] = useState<Purchase | null>(null)
  const all = items.data || []
  const low = all.filter(item => item.low)
  const shown = view === 'low' ? low : all
  const open = (purchases.data || []).filter(item => ['requested', 'ordered'].includes(item.status))
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); items.refresh(); purchases.refresh(); setAdjust(null); setReceiving(null) }, done)
  return <div className="page">
    <div className="page-top">
      <div className="mini-stats"><span className="mini indigo"><b>{all.length}</b>Items</span><span className="mini red"><b>{low.length}</b>Low stock</span><span className="mini amber"><b>{open.length}</b>Open orders</span></div>
      <span className="spacer" />
      <Segmented label="Show" value={view} onChange={setView} options={[{ key: 'all', label: 'All items' }, { key: 'low', label: 'Low stock', count: low.length }]} />
      <button className="button button-primary" disabled={action.busy || !low.some(item => !item.open_request)} onClick={() => run(async () => {
        const made = await api<{ created: number }>('purchase_generate', {}); if (!made.created) throw new Error('No new purchase requests were needed.')
      }, 'Purchase requests created.')}>Create purchase requests</button>
    </div>
    <Alert>{items.error || purchases.error || action.error}</Alert>
    {items.pending && !items.data ? <p role="status">Loading inventory…</p> : !shown.length ? <Empty title="No items" hint="Add inventory under Setup → Inventory records." /> : <section className="card flush"><div className="table-scroll"><table className="clean">
      <thead><tr><th scope="col">Item</th><th scope="col">Branch</th><th scope="col">Stock level</th><th scope="col">Supplier</th><th scope="col"><span className="visually-hidden">Actions</span></th></tr></thead>
      <tbody>{shown.map(item => { const full = Math.max(item.reorder_level * 2, item.quantity, 1)
        return <tr key={item.id}><td><b>{item.name}</b><small className="sub">{readable(item.category)}</small></td><td>{item.branch.replace(/^Nestora /, '')}</td>
          <td><div className="stock"><div className="track"><i className={item.low ? 'low' : ''} style={{ width: Math.max(3, 100 * item.quantity / full) + '%' }} /></div>
            <span>{item.quantity} {item.unit}</span>{item.low && <StatusPill status="urgent" label="Low" />}</div></td>
          <td>{item.supplier || <span className="hint">—</span>}</td><td className="end"><button className="button button-secondary" onClick={() => setAdjust(item)}>Adjust</button></td></tr> })}</tbody></table></div></section>}
    <section className="card"><header><h2>Purchase requests</h2><span className="count">{open.length}</span></header>
      {!purchases.data?.length ? <Empty title="Nothing on order" hint="Low-stock items become requests here." /> : <ul className="rows">{purchases.data.slice(0, 12).map(request => <li key={request.id}>
        <span className="person-text"><b>{request.item}</b><small>{request.quantity} {request.unit} · {request.branch.replace(/^Nestora /, '')}{request.supplier ? ' · ' + request.supplier : ''}</small></span>
        <StatusPill status={request.status} />{request.status === 'received' && <b className="amount">{taka(request.cost)}</b>}
        <div className="row-actions">
          {request.status === 'requested' && <><button className="button button-secondary" disabled={action.busy} onClick={() => run(() => api('purchase_update', { id: request.id, status: 'cancelled' }), 'Request cancelled.')}>Cancel</button>
            <button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('purchase_update', { id: request.id, status: 'ordered' }), 'Marked as ordered.')}>Mark ordered</button></>}
          {request.status === 'ordered' && <button className="button button-primary" onClick={() => setReceiving(request)}>Receive</button>}
        </div></li>)}</ul>}</section>
    <Drawer open={!!adjust} onClose={() => setAdjust(null)} title={adjust ? 'Adjust ' + adjust.name : ''}>
      {adjust && <form className="fields" onSubmit={event => { event.preventDefault(); const form = new FormData(event.currentTarget)
        void run(() => api('stock_move', { id: adjust.id, reason: form.get('reason'), quantity: Number(form.get('quantity')), note: form.get('note') }), 'Stock updated.') }}>
        <p className="quote">In stock now: <b>{adjust.quantity} {adjust.unit}</b></p>
        <label>What happened<select name="reason" defaultValue="usage"><option value="usage">Used</option><option value="purchase">Received / purchased</option><option value="adjustment">Correction (+ or −)</option></select></label>
        <label>Quantity ({adjust.unit})<input name="quantity" type="number" step="0.01" required /></label>
        <label>Note<input name="note" maxLength={300} placeholder="Optional" /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setAdjust(null)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Save</button></div>
      </form>}
    </Drawer>
    <Drawer open={!!receiving} onClose={() => setReceiving(null)} title="Receive delivery">
      {receiving && <form className="fields" onSubmit={event => { event.preventDefault(); const form = new FormData(event.currentTarget)
        void run(() => api('purchase_update', { id: receiving.id, status: 'received', cost: Number(form.get('cost') || 0) }), 'Stock received.') }}>
        <p className="quote"><b>{receiving.item}</b> · {receiving.quantity} {receiving.unit}</p>
        <label>Total cost (BDT)<input name="cost" type="number" min="0" step="0.01" defaultValue="0" required /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setReceiving(null)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Add to stock</button></div>
      </form>}
    </Drawer>
  </div>
}
