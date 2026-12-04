import { useMemo, useRef, useState } from 'react'
import { Link } from 'react-router'
import { AlertTriangle, CalendarDays, CheckCircle2, ChevronDown, ChevronLeft, ChevronRight, Clock, Layers, Plus, Search } from './icons'
import { api } from './api'
import { Dropdown } from './dropdown'
import { Alert, formValues, useAction, useHotel } from './components'
import { localDate } from './home'
import type { Row } from './operations/config'

type Dept = Row & { name: string }
type Staff = Row & { name: string; department_id: string; designation: string; photo?: string | null }
type Shift = Row & { employee_id: string; shift_date: string; starts: string; ends: string; note: string }
type Attend = Row & { employee_id: string; work_date: string; status: string }

const iso = (date: Date) => date.toISOString().slice(0, 10)
const shiftDay = (day: string, by: number) => { const date = new Date(day + 'T12:00:00Z'); date.setUTCDate(date.getUTCDate() + by); return iso(date) }
const mondayOf = (day: string) => shiftDay(day, -((new Date(day + 'T12:00:00Z').getUTCDay() + 6) % 7))
const clock = (value: string) => { const [h, m] = value.split(':').map(Number); return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h < 12 ? 'AM' : 'PM'}` }
const minutes = (value: string) => { const [h, m] = value.split(':').map(Number); return h * 60 + m }
const length = (shift: Shift) => { const span = minutes(shift.ends) - minutes(shift.starts); return span > 0 ? span : span + 1440 }
const short = (day: string) => new Intl.DateTimeFormat('en-US', { month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC' }).format(new Date(day + 'T12:00:00Z'))
const colors = ['#2563eb', '#ea580c', '#0d9488', '#7c3aed', '#be185d']
const statusLabel: Record<string, [string, string]> = { absent: ['OFF', 'red'], leave: ['Leave', 'amber'], late: ['Late', 'amber'] }

export function StaffSchedule() {
  const [week, setWeek] = useState(mondayOf(localDate()))
  const [search, setSearch] = useState('')
  const [dept, setDept] = useState('')
  const [hidden, setHidden] = useState<string[]>([])
  const depts = useHotel<Dept[]>('catalog', { resource: 'departments', manage: true })
  const staff = useHotel<Staff[]>('catalog', { resource: 'employees' })
  const shifts = useHotel<Shift[]>('catalog', { resource: 'shifts', manage: true })
  const attendance = useHotel<Attend[]>('catalog', { resource: 'attendance', manage: true })
  const action = useAction()
  const dialog = useRef<HTMLDialogElement>(null)
  const days = Array.from({ length: 7 }, (_, index) => shiftDay(week, index))
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
  const weekShifts = (shifts.data || []).filter(item => item.shift_date >= days[0] && item.shift_date <= days[6])
  const weekAttendance = (attendance.data || []).filter(item => item.work_date >= days[0] && item.work_date <= days[6])

  const stats = useMemo(() => {
    const hours = new Map<string, number>(), conflicts = new Set<string>()
    for (const shift of weekShifts) hours.set(shift.employee_id, (hours.get(shift.employee_id) || 0) + length(shift) / 60)
    for (const a of weekShifts) for (const b of weekShifts) if (a.id < b.id && a.employee_id === b.employee_id && a.shift_date === b.shift_date
      && minutes(a.starts) < minutes(b.starts) + length(b) && minutes(b.starts) < minutes(a.starts) + length(a)) conflicts.add(a.employee_id)
    const overtime = [...hours.values()].filter(value => value > 40).length
    const idle = (staff.data || []).filter(person => !hours.has(person.id)).length
    return { hours, conflicts, overtime, idle }
  }, [weekShifts, staff.data])

  const order = ['Housekeeping', 'Front office', 'Maintenance', 'Food and beverage', 'Administration']
  const rank = (name: string) => order.includes(name) ? order.indexOf(name) : order.length
  const groups = [...(depts.data || [])].sort((a, b) => rank(a.name) - rank(b.name) || a.name.localeCompare(b.name)).map(department => ({ department, people: (staff.data || []).filter(person => person.department_id === department.id
    && (!search || person.name.toLowerCase().includes(search.toLowerCase()))) })).filter(group => group.people.length && (!dept || group.department.id === dept))
    .map((group, index) => ({ ...group, index }))
  const loading = depts.pending || staff.pending || shifts.pending || attendance.pending
  const error = depts.error || staff.error || shifts.error || attendance.error

  return <div className="stack schedule">
    <div className="page-head"><div><h1>Staff Management</h1>
      <p>{short(days[0]).replace(/, \d+$/, '')} – {short(days[6]).replace(/, \d+$/, '')} · {staff.data?.length || 0} staff across {depts.data?.length || 0} departments</p></div></div>
    <div className="schedule-bar">
      <div className="date-pill"><button aria-label="Previous week" onClick={() => setWeek(shiftDay(week, -7))}><ChevronLeft size={15} /></button>
        <CalendarDays size={15} aria-hidden /><span>{short(days[0])} - {short(days[6])}</span>
        <button aria-label="Next week" onClick={() => setWeek(shiftDay(week, 7))}><ChevronRight size={15} /></button></div>
      <span className="warn"><AlertTriangle size={14} aria-hidden /> Shift Warning{stats.idle ? ` (${stats.idle} unscheduled)` : ''}</span>
      <span className={'chip' + (stats.overtime ? ' red' : '')}>{stats.overtime} Overtime</span>
      <span className={'chip' + (stats.conflicts.size ? ' red' : '')}>{stats.conflicts.size} {stats.conflicts.size === 1 ? 'Conflict' : 'Conflicts'}</span>
      <span className="spacer" />
      <button className="button button-secondary" disabled={!stats.conflicts.size} onClick={() => document.querySelector('.cell.conflict')?.scrollIntoView({ block: 'center', behavior: 'smooth' })}><CheckCircle2 size={15} aria-hidden /> Fix warnings</button>
      <button className="button button-primary" onClick={() => dialog.current?.showModal()}><Plus size={15} aria-hidden /> Add shift</button>
    </div>
    <hr className="dashed" />
    <div className="schedule-tools">
      <label className="search-field"><Search size={15} aria-hidden /><input value={search} onChange={event => setSearch(event.target.value)} placeholder="Search Staff..." aria-label="Search staff" /></label>
      <Dropdown label="Department" value={dept} onChange={setDept} options={[{ value: '', label: 'All Departments' }, ...(depts.data || []).map(item => ({ value: item.id, label: item.name }))]} />
      <span className="spacer" />
      <Link className="button button-secondary" to="/dashboard/employees"><Plus size={15} aria-hidden /> Add Staff</Link>
    </div>
    <Alert>{error}</Alert>
    {loading && <p role="status">Loading schedule…</p>}
    {!loading && !groups.length && <p className="empty card-pad">No staff match. Add departments and employees under Setup.</p>}
    {groups.map(({ department, index, people }) => {
      const closed = hidden.includes(department.id)
      return <section className="dept-card" key={department.id}>
        <header><button className="collapse-dept" aria-expanded={!closed} onClick={() => setHidden(closed ? hidden.filter(id => id !== department.id) : [...hidden, department.id])}>
          <ChevronDown size={16} style={{ transform: closed ? 'rotate(-90deg)' : undefined }} aria-hidden /><h2>{department.name} Department</h2></button>
          <Link className="view-all" to="/dashboard/employees">View All →</Link></header>
        {!closed && <div className="grid-scroll"><div className="week-grid" role="table" aria-label={department.name + ' weekly schedule'}>
          <div className="row head" role="row"><div className="who" role="columnheader">Name Staff</div>{names.map((name, i) => <div key={name} role="columnheader" title={days[i]}>{name}<small>{days[i].slice(8)}</small></div>)}</div>
          {people.map(person => <div className="row" role="row" key={person.id}>
            <div className="who" role="rowheader">{person.photo ? <img className="avatar" src={person.photo} alt="" loading="lazy" referrerPolicy="no-referrer" />
              : <span className="avatar" style={{ background: colors[(person.name.charCodeAt(0) + index) % colors.length] }}>{person.name.split(/\s+/).map(part => part[0]).join('').slice(0, 2).toUpperCase()}</span>}
              <b>{person.name}</b><div className="meta"><span className="meta-chip"><Clock size={13} aria-hidden /> {Math.round(stats.hours.get(person.id) || 0)} hrs</span>
                <span className="meta-chip plain">{person.designation || 'Regular Shift'}</span></div></div>
            {days.map(day => {
              const mine = weekShifts.filter(item => item.employee_id === person.id && item.shift_date === day)
              const status = weekAttendance.find(item => item.employee_id === person.id && item.work_date === day && statusLabel[item.status])
              const clash = stats.conflicts.has(person.id) && mine.length > 1
              return <div key={day} role="cell" className={'cell' + (status ? ' off' : '') + (clash ? ' conflict' : '')}>
                {mine.map(shift => { const text = `${shift.note ? shift.note + ' ' : ''}(${clock(shift.starts)}–${clock(shift.ends)})`
                  return <span key={shift.id} className={'shift tone' + (index % 2)} title={text}>{text}</span> })}
                {status && <span className={'state ' + statusLabel[status.status][1]}><i />{statusLabel[status.status][0]}</span>}
              </div>
            })}
          </div>)}
        </div></div>}
      </section>
    })}
    <dialog ref={dialog} className="dash-dialog" onClose={() => action.run(async () => undefined)}>
      <form className="fields" method="dialog" onSubmit={event => {
        const form = event.currentTarget
        const values = formValues(event)
        void action.run(async () => { await api('catalog', { resource: 'shifts', operation: 'save', data: values }); form.reset(); dialog.current?.close(); shifts.refresh() }, 'Shift added.')
      }}>
        <h2>Add shift</h2>
        <label>Employee<select name="employee_id" required><option value="">Select</option>{staff.data?.map(person => <option key={person.id} value={person.id}>{person.name}</option>)}</select></label>
        <label>Date<input type="date" name="shift_date" defaultValue={days[0]} required /></label>
        <div className="form-grid"><label>Starts<input type="time" name="starts" defaultValue="08:00" required /></label><label>Ends<input type="time" name="ends" defaultValue="16:00" required /></label></div>
        <label>Label<input name="note" maxLength={300} placeholder="Morning shift" /></label>
        <Alert>{action.error}</Alert>
        <div className="toolbar"><button className="button button-primary" disabled={action.busy}>Save shift</button><button className="button button-secondary" type="button" onClick={() => dialog.current?.close()}>Cancel</button></div>
      </form>
    </dialog>
    <Alert success>{action.message}</Alert>
  </div>
}
