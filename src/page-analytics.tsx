import { useMemo, useState, type ReactNode } from 'react'
import { Alert, useAction, useHotel } from './components'
import { Dropdown } from './dropdown'
import { AreaChart } from './charts'
import { Columns, Donut, Spark } from './charts2'
import { Download, Refresh, TrendUp } from './icons'
import type { Row } from './operations/config'
import { Segmented, csv, download, shortDate, toast } from './ui'
import { compactTaka, taka } from './text'

type Daily = { date: string; revenue: number; occupancy: number; bookings: number }
type Analytics = { from: string; to: string; rooms_total: number; daily: Daily[]; by_type: { name: string; amount: number; nights: number }[]; status_mix: Record<string, number> }
type Branch = { branch_id: string; branch: string; reservations: number; cancellations: number; occupancy: number; revenue: number; expenses: number; purchases: number; maintenance: number; payroll: number; profit: number }
type Summary = { branches: Branch[]; totals: { revenue: number; profit: number } }

const dhakaToday = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Dhaka' }).format(new Date())
const shift = (day: string, by: number) => { const date = new Date(day + 'T12:00:00Z'); date.setUTCDate(date.getUTCDate() + by); return date.toISOString().slice(0, 10) }
const span = (from: string, to: string) => Math.round((Date.parse(to) - Date.parse(from)) / 864e5) + 1
const sum = (values: number[]) => values.reduce((total, value) => total + value, 0)
const presets = [['7d', 'Last 7 days'], ['30d', 'Last 30 days'], ['month', 'This month'], ['custom', 'Custom']] as const

function Kpi({ label, value, now, before, values, invert = false, hint }: { label: string; value: string; now: number; before: number; values: number[]; invert?: boolean; hint?: string }) {
  const change = before ? (now - before) / before * 100 : now ? 100 : 0
  const good = invert ? change <= 0 : change >= 0
  return <article className="kpi"><header><span>{label}</span><span className={'delta ' + (good ? 'up' : 'down')}>{change >= 0 ? '+' : ''}{Math.round(change)}%<TrendUp size={12} style={change < 0 ? { transform: 'scaleY(-1)' } : undefined} /></span></header>
    <strong>{value}</strong><Spark values={values} color={good ? '#4a4cf5' : '#dc2626'} /><small>{hint || 'vs previous period'}</small></article>
}

function Card({ title, aside, children, className = '' }: { title: string; aside?: ReactNode; children: ReactNode; className?: string }) {
  return <section className={'card ' + className}><header><h2>{title}</h2>{aside}</header>{children}</section>
}

