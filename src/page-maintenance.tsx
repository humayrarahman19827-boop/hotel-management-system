import { useState } from 'react'
import { api } from './api'
import { Alert, useAction, useHotel } from './components'
import { Plus } from './icons'
import type { Row } from './operations/config'
import { useAppSelector } from './store'
import { Dropdown } from './dropdown'
import { Drawer, Empty, Person, StatusPill } from './ui'
import { taka } from './text'

type Issue = { id: string; title: string; detail: string; priority: string; status: string; cost: number; branch: string; room: string | null; employee_id: string | null
  assignee: string | null; assignee_photo: string | null; reporter: string; reporter_photo: string | null }
const lanes = [['open', 'Open', ['open', 'assigned']], ['progress', 'In progress', ['in_progress']], ['resolved', 'Resolved', ['resolved']]] as const

export function MaintenancePage() {
  const role = useAppSelector(state => state.account.profile?.role)
  const admin = role === 'admin'
  const canWork = admin || role === 'maintenance'
  const issues = useHotel<Issue[]>('maint_list')
  const branches = useHotel<Row[]>('catalog', { resource: 'branches' })
  const everyone = useHotel<Row[]>('catalog', { resource: 'employees' }, admin)
  const depts = useHotel<Row[]>('catalog', { resource: 'departments' }, admin)
  const team = (everyone.data || []).filter(row => depts.data?.find(item => item.id === row.department_id)?.role === 'maintenance')
  const action = useAction()
  const [reporting, setReporting] = useState(false)
  const [resolving, setResolving] = useState<Issue | null>(null)
  const list = issues.data || []
  const run = (work: () => Promise<unknown>, done: string) => action.run(async () => { await work(); issues.refresh(); setReporting(false); setResolving(null) }, done)
  return <div className="page">
    <div className="page-top"><div className="mini-stats"><span className="mini amber"><b>{list.filter(item => ['open', 'assigned'].includes(item.status)).length}</b>Open</span>
      <span className="mini indigo"><b>{list.filter(item => item.status === 'in_progress').length}</b>In progress</span>
      <span className="mini red"><b>{list.filter(item => item.priority === 'urgent' && item.status !== 'resolved').length}</b>Urgent</span></div>
      <span className="spacer" /><button className="button button-primary" onClick={() => setReporting(true)}><Plus size={15} /> Report issue</button></div>
    <Alert>{issues.error || action.error}</Alert>
    {issues.pending && !issues.data ? <p role="status">Loading requests…</p> : <div className="kanban">{lanes.map(([key, title, statuses]) => {
      const items = list.filter(item => (statuses as readonly string[]).includes(item.status))
      return <section className="lane" key={key}><header><h2>{title}</h2><span className="count">{items.length}</span></header>
        {!items.length ? <Empty title="Nothing here" /> : items.map((item, i) => <article className="task-card" key={item.id} style={{ '--i': i } as React.CSSProperties}>
          <header><div className="grow"><b>{item.title}</b><small>{item.branch.replace(/^Nestora /, '')}{item.room ? ' · Room ' + item.room : ''}</small></div><StatusPill status={item.priority} /></header>
          {item.detail && <p className="task-note">{item.detail}</p>}
          <div className="people"><Person name={item.reporter} photo={item.reporter_photo} size={26} sub="Reported" />{item.assignee && <Person name={item.assignee} photo={item.assignee_photo} size={26} sub="Assigned" />}</div>
          <footer>
            {item.status === 'resolved' ? <span className="hint">Cost {taka(item.cost)}</span> : admin && ['open', 'assigned'].includes(item.status)
              ? <Dropdown className="assign" label={'Assign ' + item.title} placeholder="Assign to…" value={item.employee_id || ''} onChange={value => value && void run(() => api('maint_assign', { id: item.id, employee_id: value }), 'Task assigned.')} options={team.map(row => ({ value: row.id, label: String(row.name), photo: (row.photo as string | null) ?? null }))} /> : <span />}
            {canWork && item.status === 'assigned' && <button className="button button-primary" disabled={action.busy} onClick={() => run(() => api('maint_update', { id: item.id, status: 'in_progress' }), 'Work started.')}>Start</button>}
            {canWork && item.status === 'in_progress' && <button className="button button-primary" onClick={() => setResolving(item)}>Resolve</button>}
          </footer></article>)}</section> })}</div>}
    <Drawer open={reporting} onClose={() => setReporting(false)} title="Report an issue">
      <form className="fields" onSubmit={event => { event.preventDefault(); const form = new FormData(event.currentTarget)
        void run(() => api('maint_report', { branch_id: form.get('branch_id'), priority: form.get('priority'), title: form.get('title'), detail: form.get('detail') }), 'Issue reported.') }}>
        <label>What is wrong?<input name="title" maxLength={150} required placeholder="e.g. Air conditioner not cooling" autoFocus /></label>
        <label>Branch<select name="branch_id" required><option value="">Select</option>{branches.data?.map(row => <option key={row.id} value={row.id}>{String(row.name)}</option>)}</select></label>
        <label>Priority<select name="priority" defaultValue="normal"><option value="low">Low</option><option value="normal">Normal</option><option value="high">High</option><option value="urgent">Urgent</option></select></label>
        <label>Details<textarea name="detail" maxLength={1500} placeholder="Optional" /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setReporting(false)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Report</button></div>
      </form>
    </Drawer>
    <Drawer open={!!resolving} onClose={() => setResolving(null)} title="Resolve issue">
      {resolving && <form className="fields" onSubmit={event => { event.preventDefault(); const form = new FormData(event.currentTarget)
        void run(() => api('maint_update', { id: resolving.id, status: 'resolved', cost: Number(form.get('cost') || 0) }), 'Issue resolved.') }}>
        <p className="quote"><b>{resolving.title}</b></p>
        <label>Repair cost (BDT)<input name="cost" type="number" min="0" step="0.01" defaultValue="0" required /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setResolving(null)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Mark resolved</button></div>
      </form>}
    </Drawer>
  </div>
}
