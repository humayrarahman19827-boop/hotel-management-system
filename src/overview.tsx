import { useState, type ReactNode } from 'react'
import { Link } from 'react-router'
import { Alert, money, useHotel } from './components'
import { AreaChart, BarChart, Gauge } from './charts'
import { localDate } from './home'
import { Person, shortCode } from './ui'
import { Bed, Clock, Download, MessageSquare, People, Refresh, Repeat, Star, TrendUp } from './icons'
import type { Reservation } from './reservations'

type Pair = { value: number; previous: number }
type Overview = {
  period: string; from: string; to: string; rooms_total: number
  occupancy: Pair; available: Pair & { total: number }; reservations: Pair & { capacity: number }
  trend: { date: string; value: number }[]; revenue_by_type: { name: string; amount: number }[]
  performance: { occupancy: number[]; avg_stay: number[]; guests: number[]; check_ins: number[] }
  returning: Pair; rating: { average: number; count: number }
}

const periods = [['today', 'Today'], ['week', 'This Week'], ['month', 'This Month']] as const
const against = { today: 'yesterday', week: 'last week', month: 'last month' } as Record<string, string>
const compact = (value: number) => 'BDT ' + new Intl.NumberFormat('en', { notation: 'compact', maximumFractionDigits: 1 }).format(value)

function Delta({ now, before, points = false }: { now: number; before: number; points?: boolean }) {
  const change = points ? now - before : before ? (now - before) / before * 100 : now ? 100 : 0
  const up = change >= 0
  return <span className={'delta ' + (up ? 'up' : 'down')}>{up ? '+' : ''}{Math.round(change * 10) / 10}%<TrendUp size={13} style={up ? undefined : { transform: 'scaleY(-1)' }} /></span>
}

function Stat({ tone, icon, title, value, unit, from, before, now, gauge, max, points }: { tone: string; icon: ReactNode; title: string; value: string; unit: string; from: string
  before: string; now: number; gauge: number; max: number; points?: boolean; period?: string }) {
  const previous = Number(before.replace(/[^\d.-]/g, '')) || 0
  return <article className={'stat-card ' + tone}>
    <header><span className="tile">{icon}</span><h3>{title}</h3></header>
    <div className="stat-body"><div><strong>{value}</strong><span className="unit">{unit}</span><small>{from}</small></div><Gauge value={gauge} max={max} color={`var(--${tone})`} /></div>
    <footer><span>vs previous: <b>{before}</b></span><Delta now={now} before={previous} points={points} /></footer>
  </article>
}

