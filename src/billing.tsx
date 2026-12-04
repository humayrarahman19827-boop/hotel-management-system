import { useState } from 'react'
import { api } from './api'
import { Alert, formValues, money, readable, useAction, useHotel } from './components'
import { RecordsTable } from './operations/collections'
import type { Reservation } from './reservations'

export type Payment = { id: string; kind: 'payment' | 'refund'; amount: number; method: string; receipt_no: string; created_at: string; note: string }
export type BillData = { code: string; rooms: number; food: number; services: number; subtotal: number; discount: number; total: number; paid: number; refunded: number; balance: number; payments: Payment[] }
type ReceiptData = { payment: Payment; booking: string; branch: string; guest: string; bill: BillData }

const escape = (value: string) => value.replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char]!)
const when = (value: string) => new Intl.DateTimeFormat('en-BD', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Dhaka' }).format(new Date(value))

export function receiptHtml(r: ReceiptData) {
  const row = (label: string, value: string) => `<tr><td>${escape(label)}</td><td style="text-align:right">${escape(value)}</td></tr>`
  return `<!doctype html><html lang="en"><meta charset="utf-8"><title>Receipt ${escape(r.payment.receipt_no)}</title>
<body style="font:16px/1.5 system-ui,sans-serif;max-width:560px;margin:40px auto;padding:0 16px;color:#202126">
<h1 style="margin-bottom:0">Nestora</h1><p style="margin-top:0">${escape(r.payment.kind === 'refund' ? 'Refund receipt' : 'Payment receipt')} ${escape(r.payment.receipt_no)}</p>
<p>${escape(r.branch)}<br>Guest: ${escape(r.guest)}<br>Booking: ${escape(r.booking)}<br>Date: ${escape(when(r.payment.created_at))}</p>
<table style="width:100%;border-collapse:collapse">
${row('Room charges', money(r.bill.rooms))}${row('Food orders', money(r.bill.food))}${row('Services', money(r.bill.services))}
${row('Discount', '-' + money(r.bill.discount))}${row('Bill total', money(r.bill.total))}
<tr><td><strong>${r.payment.kind === 'refund' ? 'Refunded' : 'Paid'} (${escape(readable(r.payment.method))})</strong></td><td style="text-align:right"><strong>${escape(money(r.payment.amount))}</strong></td></tr>
${row('Balance due', money(r.bill.balance))}</table></body></html>`
}

function download(receipt: ReceiptData) {
  const url = URL.createObjectURL(new Blob([receiptHtml(receipt)], { type: 'text/html' }))
  const link = document.createElement('a')
  link.href = url
  link.download = receipt.payment.receipt_no + '.html'
  link.click()
  URL.revokeObjectURL(url)
}

export function Bill({ stay, staff = false, onChange }: { stay: Reservation; staff?: boolean; onChange?: () => void }) {
  const bill = useHotel<BillData>('bill_get', { id: stay.id })
  const action = useAction()
  const [receipt, setReceipt] = useState<ReceiptData>()
  const data = bill.data
  const payable = ['confirmed', 'checked_in', 'checked_out'].includes(stay.status)
  const run = (work: () => Promise<void>, done: string) => action.run(async () => { await work(); bill.refresh(); onChange?.() }, done)
  return <section className="panel bill"><h2>Bill</h2>
    <Alert>{bill.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {bill.pending && !data ? <p role="status">Loading bill…</p> : data && <>
      <dl className="bill-lines">
        <div><dt>Room charges</dt><dd>{money(data.rooms)}</dd></div>
        <div><dt>Food orders</dt><dd>{money(data.food)}</dd></div>
        <div><dt>Hotel services</dt><dd>{money(data.services)}</dd></div>
        {data.discount > 0 && <div><dt>Discount</dt><dd>-{money(data.discount)}</dd></div>}
        <div className="bill-total"><dt>Total</dt><dd>{money(data.total)}</dd></div>
        <div><dt>Paid</dt><dd>{money(data.paid - data.refunded)}</dd></div>
        <div className="bill-total"><dt>Balance due</dt><dd>{money(data.balance)}</dd></div>
      </dl>
      {!staff && ['pending', 'confirmed', 'checked_in'].includes(stay.status) && !data.payments.length && <form className="fields inline-form" onSubmit={event => {
        const { code } = formValues(event)
        void run(async () => { await api('offer_apply', { id: stay.id, code }) }, code ? 'Offer applied.' : 'Offer removed.')
      }}>
        <label>Offer or coupon code<input name="code" maxLength={20} placeholder="WELCOME10" /></label>
        <button className="button button-secondary" disabled={action.busy}>Apply code</button>
      </form>}
      {payable && data.balance > 0 && <form className="fields inline-form" key={'pay' + data.balance} onSubmit={event => {
        const fields = formValues(event)
        void run(async () => { await api('payment_create', { id: stay.id, amount: Number(fields.amount), method: fields.method, note: fields.note }) }, 'Payment recorded.')
      }}>
        <label>Amount (BDT)<input name="amount" type="number" min="0.01" max={data.balance} step="0.01" defaultValue={data.balance} required /></label>
        <label>Method<select name="method" defaultValue="card"><option value="card">Card</option><option value="bank_transfer">Bank transfer</option>{staff && <option value="cash">Cash</option>}</select></label>
        <button className="button button-primary" disabled={action.busy}>{staff ? 'Record payment' : 'Pay now'}</button>
      </form>}
      {staff && data.paid - data.refunded > 0 && <form className="fields inline-form" onSubmit={event => {
        const form = event.currentTarget
        const fields = formValues(event)
        void run(async () => { await api('refund_create', { id: stay.id, amount: Number(fields.amount), note: fields.note }); form.reset() }, 'Refund recorded.')
      }}>
        <label>Refund (BDT)<input name="amount" type="number" min="0.01" max={data.paid - data.refunded} step="0.01" required /></label>
        <label>Reason<input name="note" maxLength={300} /></label>
        <button className="button button-secondary" disabled={action.busy}>Issue refund</button>
      </form>}
      {!!data.payments.length && <><h3>Payments</h3><div className="table-scroll"><table>
        <thead><tr><th scope="col">Receipt</th><th scope="col">Type</th><th scope="col">Method</th><th scope="col">Amount</th><th scope="col">Date</th><th scope="col"><span className="visually-hidden">Receipt</span></th></tr></thead>
        <tbody>{data.payments.map(item => <tr key={item.id}><td>{item.receipt_no}</td><td>{readable(item.kind)}</td><td>{readable(item.method)}</td><td>{money(item.amount)}</td><td>{when(item.created_at)}</td>
          <td><button className="button button-secondary" disabled={action.busy} onClick={() => action.run(async () => { setReceipt(await api<ReceiptData>('receipt_get', { id: item.id })) })}>Receipt</button></td></tr>)}</tbody>
      </table></div></>}
      {receipt && <article className="reservation receipt" aria-label="Receipt">
        <div className="panel-heading"><h3>{receipt.payment.receipt_no}</h3><span className="status">{readable(receipt.payment.kind)}</span></div>
        <p>{receipt.branch} · {receipt.booking} · {receipt.guest}</p>
        <p>{readable(receipt.payment.method)} · {money(receipt.payment.amount)} · {when(receipt.payment.created_at)}</p>
        <div className="toolbar"><button className="button button-primary" onClick={() => download(receipt)}>Download receipt</button>
          <button className="button button-secondary" onClick={() => setReceipt(undefined)}>Close</button></div>
      </article>}
    </>}
  </section>
}

export function BillingDesk() {
  const reservations = useHotel<Reservation[]>('reservation_list', { staff: true })
  const payments = useHotel<(Payment & { booking: string; branch: string })[]>('payments_list')
  const [filter, setFilter] = useState('')
  const [open, setOpen] = useState<Reservation>()
  const matches = (reservations.data || []).filter(item => ['confirmed', 'checked_in', 'checked_out'].includes(item.status)
    && (!filter || [item.code, item.guest, item.branch].some(value => value.toLowerCase().includes(filter.toLowerCase()))))
  return <div className="stack">
    <section className="panel"><div className="panel-heading"><h2>Billing and payments</h2>
      <label className="input-label">Find a booking<input value={filter} onChange={event => setFilter(event.target.value)} placeholder="Name or booking ID" /></label></div>
      <Alert>{reservations.error || payments.error}</Alert>
      {reservations.pending && <p role="status">Loading reservations…</p>}
      {!reservations.pending && !matches.length && <p>No billable reservations found.</p>}
      <div className="reservation-stack">{matches.slice(0, 30).map(item => <article className="reservation" key={item.id}>
        <div className="panel-heading"><div><h3>{item.code}</h3><p>{item.guest} · {item.branch} · {item.arrival} to {item.departure}</p></div>
          <button className="button button-secondary" onClick={() => setOpen(open?.id === item.id ? undefined : item)}>{open?.id === item.id ? 'Close bill' : 'Open bill'}</button></div>
      </article>)}</div>
    </section>
    {open && <Bill key={open.id} stay={open} staff onChange={payments.refresh} />}
    <section className="panel"><h2>Recent payments and refunds</h2>
      {payments.pending ? <p role="status">Loading payments…</p> : <RecordsTable rows={(payments.data || []).map(item => ({ ...item, amount: item.amount }))} columns={['receipt_no', 'booking', 'branch', 'kind', 'method', 'amount', 'created_at']} />}
    </section>
  </div>
}
