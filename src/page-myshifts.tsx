import { Alert, useHotel } from './components'
import { Empty, Person, StatusPill, shortDate } from './ui'
import { readable } from './text'
import type { Row } from './operations/config'
import { useAppSelector } from './store'

type Schedule = { employee: { name: string; designation: string; branch: string; department: string } | null; shifts: Row[]; attendance: Row[] }
const clock = (value: string) => { const [h, m] = value.split(':').map(Number); return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h < 12 ? 'AM' : 'PM'}` }

export function MyShiftsPage() {
  const result = useHotel<Schedule>('my_schedule')
  const profile = useAppSelector(state => state.account.profile)
  const data = result.data
  return <div className="page">
    <Alert>{result.error}</Alert>
    {result.pending && !data ? <p role="status">Loading schedule…</p> : !data?.employee ? <Empty title="No employee record yet" hint="Ask an administrator to add you using this account's email." /> : <>
      <section className="card profile-card"><Person name={data.employee.name} photo={profile?.photo} size={56} sub={`${data.employee.designation || 'Team member'} · ${data.employee.department} · ${data.employee.branch.replace(/^Nestora /, '')}`} /></section>
      <div className="grid-2">
        <section className="card"><header><h2>Upcoming shifts</h2><span className="count">{data.shifts.length}</span></header>
          {!data.shifts.length ? <Empty title="No shifts scheduled" /> : <ul className="rows">{data.shifts.map(shift => <li key={shift.id}>
            <span className="date-tile"><b>{shortDate(String(shift.shift_date)).split(' ')[1]}</b>{shortDate(String(shift.shift_date)).split(' ')[0]}</span>
            <span className="person-text"><b>{clock(String(shift.starts))} – {clock(String(shift.ends))}</b><small>{String(shift.note || 'Shift')}</small></span></li>)}</ul>}</section>
        <section className="card"><header><h2>Attendance</h2><span className="chip-soft">Last 30 days</span></header>
          {!data.attendance.length ? <Empty title="No attendance records" /> : <ul className="rows">{data.attendance.map(row => <li key={row.id}>
            <span className="person-text"><b>{shortDate(String(row.work_date))}</b><small>{row.clock_in ? 'In ' + clock(String(row.clock_in)) : readable(String(row.note || ''))}</small></span><StatusPill status={String(row.status)} /></li>)}</ul>}</section>
      </div></>}
  </div>
}
