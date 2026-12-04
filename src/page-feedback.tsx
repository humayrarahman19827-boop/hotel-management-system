import { useState } from 'react'
import { api } from './api'
import { Alert, useAction, useHotel } from './components'
import { Star } from './icons'
import { Drawer, Empty, Person, Segmented, StatusPill, shortCode } from './ui'

type Feedback = { id: string; kind: 'review' | 'complaint'; rating: number | null; comment: string; status: string; reply: string; booking: string; branch: string; guest: string; guest_photo: string | null; created_at: string }

function Stars({ value }: { value: number }) {
  return <span className="stars" role="img" aria-label={value + ' out of 5'}>{[1, 2, 3, 4, 5].map(n => <Star key={n} size={15} style={{ color: n <= value ? '#f59e0b' : '#d9d9e3', fill: n <= value ? '#f59e0b' : 'none' }} />)}</span>
}

export function FeedbackPage() {
  const result = useHotel<Feedback[]>('feedback_list', { staff: true })
  const action = useAction()
  const [view, setView] = useState<'new' | 'done' | 'all'>('new')
  const [reply, setReply] = useState<Feedback | null>(null)
  const all = result.data || []
  const rated = all.filter(item => item.rating)
  const average = rated.length ? rated.reduce((sum, item) => sum + (item.rating || 0), 0) / rated.length : 0
  const shown = all.filter(item => view === 'all' || (view === 'done') === (item.status === 'resolved'))
  return <div className="page">
    <div className="page-top">
      <div className="mini-stats"><span className="mini amber"><b>{average ? average.toFixed(1) : '–'}</b>Average rating</span><span className="mini indigo"><b>{rated.length}</b>Reviews</span><span className="mini red"><b>{all.filter(item => item.kind === 'complaint' && item.status !== 'resolved').length}</b>Open complaints</span></div>
      <span className="spacer" />
      <Segmented label="Show" value={view} onChange={setView} options={[{ key: 'new', label: 'Needs reply', count: all.filter(item => item.status !== 'resolved').length }, { key: 'done', label: 'Replied' }, { key: 'all', label: 'All' }]} />
    </div>
    <Alert>{result.error || action.error}</Alert>
    {result.pending && !all.length ? <p role="status">Loading feedback…</p> : !shown.length ? <Empty title="Nothing to show" /> : <div className="req-grid">
      {shown.map((item, i) => <article className="req-card" key={item.id} style={{ '--i': i % 12 } as React.CSSProperties}>
        <header><Person name={item.guest} photo={item.guest_photo} sub={shortCode(item.booking) + ' · ' + item.branch.replace(/^Nestora /, '')} />{item.rating ? <Stars value={item.rating} /> : <StatusPill status="urgent" label="Complaint" />}</header>
        <p className="clamp">{item.comment}</p>
        {item.reply && <p className="reply-box"><b>You replied</b>{item.reply}</p>}
        <footer><span className="hint">{new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric' }).format(new Date(item.created_at))}</span>
          <button className={'button ' + (item.status === 'resolved' ? 'button-secondary' : 'button-primary')} onClick={() => setReply(item)}>{item.status === 'resolved' ? 'Edit reply' : 'Reply'}</button></footer></article>)}
    </div>}
    <Drawer open={!!reply} onClose={() => setReply(null)} title="Reply to guest">
      {reply && <form className="fields" onSubmit={event => { event.preventDefault(); const form = new FormData(event.currentTarget)
        void action.run(async () => { await api('feedback_reply', { id: reply.id, reply: form.get('reply') }); setReply(null); result.refresh() }, 'Reply sent.') }}>
        <Person name={reply.guest} photo={reply.guest_photo} sub={reply.rating ? <Stars value={reply.rating} /> : 'Complaint'} />
        <p className="quote">{reply.comment}</p>
        <label>Your reply<textarea name="reply" maxLength={1500} required defaultValue={reply.reply} autoFocus /></label>
        <Alert>{action.error}</Alert>
        <div className="drawer-actions"><button type="button" className="button button-secondary" onClick={() => setReply(null)}>Cancel</button><button className="button button-primary" disabled={action.busy}>Send reply</button></div>
      </form>}
    </Drawer>
  </div>
}
