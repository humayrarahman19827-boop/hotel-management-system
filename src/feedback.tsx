import { useState } from 'react'
import { api } from './api'
import { Alert, formValues, readable, useAction, useHotel } from './components'
import type { Reservation } from './reservations'

type Feedback = { id: string; kind: 'review' | 'complaint'; rating: number | null; comment: string; status: string; reply: string; booking: string; branch: string; guest: string }

export function GuestFeedback({ stay }: { stay: Reservation }) {
  const result = useHotel<Feedback[]>('feedback_list', { id: stay.id })
  const action = useAction()
  const kinds = stay.status === 'checked_out' ? ['review', 'complaint'] : stay.status === 'checked_in' ? ['complaint'] : []
  const [kind, setKind] = useState(kinds[0] || 'review')
  return <section className="panel"><h2>Ratings, reviews and complaints</h2>
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {!!kinds.length ? <form className="fields" onSubmit={event => {
      const form = event.currentTarget
      const fields = formValues(event)
      void action.run(async () => { await api('feedback_create', { id: stay.id, ...fields }); form.reset(); result.refresh() }, 'Thank you — your feedback was sent.')
    }}>
      <label>Type<select name="kind" value={kind} onChange={event => setKind(event.target.value)}>{kinds.map(item => <option key={item} value={item}>{readable(item)}</option>)}</select></label>
      {kind === 'review' && <label>Rating<select name="rating" defaultValue="5" required>{[5, 4, 3, 2, 1].map(value => <option key={value} value={value}>{value} {value === 1 ? 'star' : 'stars'}</option>)}</select></label>}
      <label>Comments<textarea name="comment" maxLength={2000} required /></label>
      <button className="button button-primary" disabled={action.busy}>Send {kind}</button>
    </form> : <p>Feedback opens once you have checked in.</p>}
    {!result.pending && !result.data?.length && !!kinds.length && <p>No feedback sent yet.</p>}
    <div className="reservation-stack">{result.data?.map(item => <article className="reservation" key={item.id}>
      <div className="panel-heading"><h3>{readable(item.kind)}{item.rating ? ' · ' + item.rating + '/5' : ''}</h3><span className="status">{readable(item.status)}</span></div>
      <p>{item.comment}</p>{item.reply && <p><strong>Hotel reply</strong> {item.reply}</p>}
    </article>)}</div>
  </section>
}

export function FeedbackDesk() {
  const result = useHotel<Feedback[]>('feedback_list', { staff: true })
  const action = useAction()
  return <section className="panel"><h2>Guest feedback</h2>
    <Alert>{result.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {result.pending ? <p role="status">Loading feedback…</p> : !result.data?.length && <p>No feedback yet.</p>}
    <div className="reservation-stack">{result.data?.map(item => <article className="reservation" key={item.id}>
      <div className="panel-heading"><div><h3>{readable(item.kind)}{item.rating ? ' · ' + item.rating + '/5' : ''}</h3><p>{item.branch} · {item.booking} · {item.guest}</p></div><span className="status">{readable(item.status)}</span></div>
      <p>{item.comment}</p>
      <form className="fields" onSubmit={event => {
        const fields = formValues(event)
        void action.run(async () => { await api('feedback_reply', { id: item.id, ...fields }); result.refresh() }, 'Reply sent.')
      }}>
        <label>Reply<textarea name="reply" maxLength={1500} defaultValue={item.reply} required /></label>
        <button className="button button-secondary" disabled={action.busy}>{item.status === 'resolved' ? 'Update reply' : 'Reply and resolve'}</button>
      </form>
    </article>)}</div>
  </section>
}
