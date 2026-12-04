import { useEffect, useState } from 'react'
import { api } from '../api'
import { Alert, useAction, useHotel } from '../components'
import { Search, Plus, ChevronRight } from '../icons'
import { Avatar, Drawer, Empty, Segmented, toast } from '../ui'
import { readable, taka } from '../text'
import { FieldInput, readFields } from './collections'
import type { Collection, Field, Row } from './config'

const PAGE = 25
const money = new Set(['price', 'salary', 'amount'])

// Replace ids in reference columns (branch, employee, supplier…) with readable names.
function useNames(fields: Field[]) {
  const [names, setNames] = useState<Record<string, string>>({})
  const sources = [...new Set(fields.filter(field => field.source).map(field => field.source!))].join(',')
  useEffect(() => {
    let live = true
    void Promise.all(sources.split(',').filter(Boolean).map(source => api<Row[]>('catalog', { resource: source, manage: true }).catch(() => [] as Row[])))
      .then(lists => { if (live) setNames(Object.fromEntries(lists.flat().map(row => [row.id, String(row.name || row.number || row.title || row.id)]))) })
    return () => { live = false }
  }, [sources])
  return (row: Row, key: string) => names[String(row[key])] || String(row[key])
}

function Value({ row, column, name, refs }: { row: Row; column: string; name: (row: Row, key: string) => string; refs: Set<string> }) {
  const value = row[column]
  if (value === null || value === undefined || value === '') return <span className="hint">—</span>
  if (column === 'active') return <span className={'pill ' + (value ? 'green' : 'gray')}>{value ? 'Active' : 'Archived'}</span>
  if (typeof value === 'boolean') return <span className={'pill ' + (value ? 'indigo' : 'gray')}>{value ? 'Yes' : 'No'}</span>
  if (money.has(column) && !isNaN(Number(value))) return <>{taka(Number(value))}</>
  if (typeof value === 'string' && /^[a-z]+(_[a-z]+)+$/.test(value)) return <>{readable(value)}</>
  if (Array.isArray(value)) return <>{value.map(item => typeof item === 'object' && item ? String((item as Row).name || (item as Row).id) : String(item)).join(', ')}</>
  if (refs.has(column)) return <>{name(row, column).replace(/^Nestora /, '')}</>
  return <>{String(value)}</>
}

export function CollectionPanel({ collection }: { collection: Collection }) {
  const [selected, setSelected] = useState<Row | null | undefined>()
  const [view, setView] = useState<'active' | 'all'>('active')
  const [query, setQuery] = useState('')
  const [shown, setShown] = useState(PAGE)
  const request = useHotel<Row[]>('catalog', { resource: collection.key, manage: true })
  const action = useAction()
  const name = useNames(collection.fields)
  useEffect(() => setShown(PAGE), [query, view])
  const refs = new Set(collection.fields.filter(field => field.source).map(field => field.key))
  const labels = Object.fromEntries(collection.fields.map(field => [field.key, field.label]))
  const all = request.data || []
  const rows = all.filter(row => (!collection.archive || view === 'all' || row.active !== false)
    && (!query || Object.values(row).some(value => String(value).toLowerCase().includes(query.toLowerCase()))))
  const columns = collection.columns.filter(column => column !== 'photo')
  const fields = collection.fields.filter(field => !(selected && field.immutable))
  const close = () => setSelected(undefined)
  const primary = columns.find(column => column === 'name') || columns[0]

  return <div className="page">
    <div className="page-top">
      <label className="search-field"><Search size={16} aria-hidden /><input value={query} onChange={event => setQuery(event.target.value)} placeholder={'Search ' + collection.label.toLowerCase()} aria-label="Search records" /></label>
      {collection.archive && <Segmented label="Records" value={view} onChange={setView} options={[{ key: 'active', label: 'Active', count: all.filter(row => row.active !== false).length }, { key: 'all', label: 'All', count: all.length }]} />}
      <span className="spacer" />
      <button className="button button-primary" onClick={() => setSelected(null)}><Plus size={15} /> Add {collection.label.replace(/s$/, '').toLowerCase()}</button>
    </div>
    <Alert>{request.error}</Alert>
    {request.pending && !request.data ? <p role="status">Loading…</p> : !rows.length ? <Empty title={all.length ? 'No matches' : 'Nothing here yet'} hint={all.length ? 'Try a different search.' : 'Add the first record.'} /> : <section className="card flush"><div className="table-scroll"><table className="clean clickable">
      <thead><tr>{columns.map(column => <th key={column} scope="col">{labels[column] || readable(column.replace(/_id$/, ''))}</th>)}<th scope="col"><span className="visually-hidden">Open</span></th></tr></thead>
      <tbody>{rows.slice(0, shown).map(row => <tr key={row.id} tabIndex={0} onClick={() => setSelected(row)} onKeyDown={event => { if (event.key === 'Enter') setSelected(row) }}>
        {columns.map(column => <td key={column}>{column === primary && typeof row.photo !== 'undefined'
          ? <span className="person"><Avatar name={String(row[column])} photo={row.photo as string | null} size={34} /><span className="person-text"><b>{String(row[column])}</b></span></span>
          : column === primary ? <b><Value row={row} column={column} name={name} refs={refs} /></b> : <Value row={row} column={column} name={name} refs={refs} />}</td>)}
        <td className="end"><ChevronRight size={16} /></td></tr>)}</tbody></table></div>
      {rows.length > shown && <div className="more"><button className="button button-secondary" onClick={() => setShown(shown + PAGE)}>Show more ({rows.length - shown})</button></div>}</section>}

    <Drawer open={selected !== undefined} onClose={close} title={selected ? 'Edit ' + collection.label.replace(/s$/, '').toLowerCase() : 'New ' + collection.label.replace(/s$/, '').toLowerCase()}>
      {selected !== undefined && <form className="fields" key={String(selected?.id ?? 'new')} onSubmit={event => {
        const data = readFields(event, fields)
        void action.run(async () => { await api('catalog', { resource: collection.key, operation: 'save', id: selected?.id, data }); close(); request.refresh() }, 'Saved.')
      }}>
        {fields.map(field => <FieldInput key={field.key} field={field} value={selected?.[field.key]} />)}
        <Alert>{action.error}</Alert>
        <div className="drawer-actions">
          {selected && (!collection.archive || selected.active !== false) && <button type="button" className="button danger" disabled={action.busy} onClick={() => {
            if (window.confirm(collection.archive ? 'Archive this record?' : 'Remove this record?')) void action.run(async () => {
              await api('catalog', { resource: collection.key, operation: 'remove', id: selected.id }); close(); request.refresh(); toast(collection.archive ? 'Archived.' : 'Removed.')
            })
          }}>{collection.archive ? 'Archive' : 'Remove'}</button>}
          <span className="spacer" /><button type="button" className="button button-secondary" onClick={close}>Cancel</button><button className="button button-primary" disabled={action.busy}>Save</button>
        </div>
      </form>}
    </Drawer>
  </div>
}
