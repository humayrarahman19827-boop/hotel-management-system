import { useState } from 'react'
import { Alert, useHotel } from './components'
import { Bill } from './billing'
import { Columns, Donut } from './charts2'
import { Empty, Drawer, Person, Segmented, StatusPill, shortCode } from './ui'
import { compactTaka, readable, taka } from './text'
import type { Reservation } from './reservations'

type Overview = {
  from: string; to: string; collected: number; refunded: number; transactions: number
  by_method: { method: string; amount: number }[]; daily: { date: string; amount: number }[]; outstanding_total: number
  outstanding: { id: string; code: string; status: string; branch: string; guest: string; guest_photo: string | null; balance: number }[]
}
type Payment = { id: string; kind: 'payment' | 'refund'; amount: number; method: string; receipt_no: string; created_at: string; booking: string; guest: string; guest_photo: string | null; branch: string; reservation_id: string }

const dhakaToday = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Dhaka' }).format(new Date())
const shift = (day: string, by: number) => { const date = new Date(day + 'T12:00:00Z'); date.setUTCDate(date.getUTCDate() + by); return date.toISOString().slice(0, 10) }
const ranges = [['7', '7 days'], ['30', '30 days'], ['90', '90 days']] as const
const methodColors: Record<string, string> = { card: '#4a4cf5', bank_transfer: '#10b981', cash: '#f59e0b' }
const ago = (value: string) => { const minutes = Math.max(1, Math.round((Date.now() - Date.parse(value)) / 60000)); return minutes < 60 ? minutes + 'm ago' : minutes < 1440 ? Math.round(minutes / 60) + 'h ago' : Math.round(minutes / 1440) + 'd ago' }

export function RevenuePage() {
  const today = dhakaToday()
  const [range, setRange] = useState<(typeof ranges)[number][0]>('30')
  const [open, setOpen] = useState<{ id: string; status: string } | null>(null)
  const data = useHotel<Overview>('revenue_overview', { from: shift(today, -(Number(range) - 1)), to: today })
  const payments = useHotel<Payment[]>('payments_list')
  const net = data.data ? data.data.collected - data.data.refunded : 0
  const refreshAll = () => { data.refresh(); payments.refresh() }
  const label = (day: string) => new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric', timeZone: 'UTC' }).format(new Date(day + 'T12:00:00Z'))
  return <div className="page">
    <div className="page-top"><Segmented label="Period" value={range} onChange={setRange} options={ranges.map(([key, name]) => ({ key, label: 'Last ' + name }))} /></div>
    <Alert>{data.error || payments.error}</Alert>
    {data.pending && !data.data ? <p role="status">Loading revenue…</p> : data.data && <>
      <div className="kpi-row four">
        <article className="kpi"><header><span>Collected</span></header><strong>{compactTaka(data.data.collected)}</strong><small>{data.data.transactions} transactions</small></article>
        <article className="kpi"><header><span>Refunded</span></header><strong>{compactTaka(data.data.refunded)}</strong><small>returned to guests</small></article>
        <article className="kpi accent"><header><span>Net revenue</span></header><strong>{compactTaka(net)}</strong><small>collected − refunds</small></article>
        <article className="kpi warn"><header><span>Outstanding</span></header><strong>{compactTaka(data.data.outstanding_total)}</strong><small>{data.data.outstanding.length ? 'across open bills' : 'all settled'}</small></article>
      </div>
      <div className="grid-2 wide-left">
        <section className="card"><header><h2>Daily collections</h2><span className="chip-soft">{label(data.data.from)} – {label(data.data.to)}</span></header>
          <Columns data={data.data.daily.map(day => ({ label: label(day.date), value: Math.max(day.amount, 0) }))} format={compactTaka} /></section>
        <section className="card"><header><h2>Payment methods</h2></header>
          {data.data.by_method.length ? <Donut center={compactTaka(net)} sub="net" parts={data.data.by_method.map(row => ({ label: readable(row.method), value: Math.max(row.amount, 0), color: methodColors[row.method] || '#94a3b8' }))} /> : <Empty title="No payments yet" />}</section>
      </div>
      <div className="grid-2">
        <section className="card"><header><h2>Outstanding balances</h2><span className="count">{data.data.outstanding.length}</span></header>
          {!data.data.outstanding.length ? <Empty title="Everything is paid" hint="No open balances." /> : <ul className="rows">{data.data.outstanding.map(row => <li key={row.id}>
            <Person name={row.guest} photo={row.guest_photo} sub={shortCode(row.code) + ' · ' + row.branch.replace(/^Nestora /, '')} />
            <StatusPill status={row.status} label={row.status === 'confirmed' ? 'Upcoming' : undefined} />
            <b className="amount">{taka(row.balance)}</b><button className="button button-secondary" onClick={() => setOpen({ id: row.id, status: row.status })}>Collect</button></li>)}</ul>}</section>
        <section className="card"><header><h2>Recent transactions</h2></header>
          {payments.pending && !payments.data ? <p role="status">Loading…</p> : !payments.data?.length ? <Empty title="No transactions yet" /> : <ul className="rows">{payments.data.slice(0, 8).map(item => <li key={item.id}>
            <Person name={item.guest} photo={item.guest_photo} sub={readable(item.method) + ' · ' + ago(item.created_at)} />
            <b className={'amount ' + (item.kind === 'refund' ? 'neg' : 'pos')}>{item.kind === 'refund' ? '−' : '+'}{taka(item.amount)}</b>
            <button className="link-button" onClick={() => setOpen({ id: item.reservation_id, status: 'confirmed' })}>{shortCode(item.booking)}</button></li>)}</ul>}</section>
      </div>
    </>}
    <Drawer open={!!open} onClose={() => setOpen(null)} title="Bill and payments">
      {open && <Bill key={open.id} stay={{ id: open.id, status: open.status } as Reservation} staff onChange={refreshAll} />}
    </Drawer>
  </div>
}
