import { api } from './api'
import { Alert, formValues, readable, useAction, useHotel } from './components'
import type { Reservation } from './reservations'

const requestTypes = ['extra_bed','room_preference','airport_pickup','special_assistance','lost_item','found_item']
type GuestRequest = { id: string; kind: string; detail: string; status: string; staff_note: string; booking: string; branch: string }

export function GuestRequests({ stay, staff = false }: { stay?: Reservation; staff?: boolean }) {
  const result = useHotel<GuestRequest[]>('requests_list', { id: stay?.id, staff })
  const action = useAction()
  const choices = stay?.status === 'checked_out' ? requestTypes.slice(-2) : stay && ['pending','confirmed','checked_in'].includes(stay.status) ? requestTypes : []
  return <section className="panel"><h2>Guest requests</h2>
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {!!choices.length && <form className="fields" onSubmit={event => {
      const form = event.currentTarget
      const fields = formValues(event)
      void action.run(async () => { await api('request_create',{ id: stay?.id, ...fields }); form.reset(); result.refresh() }, 'Request sent.')
    }}>
      <label>Request type<select name="kind" required>{choices.map(choice => <option key={choice} value={choice}>{readable(choice)}</option>)}</select></label>
      <label>Details<textarea name="detail" maxLength={1500} required /></label>
      <button className="button button-primary" disabled={action.busy}>Send request</button>
    </form>}
    {result.pending ? <p role="status">Loading requests…</p> : !result.data?.length && <p>No requests yet.</p>}
    <div className="reservation-stack">{result.data?.map(item => <article className="reservation" key={item.id}>
      <div className="panel-heading"><h3>{readable(item.kind)}</h3><span className="status">{readable(item.status)}</span></div>
      {staff && <p>{item.branch} · {item.booking}</p>}<p>{item.detail}</p>
      {item.staff_note && <p><strong>Hotel reply</strong> {item.staff_note}</p>}
      {staff && ['submitted','in_progress'].includes(item.status) && <form className="fields" onSubmit={event => {
        const fields = formValues(event)
        void action.run(async () => { await api('request_update',{id:item.id,...fields}); result.refresh() }, 'Request updated.')
      }}>
        <label>Status<select name="status" defaultValue="in_progress"><option value="in_progress">In progress</option><option value="completed">Completed</option><option value="declined">Declined</option></select></label>
        <label>Reply to guest<textarea name="staff_note" maxLength={1500} defaultValue={item.staff_note} /></label>
        <button className="button button-secondary" disabled={action.busy}>Update request</button>
      </form>}
    </article>)}</div>
  </section>
}

export function RequestsDesk() { return <GuestRequests staff /> }