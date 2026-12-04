import { useState } from 'react'
import { Alert, money, useAction, useHotel } from './components'
import { localDate } from './home'
import type { Row } from './operations/config'

type BranchReport = { branch_id: string; branch: string; reservations: number; cancellations: number; room_nights: number; available_nights: number; occupancy: number
  revenue: number; expenses: number; purchases: number; maintenance: number; payroll: number; profit: number }
type Report = { from: string; to: string; branches: BranchReport[]; months: { month: string; revenue: number; costs: number }[]
  totals: { reservations: number; cancellations: number; revenue: number; profit: number; occupancy: number } }

function Bars({ rows, value, label }: { rows: BranchReport[]; value: (row: BranchReport) => number; label: string }) {
  const max = Math.max(1, ...rows.map(row => Math.abs(value(row))))
  return <div className="bars" role="img" aria-label={label + ' by branch: ' + rows.map(row => row.branch + ' ' + money(value(row))).join(', ')}>
    {rows.map(row => <div className="bar-row" key={row.branch_id}><span>{row.branch}</span>
      <div className="bar-track"><i className={value(row) < 0 ? 'negative' : ''} style={{ width: Math.max(2, 100 * Math.abs(value(row)) / max) + '%' }} /></div><strong>{money(value(row))}</strong></div>)}
  </div>
}

export function ReportsPage() {
  const today = localDate()
  const [range, setRange] = useState({ from: today.slice(0, 8) + '01', to: today, branch_id: '' })
  const report = useHotel<Report>('report_summary', range)
  const branches = useHotel<Row[]>('catalog', { resource: 'branches' })
  const action = useAction()
  const data = report.data
  const csv = () => {
    if (!data) return
    const header = ['Branch', 'Reservations', 'Cancellations', 'Occupancy %', 'Revenue', 'Expenses', 'Purchases', 'Maintenance', 'Payroll', 'Profit']
    const lines = data.branches.map(row => [row.branch, row.reservations, row.cancellations, row.occupancy, row.revenue, row.expenses, row.purchases, row.maintenance, row.payroll, row.profit])
    const text = [header, ...lines].map(line => line.map(cell => '"' + String(cell).replaceAll('"', '""') + '"').join(',')).join('\n')
    const url = URL.createObjectURL(new Blob([text], { type: 'text/csv' }))
    const link = document.createElement('a')
    link.href = url
    link.download = `branch-report-${data.from}-to-${data.to}.csv`
    link.click()
    URL.revokeObjectURL(url)
  }
  return <div className="stack"><section className="panel"><h2>Reports</h2>
    <form className="fields inline-form" onSubmit={event => {
      event.preventDefault()
      const form = new FormData(event.currentTarget)
      void action.run(async () => setRange({ from: String(form.get('from')), to: String(form.get('to')), branch_id: String(form.get('branch_id') || '') }))
    }}>
      <label>From<input type="date" name="from" defaultValue={range.from} required /></label>
      <label>To<input type="date" name="to" defaultValue={range.to} required /></label>
      <label>Branch<select name="branch_id" defaultValue={range.branch_id}><option value="">All branches</option>{branches.data?.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label>
      <button className="button button-primary">Update report</button>
      <button className="button button-secondary" type="button" onClick={csv} disabled={!data}>Download CSV</button>
    </form>
    <Alert>{report.error || action.error}</Alert>
    {report.pending && !data ? <p role="status">Loading report…</p> : data && <>
      <dl className="stat-tiles">
        <div><dt>Reservations</dt><dd>{data.totals.reservations}</dd></div><div><dt>Cancellations</dt><dd>{data.totals.cancellations}</dd></div>
        <div><dt>Occupancy</dt><dd>{data.totals.occupancy}%</dd></div><div><dt>Revenue</dt><dd>{money(data.totals.revenue)}</dd></div>
        <div><dt>Profit</dt><dd>{money(data.totals.profit)}</dd></div>
      </dl>
      <h3>Branch performance, {data.from} to {data.to}</h3>
      <div className="table-scroll"><table><thead><tr>{['Branch', 'Reservations', 'Cancelled', 'Occupancy', 'Revenue', 'Expenses', 'Purchases', 'Maintenance', 'Payroll', 'Profit'].map(name => <th scope="col" key={name}>{name}</th>)}</tr></thead>
        <tbody>{data.branches.map(row => <tr key={row.branch_id}><td>{row.branch}</td><td>{row.reservations}</td><td>{row.cancellations}</td><td>{row.occupancy}%</td><td>{money(row.revenue)}</td>
          <td>{money(row.expenses)}</td><td>{money(row.purchases)}</td><td>{money(row.maintenance)}</td><td>{money(row.payroll)}</td><td><strong>{money(row.profit)}</strong></td></tr>)}</tbody></table></div>
      {data.branches.length > 1 && <><h3>Compare revenue</h3><Bars rows={data.branches} value={row => row.revenue} label="Revenue" /><h3>Compare profit</h3><Bars rows={data.branches} value={row => row.profit} label="Profit" /></>}
      <h3>Monthly financial report</h3>
      <div className="table-scroll"><table><thead><tr><th scope="col">Month</th><th scope="col">Revenue</th><th scope="col">Operating costs</th><th scope="col">Net</th></tr></thead>
        <tbody>{data.months.map(row => <tr key={row.month}><td>{row.month}</td><td>{money(row.revenue)}</td><td>{money(row.costs)}</td><td>{money(row.revenue - row.costs)}</td></tr>)}</tbody></table></div>
      <p className="page-description">Costs combine recorded expenses, received purchases, resolved maintenance repairs and monthly payroll for active employees.</p>
    </>}
  </section></div>
}