export function Overview() {
  const [period, setPeriod] = useState<'today' | 'week' | 'month'>('week')
  const data = useHotel<Overview>('dashboard_overview', { period })
  const desk = useHotel<Reservation[]>('reservation_list', { staff: true })
  const today = localDate()
  const d = data.data
  const rows = desk.data || []
  const lists: [string, Reservation[]][] = [
    ['Awaiting confirmation', rows.filter(item => item.status === 'pending')],
    ['Arriving today', rows.filter(item => item.status === 'confirmed' && item.arrival === today)],
    ['In house', rows.filter(item => item.status === 'checked_in')],
  ]
  const label = (date: string) => period === 'month' ? date.slice(8) : new Intl.DateTimeFormat('en', period === 'week' ? { weekday: 'short' } : { day: 'numeric', month: 'short' }).format(new Date(date + 'T12:00:00'))
  const exportCsv = () => {
    if (!d) return
    const lines = [['Metric', 'Value', 'Previous'], ['Occupancy %', d.occupancy.value, d.occupancy.previous], ['Available rooms', d.available.value, d.available.previous],
      ['Reservations', d.reservations.value, d.reservations.previous], ...d.revenue_by_type.map(row => ['Revenue: ' + row.name, row.amount, '']),
      ...d.trend.map(point => ['Occupancy ' + point.date, point.value, ''])]
    const url = URL.createObjectURL(new Blob([lines.map(line => line.map(cell => '"' + String(cell).replaceAll('"', '""') + '"').join(',')).join('\n')], { type: 'text/csv' }))
    const link = document.createElement('a')
    link.href = url
    link.download = `overview-${d.period}-${d.from}.csv`
    link.click()
    URL.revokeObjectURL(url)
  }
  const perf: [string, number[], string][] = d ? [['Occupancy Rate', d.performance.occupancy, '%'], ['Average Stay', d.performance.avg_stay, ' Days'],
    ['Total Guests', d.performance.guests, ''], ['Check-ins', d.performance.check_ins, '']] : []
  return <div className="stack overview">
    <div className="overview-bar">
      <div className="tabs" role="tablist" aria-label="Period">{periods.map(([key, name]) => <button key={key} role="tab" aria-selected={period === key} className={period === key ? 'on' : ''} onClick={() => setPeriod(key)}>{name}</button>)}</div>
      <span className="spacer" />
      <button className="button button-secondary" onClick={() => { data.refresh(); desk.refresh() }}>Refresh <Refresh size={15} /></button>
      <button className="button button-primary" onClick={exportCsv} disabled={!d}>Export Data <Download size={15} /></button>
    </div>
    <Alert>{data.error || desk.error}</Alert>
    {data.pending && !d ? <p role="status">Loading overview…</p> : d && <>
      <div className="stat-row">
        <Stat tone="indigo" icon={<People size={20} />} title="Occupancy" value={String(Math.round(d.occupancy.value))} unit="%" from="from 100%" before={d.occupancy.previous + '%'} now={d.occupancy.value} gauge={d.occupancy.value} max={100} points />
        <Stat tone="green" icon={<Bed size={20} />} title="Available Rooms" value={String(d.available.value)} unit="" from={'from ' + d.available.total + ' rooms'} before={d.available.previous + ' rooms'} now={d.available.value} gauge={d.available.value} max={d.available.total} />
        <Stat tone="amber" icon={<MessageSquare size={20} />} title="Reservations" value={String(d.reservations.value)} unit="" from="bookings" before={String(d.reservations.previous)} now={d.reservations.value} gauge={d.reservations.value} max={Math.max(d.reservations.value, d.reservations.previous, 1) * 1.25} />
      </div>
      <p className="range-note">Compared with {against[d.period]}. Showing {d.from === d.to ? d.from : d.from + ' to ' + d.to}.</p>
      <div className="chart-row">
        <section className="card"><header><h2>Occupancy Trend</h2><span className="chip-soft">{periods.find(([key]) => key === period)![1]}</span></header>
          <AreaChart label="Occupancy trend" points={d.trend.map(point => ({ label: label(point.date), value: point.value }))} /></section>
        <section className="card"><header><h2>Revenue by Room Type</h2><span className="chip-soft">{periods.find(([key]) => key === period)![1]}</span></header>
          <BarChart bars={d.revenue_by_type.map(row => ({ label: row.name, value: row.amount }))} format={compact} />
          <p className="range-note">Total {money(d.revenue_by_type.reduce((sum, row) => sum + row.amount, 0))}</p></section>
      </div>
      <div className="chart-row low">
        <section className="card"><header><h2>Performance Review</h2></header>
          <table><thead><tr><th scope="col">Metric</th><th scope="col">{periods.find(([key]) => key === period)![1]}</th><th scope="col">Previous</th></tr></thead>
            <tbody>{perf.map(([name, [now, before], unit]) => <tr key={name}><td>{name}</td><td><b>{now}{unit}</b></td><td>{before}{unit}</td></tr>)}</tbody></table></section>
        <section className="card"><header><h2>Guest Trends</h2></header>
          <ul className="trend-list">
            <li><span className="tile soft"><Clock size={20} /></span><div><b>Average Stay</b><p>Guests stay {d.performance.avg_stay[0]} days on average, versus {d.performance.avg_stay[1]} {against[d.period] === 'yesterday' ? 'yesterday' : 'in the previous period'}.</p></div></li>
            <li><span className="tile soft"><Repeat size={20} /></span><div><b>Returning Guests</b><p>{d.returning.value}% of bookings came from repeat customers ({d.returning.previous}% before).</p></div></li>
            <li><span className="tile soft"><Star size={20} /></span><div><b>Guest Rating</b><p>{d.rating.count ? `${d.rating.average} out of 5 across ${d.rating.count} reviews.` : 'No reviews yet.'}</p></div></li>
          </ul></section>
      </div>
    </>}
    <div className="desk-row">{lists.map(([title, list]) => <section className="card" key={title}><header><h2>{title}</h2><span className="count">{list.length}</span></header>
      {desk.pending ? <p role="status">Loading…</p> : !list.length ? <p className="empty">Nothing here right now.</p> : <ul className="plain-list">{list.slice(0, 5).map(item =>
        <li key={item.id}><Person name={item.guest} photo={(item as Reservation & { guest_photo?: string | null }).guest_photo} size={32} sub={shortCode(item.code) + ' · ' + item.branch.replace(/^Nestora /, '')} /></li>)}</ul>}
      <Link className="view-all" to="/dashboard/reservations">View all →</Link></section>)}</div>
  </div>
}
