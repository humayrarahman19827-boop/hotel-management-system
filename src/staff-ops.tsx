import { useState } from 'react'
import { api } from './api'
import { Alert, formValues, money, readable, useAction, useHotel } from './components'
import { FieldInput, RecordsTable, readFields } from './operations/collections'
import type { Field, Row } from './operations/config'
import { useAppSelector } from './store'

const employeeChoice = (label: string): Field => ({ key: 'employee_id', label, type: 'select', source: 'employees' })

type Task = { id: string; room: string; branch: string; room_status: string; status: string; due_on: string; note: string; assignee: string | null; employee_id: string | null }

export function HousekeepingBoard() {
  const admin = useAppSelector(state => state.account.profile?.role === 'admin')
  const tasks = useHotel<Task[]>('hk_tasks')
  const everyone = useHotel<Row[]>('catalog', { resource: 'employees' }, admin)
  const depts = useHotel<Row[]>('catalog', { resource: 'departments' }, admin)
  const staff = { ...everyone, data: everyone.data?.filter(row => depts.data?.find(item => item.id === row.department_id)?.role === 'housekeeping') }
  const action = useAction()
  const [revision, setRevision] = useState(0)
  const next: Record<string, string> = { pending: 'in_progress', in_progress: 'done' }
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); tasks.refresh() }, done)
  return <div className="stack">
    {admin && <section className="panel"><h2>Schedule a cleaning</h2>
      <form className="fields" key={revision} onSubmit={event => {
        const fields = [{ key: 'room_id', label: 'Room', type: 'select', source: 'rooms', required: true }, employeeChoice('Assign to'), { key: 'due_on', label: 'Due date', type: 'date' }, { key: 'note', label: 'Notes' }] as Field[]
        const data = readFields(event, fields)
        void run(async () => { await api('hk_task_save', data); setRevision(value => value + 1) }, 'Cleaning scheduled.')
      }}>
        <div className="form-grid"><FieldInput field={{ key: 'room_id', label: 'Room', type: 'select', source: 'rooms', required: true }} />
          <label>Assign to<select name="employee_id" defaultValue=""><option value="">Unassigned</option>{staff.data?.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label><FieldInput field={{ key: 'due_on', label: 'Due date', type: 'date' }} />
          <FieldInput field={{ key: 'note', label: 'Notes' }} /></div>
        <button className="button button-primary" disabled={action.busy}>Schedule cleaning</button>
      </form></section>}
    <section className="panel"><h2>Housekeeping</h2>
      <Alert>{tasks.error || action.error || staff.error}</Alert><Alert success>{action.message}</Alert>
      {tasks.pending ? <p role="status">Loading tasks…</p> : !tasks.data?.length && <p>No cleaning tasks right now. Rooms appear here automatically after check-out.</p>}
      <div className="reservation-stack">{tasks.data?.map(task => <article className="reservation" key={task.id}>
        <div className="panel-heading"><div><h3>Room {task.room}</h3><p>{task.branch} · due {task.due_on} · room is {task.room_status}{task.assignee ? ' · ' + task.assignee : ' · unassigned'}</p></div>
          <span className="status">{readable(task.status)}</span></div>
        {task.note && <p>{task.note}</p>}
        {task.status !== 'done' && <form className="fields inline-form" onSubmit={event => {
          const fields = formValues(event)
          void run(async () => { await api('hk_task_save', { id: task.id, due_on: fields.due_on, employee_id: fields.employee_id }) }, 'Task updated.')
        }}>
          {admin && <label>Assigned to<select name="employee_id" defaultValue={task.employee_id || ''}><option value="">Unassigned</option>{staff.data?.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label>}
          <label>Due date<input type="date" name="due_on" defaultValue={task.due_on} required /></label>
          <button className="button button-secondary" disabled={action.busy}>Save schedule</button>
        </form>}
        {next[task.status] && <div className="toolbar"><button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('hk_task_update', { id: task.id, status: next[task.status] }), 'Room status updated.')}>
          {task.status === 'pending' ? 'Start cleaning' : 'Mark room clean'}</button></div>}
      </article>)}</div>
    </section></div>
}

type Issue = { id: string; title: string; detail: string; priority: string; status: string; cost: number; branch: string; room: string | null; assignee: string | null; reporter: string }