export function AnalyticsPage() {
  const today = dhakaToday()
  const [preset, setPreset] = useState<(typeof presets)[number][0]>('30d')
  const [custom, setCustom] = useState({ from: shift(today, -29), to: today })
  const [branch, setBranch] = useState('')
  const range = preset === '7d' ? { from: shift(today, -6), to: today } : preset === '30d' ? { from: shift(today, -29), to: today }
    : preset === 'month' ? { from: today.slice(0, 8) + '01', to: today } : custom
  const days = span(range.from, range.to)
  const before = { from: shift(range.from, -days), to: shift(range.from, -1) }
  const branches = useHotel<Row[]>('catalog', { resource: 'branches' })
  const now = useHotel<Analytics>('analytics_daily', { ...range, branch_id: branch })
  const prev = useHotel<Analytics>('analytics_daily', { ...before, branch_id: branch })
  const summary = useHotel<Summary>('report_summary', { ...range, branch_id: branch })
  const action = useAction()
  const [draft, setDraft] = useState(custom)
  const data = now.data, last = prev.data, money = summary.data
  const numbers = useMemo(() => {
    const figures = (a?: Analytics) => {
      if (!a) return { revenue: 0, occupancy: 0, adr: 0, revpar: 0, bookings: 0, cancelRate: 0 }
      const roomRevenue = sum(a.by_type.map(row => row.amount)), nights = sum(a.by_type.map(row => row.nights)), total = sum(Object.values(a.status_mix))
      return { revenue: sum(a.daily.map(day => day.revenue)), occupancy: a.daily.length ? sum(a.daily.map(day => day.occupancy)) / a.daily.length : 0,
        adr: nights ? roomRevenue / nights : 0, revpar: a.rooms_total ? roomRevenue / (a.rooms_total * Math.max(a.daily.length, 1)) : 0, bookings: sum(a.daily.map(day => day.bookings)),
        cancelRate: total ? 100 * (a.status_mix.cancelled || 0) / total : 0 }
    }
    return { now: figures(data), before: figures(last) }
  }, [data, last])
  const costs = money ? { Payroll: sum(money.branches.map(row => row.payroll)), Expenses: sum(money.branches.map(row => row.expenses)),
    Purchases: sum(money.branches.map(row => row.purchases)), Maintenance: sum(money.branches.map(row => row.maintenance)) } : null
  const maxRevenue = Math.max(...(money?.branches.map(row => row.revenue) || [1]), 1)
  const statusTotal = data ? sum(Object.values(data.status_mix)) : 0
  const statusColors: Record<string, string> = { confirmed: '#4a4cf5', checked_in: '#10b981', checked_out: '#94a3b8', pending: '#f59e0b', cancelled: '#ef4444', cancel_requested: '#fb923c', rejected: '#f87171' }
  const label = (day: string) => shortDate(day)
  const loading = (now.pending || summary.pending) && !data
  const refresh = () => { now.refresh(); prev.refresh(); summary.refresh() }

  const exportCsv = () => {
    if (!data || !money) { toast('The report is still loading.'); return }
    download(`analytics-${range.from}-to-${range.to}.csv`, csv([
      ['Period', range.from + ' to ' + range.to, branch || 'All branches'], [],
      ['Metric', 'This period', 'Previous period'],
      ['Revenue', Math.round(numbers.now.revenue), Math.round(numbers.before.revenue)], ['Average occupancy %', numbers.now.occupancy.toFixed(1), numbers.before.occupancy.toFixed(1)],
      ['ADR', Math.round(numbers.now.adr), Math.round(numbers.before.adr)], ['RevPAR', Math.round(numbers.now.revpar), Math.round(numbers.before.revpar)],
      ['Bookings', numbers.now.bookings, numbers.before.bookings], ['Cancellation rate %', numbers.now.cancelRate.toFixed(1), numbers.before.cancelRate.toFixed(1)], [],
      ['Branch', 'Reservations', 'Cancellations', 'Occupancy %', 'Revenue', 'Expenses', 'Purchases', 'Maintenance', 'Payroll', 'Profit'],
      ...money.branches.map(row => [row.branch, row.reservations, row.cancellations, row.occupancy, row.revenue, row.expenses, row.purchases, row.maintenance, row.payroll, row.profit]), [],
      ['Date', 'Revenue', 'Occupancy %', 'Bookings'], ...data.daily.map(day => [day.date, day.revenue, day.occupancy, day.bookings]),
    ]))
    toast('CSV downloaded.')
  }

  return <div className="page analytics">
    <div className="page-top">
      <Segmented label="Period" value={preset} onChange={setPreset} options={presets.map(([key, name]) => ({ key, label: name }))} />
      {preset === 'custom' && <div className="range-inputs"><input type="date" aria-label="From" value={draft.from} max={draft.to} onChange={event => setDraft({ ...draft, from: event.target.value })} />
        <span>to</span><input type="date" aria-label="To" value={draft.to} min={draft.from} max={today} onChange={event => setDraft({ ...draft, to: event.target.value })} /></div>}
      <Dropdown label="Branch" value={branch} onChange={setBranch} options={[{ value: '', label: 'All branches' }, ...(branches.data || []).map(row => ({ value: row.id, label: String(row.name).replace(/^Nestora /, '') }))]} />
      <span className="spacer" />
      <button className="button button-secondary" disabled={action.busy} onClick={() => action.run(async () => {
        if (preset === 'custom') { if (!draft.from || !draft.to || draft.to < draft.from) throw new Error('Choose a valid date range.'); setCustom(draft) }
        refresh()
      }, 'Report updated.')}><Refresh size={15} /> Update report</button>
      <button className="button button-primary" onClick={exportCsv}><Download size={15} /> Download CSV</button>
    </div>
    <Alert>{now.error || summary.error || action.error}</Alert>
    {loading ? <p role="status">Loading analytics…</p> : data && money && costs && <>
      <p className="range-note">{label(range.from)} – {label(range.to)} · compared with {label(before.from)} – {label(before.to)}</p>
      <div className="kpi-row">
        <Kpi label="Revenue" value={compactTaka(numbers.now.revenue)} now={numbers.now.revenue} before={numbers.before.revenue} values={data.daily.map(day => day.revenue)} />
        <Kpi label="Avg. occupancy" value={numbers.now.occupancy.toFixed(1) + '%'} now={numbers.now.occupancy} before={numbers.before.occupancy} values={data.daily.map(day => day.occupancy)} />
        <Kpi label="ADR" value={taka(numbers.now.adr)} now={numbers.now.adr} before={numbers.before.adr} values={data.by_type.map(row => row.nights ? row.amount / row.nights : 0)} hint="average daily rate" />
        <Kpi label="RevPAR" value={taka(numbers.now.revpar)} now={numbers.now.revpar} before={numbers.before.revpar} values={data.daily.map(day => day.occupancy)} hint="revenue per available room" />
        <Kpi label="Bookings" value={String(numbers.now.bookings)} now={numbers.now.bookings} before={numbers.before.bookings} values={data.daily.map(day => day.bookings)} />
        <Kpi label="Cancellations" value={numbers.now.cancelRate.toFixed(1) + '%'} now={numbers.now.cancelRate} before={numbers.before.cancelRate} values={data.daily.map(day => day.bookings)} invert hint="of bookings" />
      </div>
      <div className="grid-2 wide-left">
        <Card title="Revenue" aside={<span className="chip-soft">{taka(numbers.now.revenue)}</span>}>
          <Columns data={data.daily.map(day => ({ label: label(day.date), value: Math.max(day.revenue, 0) }))} format={compactTaka} /></Card>
        <Card title="Where the money goes" aside={<span className="chip-soft">Profit {compactTaka(money.totals.profit)}</span>}>
          <Donut center={compactTaka(sum(Object.values(costs)))} sub="total costs" parts={[{ label: 'Payroll', value: costs.Payroll, color: '#4a4cf5' }, { label: 'Expenses', value: costs.Expenses, color: '#10b981' },
            { label: 'Purchases', value: costs.Purchases, color: '#f59e0b' }, { label: 'Maintenance', value: costs.Maintenance, color: '#ef4444' }]} /></Card>
      </div>
      <div className="grid-2">
        <Card title="Occupancy" aside={<span className="chip-soft">{numbers.now.occupancy.toFixed(0)}% average</span>}>
          <AreaChart label="Occupancy by day" points={data.daily.map(day => ({ label: label(day.date), value: day.occupancy }))} /></Card>
        <Card title="Revenue by room type">
          <ul className="hbars">{data.by_type.map(row => { const top = Math.max(...data.by_type.map(item => item.amount), 1)
            return <li key={row.name}><span>{row.name}</span><div className="track"><i style={{ width: Math.max(2, 100 * row.amount / top) + '%' }} /></div><b>{compactTaka(row.amount)}</b></li> })}</ul>
          <p className="range-note">{sum(data.by_type.map(row => row.nights))} room nights sold</p></Card>
      </div>
      <div className="grid-2 wide-left">
        <Card title="Branch performance">
          <ul className="branch-list">{money.branches.map(row => <li key={row.branch_id}>
            <div className="branch-name"><b>{row.branch.replace(/^Nestora /, '')}</b><small>{row.reservations} bookings · {row.occupancy}% occupied</small></div>
            <div className="track"><i style={{ width: Math.max(2, 100 * row.revenue / maxRevenue) + '%' }} /></div>
            <div className="branch-money"><b>{compactTaka(row.revenue)}</b><small className={row.profit < 0 ? 'neg' : 'pos'}>{row.profit < 0 ? '−' : '+'}{compactTaka(Math.abs(row.profit))} profit</small></div></li>)}</ul></Card>
        <Card title="Booking status" aside={<span className="chip-soft">{statusTotal} total</span>}>
          <div className="stack-bar" role="img" aria-label={Object.entries(data.status_mix).map(([name, count]) => `${name} ${count}`).join(', ')}>{Object.entries(data.status_mix).map(([name, count]) => <i key={name} style={{ flex: count, background: statusColors[name] || '#94a3b8' }} title={`${name}: ${count}`} />)}</div>
          <ul className="legend">{Object.entries(data.status_mix).sort((a, b) => b[1] - a[1]).map(([name, count]) => <li key={name}><i style={{ background: statusColors[name] || '#94a3b8' }} />{name.replaceAll('_', ' ')}<b>{count}</b></li>)}</ul></Card>
      </div>
    </>}
  </div>
}
