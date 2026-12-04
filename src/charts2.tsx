// More dependency-free SVG charts: time-series columns, donut and sparkline.
import { useState } from 'react'

export function Columns({ data, format, tone = '#4a4cf5' }: { data: { label: string; value: number }[]; format: (value: number) => string; tone?: string }) {
  const [hover, setHover] = useState<number | null>(null)
  const w = 640, h = 250, left = 62, right = 8, top = 16, bottom = 30
  const iw = w - left - right, ih = h - top - bottom
  const max = Math.max(...data.map(item => item.value), 1)
  const unit = Math.pow(10, Math.floor(Math.log10(max))), ceil = Math.ceil(max / unit) * unit
  const slot = iw / Math.max(data.length, 1), bw = Math.max(3, Math.min(30, slot * .62))
  const step = Math.ceil(data.length / 8)
  return <svg className="chart" viewBox={`0 0 ${w} ${h}`} role="img" aria-label={'Bar chart: ' + data.map(item => `${item.label} ${format(item.value)}`).join(', ')}>
    {[0, .25, .5, .75, 1].map(tick => <g key={tick}><line x1={left} x2={w - right} y1={top + ih * (1 - tick)} y2={top + ih * (1 - tick)} stroke="#f0f0f5" />
      <text x={left - 8} y={top + ih * (1 - tick) + 4} textAnchor="end" className="axis">{format(ceil * tick)}</text></g>)}
    {data.map((item, i) => { const bh = ih * item.value / ceil, x = left + slot * i + (slot - bw) / 2
      return <g key={i} onMouseEnter={() => setHover(i)} onMouseLeave={() => setHover(null)}>
        <rect x={left + slot * i} y={top} width={slot} height={ih} fill="transparent" />
        <rect className="col" x={x} y={top + ih - Math.max(bh, 2)} width={bw} height={Math.max(bh, 2)} rx={Math.min(6, bw / 2)} fill={hover === i ? '#2d2fd0' : tone} opacity={hover === null || hover === i ? 1 : .55}><title>{item.label}: {format(item.value)}</title></rect>
        {i % step === 0 && <text x={x + bw / 2} y={h - 8} textAnchor="middle" className="axis">{item.label}</text>}</g> })}
    {hover !== null && data[hover] && <g pointerEvents="none"><rect x={Math.min(Math.max(left + slot * hover - 40, left), w - right - 110)} y={4} width={110} height={24} rx={8} fill="#16161d" />
      <text x={Math.min(Math.max(left + slot * hover - 40, left), w - right - 110) + 55} y={20} textAnchor="middle" fill="#fff" fontSize="11">{data[hover].label} · {format(data[hover].value)}</text></g>}
  </svg>
}

export function Donut({ parts, center, sub }: { parts: { label: string; value: number; color: string }[]; center: string; sub: string }) {
  const total = parts.reduce((sum, part) => sum + part.value, 0)
  const r = 54, c = 2 * Math.PI * r
  let offset = 0
  return <div className="donut">
    <svg viewBox="0 0 140 140" role="img" aria-label={parts.map(part => `${part.label} ${total ? Math.round(100 * part.value / total) : 0}%`).join(', ')}>
      <circle cx="70" cy="70" r={r} fill="none" stroke="#f0f0f5" strokeWidth="16" />
      {total > 0 && parts.filter(part => part.value > 0).map(part => { const len = c * part.value / total, el = <circle key={part.label} cx="70" cy="70" r={r} fill="none" stroke={part.color} strokeWidth="16"
        strokeDasharray={`${Math.max(len - 2, 0)} ${c}`} strokeDashoffset={-offset} transform="rotate(-90 70 70)" />; offset += len; return el })}
      <text x="70" y="68" textAnchor="middle" className="donut-value">{center}</text><text x="70" y="86" textAnchor="middle" className="axis">{sub}</text>
    </svg>
    <ul>{parts.map(part => <li key={part.label}><i style={{ background: part.color }} />{part.label}<b>{total ? Math.round(100 * part.value / total) : 0}%</b></li>)}</ul>
  </div>
}

export function Spark({ values, color = '#4a4cf5' }: { values: number[]; color?: string }) {
  if (values.length < 2) return <svg className="spark" viewBox="0 0 100 30" aria-hidden />
  const max = Math.max(...values), min = Math.min(...values), span = max - min || 1
  const points = values.map((value, i) => `${(100 * i / (values.length - 1)).toFixed(1)},${(26 - 22 * (value - min) / span).toFixed(1)}`).join(' ')
  return <svg className="spark" viewBox="0 0 100 30" preserveAspectRatio="none" aria-hidden><polyline points={points} fill="none" stroke={color} strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" vectorEffect="non-scaling-stroke" /></svg>
}
