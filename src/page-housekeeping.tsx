import { useState, type FormEvent } from 'react'
import { api } from './api'
import { Alert, useAction, useHotel } from './components'
import { Plus } from './icons'
import type { Row } from './operations/config'
import { useAppSelector } from './store'
import { Dropdown } from './dropdown'
import { Avatar, Drawer, Empty, Person, shortDate } from './ui'

type Task = { id: string; room: string; room_id: string; branch: string; room_status: string; status: 'pending' | 'in_progress' | 'done'; due_on: string; note: string
  assignee: string | null; assignee_photo: string | null; employee_id: string | null }
const columns = [['pending', 'To clean', 'Rooms waiting for a housekeeper'], ['in_progress', 'Cleaning', 'In progress right now'], ['done', 'Ready', 'Finished in the last two days']] as const
const dhakaToday = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Dhaka' }).format(new Date())

export function HousekeepingPage() {
  const admin = useAppSelector(state => state.account.profile?.role === 'admin')
  const tasks = useHotel<Task[]>('hk_tasks')
  const people = useHotel<Row[]>('catalog', { resource: 'employees' }, admin)
  const depts = useHotel<Row[]>('catalog', { resource: 'departments' }, admin)
  const rooms = useHotel<Row[]>('catalog', { resource: 'rooms' }, admin)
  const branches = useHotel<Row[]>('catalog', { resource: 'branches' }, admin)
  const action = useAction()
  const [creating, setCreating] = useState(false)
  const today = dhakaToday()
  const cleaners = (people.data || []).filter(row => depts.data?.find(item => item.id === row.department_id)?.role === 'housekeeping')
  const list = tasks.data || []
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); tasks.refresh() }, done)
  const assign = (task: Task, employee: string) => run(() => api('hk_task_save', { id: task.id, employee_id: employee, due_on: task.due_on }), employee ? 'Task assigned.' : 'Task unassigned.')
  const next = (task: Task) => run(() => api('hk_task_update', { id: task.id, status: task.status === 'pending' ? 'in_progress' : 'done' }), task.status === 'pending' ? 'Cleaning started.' : 'Room is ready.')
  const roomLabel = (row: Row) => `${String(branches.data?.find(item => item.id === row.branch_id)?.name || '').replace(/^Nestora /, '')} · Room ${row.number}`
  const create = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const form = new FormData(event.currentTarget)
    void run(async () => { await api('hk_task_save', { room_id: form.get('room_id'), employee_id: form.get('employee_id'), due_on: form.get('due_on'), note: form.get('note') }); setCreating(false) }, 'Cleaning scheduled.')
  }
  const stats: [string, number, string][] = [['To clean', list.filter(item => item.status === 'pending').length, 'amber'], ['Cleaning', list.filter(item => item.status === 'in_progress').length, 'indigo'],
    ['Ready', list.filter(item => item.status === 'done').length, 'green'], ['Unassigned', list.filter(item => item.status !== 'done' && !item.employee_id).length, 'red']]
  return <div className="page">
    <div className="page-top"><div className="mini-stats">{stats.map(([name, count, tone]) => <span key={name} className={'mini ' + tone}><b>{count}</b>{name}</span>)}</div><span className="spacer" />
      {admin && <button className="button button-primary" onClick={() => setCreating(true)}><Plus size={15} /> New task</button>}</div>
    <Alert>{tasks.error || action.error}</Alert>
    {tasks.pending && !tasks.data ? <p role="status">Loading tasks…</p> : <div className="kanban">{columns.map(([status, title, hint]) => {
      const items = list.filter(task => task.status === status)
      return <section className="lane" key={status}><header><h2>{title}</h2><span className="count">{items.length}</span></header><p className="lane-hint">{hint}</p>
        {!items.length ? <Empty title="Nothing here" /> : items.map((task, i) => <article className="task-card" key={task.id} style={{ '--i': i } as React.CSSProperties}>
          <header><span className="room-badge">{task.room}</span><div className="grow"><b>{task.branch.replace(/^Nestora /, '')}</b>
            <small className={task.status !== 'done' && task.due_on < today ? 'neg' : ''}>{status === 'done' ? 'Done' : task.due_on === today ? 'Due today' : task.due_on < today ? 'Overdue · ' + shortDate(task.due_on) : 'Due ' + shortDate(task.due_on)}</small></div></header>
          {task.note && <p className="task-note">{task.note}</p>}
          <footer>
            {admin && status !== 'done' ? <Dropdown className="assign" label={'Assign room ' + task.room} value={task.employee_id || ''} onChange={value => void assign(task, value)} options={[{ value: '', label: 'Unassigned', photo: null }, ...cleaners.map(row => ({ value: row.id, label: String(row.name), photo: (row.photo as string | null) ?? null }))]} />
              : task.assignee ? <Person name={task.assignee} photo={task.assignee_photo} size={28} /> : <span className="hint">Unassigned</span>}
            {status !== 'done' && <button className={'button ' + (status === 'pending' ? 'button-primary' : 'button-secondary')} disabled={action.busy} onClick={() => next(task)}>{status === 'pending' ? 'Start' : 'Mark ready'}</button>}
          </footer></article>)}
      </section> })}</div>}
    <Drawer open={creating} onClose={() => setCreating(false)} title="New cleaning task">
      <form className="fields" onSubmit={create}>
        <label>Room<select name="room_id" required><option value="">Select a room</option>{rooms.data?.map(row => <option key={row.id} value={row.id}>{roomLabel(row)}</option>)}</select></label>
        <label>Assign to<select name="employee_id" defaultValue=""><option value="">Unassigned</option>{cleaners.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label>
        <label>Due date<input type="date" name="due_on" defaultValue={today} required /></label>
        <label>Note<input name="note" maxLength={200} placeholder="Optional" /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setCreating(false)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Schedule</button></div>
      </form>
    </Drawer>
  </div>
}
