import { api } from './api'
import { Alert, formValues, readable, useAction, useHotel } from './components'

type Item = { id: string; name: string; branch: string; category: string; unit: string; quantity: number; reorder_level: number; supplier: string | null; low: boolean; open_request: boolean }
type Purchase = { id: string; item: string; unit: string; branch: string; supplier: string | null; quantity: number; status: string; cost: number }

export function InventoryDesk() {
  const items = useHotel<Item[]>('inventory_list', {})
  const purchases = useHotel<Purchase[]>('purchase_list')
  const action = useAction()
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); items.refresh(); purchases.refresh() }, done)
  const low = items.data?.filter(item => item.low) || []
  return <div className="stack">
    <section className="panel"><div className="panel-heading"><h2>Inventory</h2>
      <button className="button button-primary" disabled={action.busy || !low.some(item => !item.open_request)} onClick={() => run(async () => {
        const made = await api<{ created: number }>('purchase_generate', {})
        if (!made.created) throw new Error('No new purchase requests were needed.')
      }, 'Purchase requests created for low-stock items.')}>Generate purchase requests</button></div>
      <Alert>{items.error || purchases.error || action.error}</Alert><Alert success>{action.message}</Alert>
      {!!low.length && <p className="notice" role="status">{low.length} {low.length === 1 ? 'item is' : 'items are'} at or below the reorder level.</p>}
      {items.pending ? <p role="status">Loading inventory…</p> : !items.data?.length && <p>Add inventory items under Inventory records, then track stock here.</p>}
      <div className="reservation-stack">{items.data?.map(item => <article className="reservation" key={item.id}>
        <div className="panel-heading"><div><h3>{item.name}</h3><p>{item.branch} · {readable(item.category)}{item.supplier ? ' · ' + item.supplier : ''}</p></div>
          <span className="status">{item.quantity} {item.unit}{item.low ? ' · Low stock' : ''}</span></div>
        <p>Reorder level: {item.reorder_level} {item.unit}{item.open_request ? ' · purchase request open' : ''}</p>
        <form className="fields inline-form" onSubmit={event => {
          const form = event.currentTarget
          const fields = formValues(event)
          void run(async () => { await api('stock_move', { id: item.id, reason: fields.reason, quantity: Number(fields.quantity), note: fields.note }); form.reset() }, 'Stock updated.')
        }}>
          <label>Change<select name="reason" defaultValue="usage"><option value="purchase">Purchased</option><option value="usage">Used</option><option value="adjustment">Adjustment (+/-)</option></select></label>
          <label>Quantity<input name="quantity" type="number" step="0.01" required /></label>
          <label>Note<input name="note" maxLength={300} /></label>
          <button className="button button-secondary" disabled={action.busy}>Update stock</button>
        </form>
      </article>)}</div></section>
    <section className="panel"><h2>Purchase requests</h2>
      {purchases.pending ? <p role="status">Loading requests…</p> : !purchases.data?.length && <p>No purchase requests.</p>}
      <div className="reservation-stack">{purchases.data?.map(request => <article className="reservation" key={request.id}>
        <div className="panel-heading"><div><h3>{request.item}</h3><p>{request.branch} · {request.quantity} {request.unit}{request.supplier ? ' · ' + request.supplier : ''}</p></div><span className="status">{readable(request.status)}</span></div>
        {request.status === 'requested' && <div className="toolbar"><button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('purchase_update', { id: request.id, status: 'ordered' }), 'Marked as ordered.')}>Mark ordered</button>
          <button className="button button-secondary" disabled={action.busy} onClick={() => run(() => api('purchase_update', { id: request.id, status: 'cancelled' }), 'Request cancelled.')}>Cancel</button></div>}
        {request.status === 'ordered' && <form className="fields inline-form" onSubmit={event => {
          const fields = formValues(event)
          void run(async () => { await api('purchase_update', { id: request.id, status: 'received', cost: Number(fields.cost || 0) }) }, 'Stock received and added to inventory.')
        }}><label>Total cost (BDT)<input name="cost" type="number" min="0" step="0.01" defaultValue="0" required /></label>
          <button className="button button-primary" disabled={action.busy}>Mark received</button></form>}
      </article>)}</div></section></div>
}