export function MaintenanceDesk() {
  const role = useAppSelector(state => state.account.profile?.role)
  const issues = useHotel<Issue[]>('maint_list')
  const branches = useHotel<Row[]>('catalog', { resource: 'branches' })
  const everyone = useHotel<Row[]>('catalog', { resource: 'employees' }, role === 'admin')
  const depts = useHotel<Row[]>('catalog', { resource: 'departments' }, role === 'admin')
  const team = { data: everyone.data?.filter(row => depts.data?.find(item => item.id === row.department_id)?.role === 'maintenance') }
  const action = useAction()
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); issues.refresh() }, done)
  return <div className="stack">
    <section className="panel"><h2>Report a maintenance issue</h2>
      <form className="fields" onSubmit={event => {
        const form = event.currentTarget
        const fields = formValues(event)
        void run(async () => { await api('maint_report', fields); form.reset() }, 'Issue reported.')
      }}>
        <div className="form-grid">
          <label>Branch<select name="branch_id" required><option value="">Select</option>{branches.data?.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label>
          <label>Priority<select name="priority" defaultValue="normal">{['low', 'normal', 'high', 'urgent'].map(item => <option key={item} value={item}>{readable(item)}</option>)}</select></label>
          <label>Issue<input name="title" maxLength={150} required placeholder="Damaged equipment or room fault" /></label>
          <label>Details<textarea name="detail" maxLength={1500} /></label>
        </div>
        <button className="button button-primary" disabled={action.busy}>Report issue</button>
      </form></section>
    <section className="panel"><h2>Maintenance requests</h2>
      <Alert>{issues.error || action.error}</Alert><Alert success>{action.message}</Alert>
      {issues.pending ? <p role="status">Loading requests…</p> : !issues.data?.length && <p>No maintenance requests.</p>}
      <div className="reservation-stack">{issues.data?.map(issue => <article className="reservation" key={issue.id}>
        <div className="panel-heading"><div><h3>{issue.title}</h3><p>{issue.branch} · {readable(issue.priority)} priority · reported by {issue.reporter}{issue.assignee ? ' · assigned to ' + issue.assignee : ''}</p></div><span className="status">{readable(issue.status)}</span></div>
        {issue.detail && <p>{issue.detail}</p>}{issue.status === 'resolved' && <p>Repair cost {money(issue.cost)}</p>}
        {role === 'admin' && ['open', 'assigned'].includes(issue.status) && <form className="fields inline-form" onSubmit={event => {
          const fields = formValues(event)
          void run(async () => { await api('maint_assign', { id: issue.id, employee_id: fields.employee_id }) }, 'Task assigned.')
        }}><label>Assign to<select name="employee_id" required><option value="">Select employee</option>{team.data?.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label>
          <button className="button button-secondary" disabled={action.busy}>Assign</button></form>}
        {['admin', 'maintenance'].includes(role || '') && issue.status === 'assigned' && <div className="toolbar"><button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('maint_update', { id: issue.id, status: 'in_progress' }), 'Work started.')}>Start work</button></div>}
        {['admin', 'maintenance'].includes(role || '') && issue.status === 'in_progress' && <form className="fields inline-form" onSubmit={event => {
          const fields = formValues(event)
          void run(async () => { await api('maint_update', { id: issue.id, status: 'resolved', cost: Number(fields.cost || 0) }) }, 'Request resolved.')
        }}><label>Repair cost (BDT)<input name="cost" type="number" min="0" step="0.01" defaultValue="0" required /></label>
          <button className="button button-primary" disabled={action.busy}>Mark resolved</button></form>}
      </article>)}</div></section></div>
}

type Schedule = { employee: { name: string; designation: string; branch: string; department: string } | null; shifts: Row[]; attendance: Row[] }

export function MySchedule() {
  const result = useHotel<Schedule>('my_schedule')
  const data = result.data
  return <section className="panel"><h2>My shifts and attendance</h2><Alert>{result.error}</Alert>
    {result.pending ? <p role="status">Loading schedule…</p> : !data?.employee ? <p>Your account is not linked to an employee record yet. Ask an administrator to add you using this account’s email.</p> : <>
      <p>{data.employee.name} · {data.employee.designation || 'Team member'} · {data.employee.department}, {data.employee.branch}</p>
      <h3>Upcoming shifts</h3><RecordsTable rows={data.shifts} columns={['shift_date', 'starts', 'ends', 'note']} />
      <h3>Attendance, last 30 days</h3><RecordsTable rows={data.attendance} columns={['work_date', 'status', 'clock_in', 'clock_out', 'note']} />
    </>}
  </section>
}
