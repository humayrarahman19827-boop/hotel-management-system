import { useEffect, useState, type FormEvent } from 'react'
import { api } from '../api'
import { Alert, readable, useAction, useHotel } from '../components'
import type { Collection, Field, Row } from './config'

export function FieldInput({ field, value }: { field: Field; value?: unknown }) {
  const choices = useHotel<Row[]>('catalog', { resource: field.source }, !!field.source)
  const label = (row: Row) => String(row.name || row.number || row.title || row.id)
  const current = value ?? field.default
  const [picked, setPicked] = useState<string | string[]>(field.many ? (Array.isArray(current) ? current.map(String) : []) : String(current ?? ''))
  return <label>{field.label}
    {field.type === 'textarea' ? <textarea name={field.key} defaultValue={String(current ?? '')} required={field.required} />
      : field.type === 'select' ? <select name={field.key} value={picked} onChange={event => setPicked(field.many ? Array.from(event.target.selectedOptions, option => option.value) : event.target.value)} required={field.required} multiple={field.many}>
        {!field.many && <option value="">{choices.pending ? 'Loading…' : 'Select'}</option>}
        {field.source
          ? (choices.data || []).map(row => <option value={row.id} key={row.id}>{label(row)}</option>)
          : field.options?.map(option => <option value={option} key={option}>{readable(option)}</option>)}
      </select>
      : field.type === 'checkbox' ? <input type="checkbox" name={field.key} defaultChecked={Boolean(current)} />
        : <input name={field.key} required={field.required} type={field.type || 'text'} min={field.min} max={field.max} step={field.step}
          defaultValue={field.type === 'datetime-local' && current ? String(current).slice(0,16) : String(current ?? '')} />}
    {choices.error && <small role="alert">{choices.error}</small>}
  </label>
}

export function readFields(event: FormEvent<HTMLFormElement>, fields: Field[]) {
  event.preventDefault()
  const data = new FormData(event.currentTarget)
  return Object.fromEntries(fields.map(field => {
    const raw = data.get(field.key)
    return [field.key, field.many ? data.getAll(field.key) : field.type === 'checkbox' ? data.has(field.key)
      : field.type === 'number' ? (raw ? Number(raw) : null)
      : (field.type === 'date' || field.type === 'time') && raw === '' ? null : field.type === 'datetime-local' && raw ? new Date(String(raw)).toISOString()
        : raw === '' && field.type === 'select' ? null : raw]
  }))
}

export function cell(value: unknown) {
  if (typeof value === 'boolean') return value ? 'Yes' : 'No'
  if (Array.isArray(value)) return value.map(item => typeof item === 'object' && item ? String(item.name || item.id) : String(item)).join(', ')
  return value === null || value === undefined || value === '' ? '-' : String(value)
}

export function RecordsTable({ rows, columns, labels = {}, onSelect }: { rows: Row[]; columns: string[]; labels?: Record<string, string>; onSelect?: (row: Row) => void }) {
  return rows.length ? <div className="table-scroll"><table>
    <thead><tr>{columns.map(column => <th key={column} scope="col">{labels[column] || readable(column)}</th>)}{onSelect && <th scope="col">Manage</th>}</tr></thead>
    <tbody>{rows.map(row => <tr key={row.id}>{columns.map(column => <td key={column}>{cell(row[column])}</td>)}{onSelect && <td><button className="button button-secondary" onClick={() => onSelect(row)}>Edit</button></td>}</tr>)}</tbody>
  </table></div> : <p className="empty">No records yet.</p>
}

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
  return (rows: Row[]) => rows.map(row => ({ ...row, ...Object.fromEntries(fields.filter(field => field.source && row[field.key]).map(field => [field.key, names[String(row[field.key])] || row[field.key]])) }))
}

export function CollectionPanel({ collection }: { collection: Collection }) {
  const [selected, setSelected] = useState<Row | null | undefined>()
  const [revision, setRevision] = useState(0)
  const request = useHotel<Row[]>('catalog', { resource: collection.key, manage: true })
  const action = useAction()
  const base = { resource: collection.key }
  const resolve = useNames(collection.fields)
  const fields = collection.fields.filter(field => !(selected && field.immutable))
  return <section className="panel">
    <div className="panel-heading"><h2>{collection.label}</h2><button className="button button-primary" onClick={() => { setSelected(null); setRevision(value => value + 1) }}>Add record</button></div>
    <Alert>{request.error || action.error}</Alert><Alert success>{action.message}</Alert>
    {selected !== undefined && <form className="fields editor" key={revision} onSubmit={event => {
      const data = readFields(event, fields)
      void action.run(async () => {
        await api('catalog', { ...base, operation: 'save', id: selected?.id, data })
        setSelected(undefined); request.refresh()
      }, 'Record saved.')
    }}>
      <h3>{selected ? 'Edit record' : 'New record'}</h3>
      <div className="form-grid">{fields.map(field => <FieldInput key={field.key} field={field} value={selected?.[field.key]} />)}</div>
      <div className="toolbar">
        <button className="button button-primary" disabled={action.busy}>Save record</button>
        <button className="button button-secondary" type="button" onClick={() => setSelected(undefined)}>Close</button>
        {selected && (!collection.archive || selected.active !== false) && <button className="button button-secondary" disabled={action.busy} type="button" onClick={() => {
          if (window.confirm(collection.archive ? 'Archive this record?' : 'Remove this record?')) void action.run(async () => {
            await api('catalog', { ...base, operation: 'remove', id: selected.id }); setSelected(undefined); request.refresh()
          }, collection.archive ? 'Record archived.' : 'Record removed.')
        }}>{collection.archive ? 'Archive record' : 'Remove record'}</button>}
      </div>
    </form>}
    {request.pending ? <p role="status">Loading records…</p> : <RecordsTable rows={resolve(request.data || [])} columns={collection.columns} labels={Object.fromEntries(collection.fields.map(field => [field.key, field.label]))} onSelect={row => { setSelected(row); setRevision(value => value + 1) }} />}
  </section>
}
