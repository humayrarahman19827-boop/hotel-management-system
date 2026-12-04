// Small dependency-free SVG charts for the staff overview.
import { useId } from 'react'

export function Gauge({ value, max = 100, color }: { value: number; max?: number; color: string }) {
  // Half-ring gauge with a knob at the current value, as in the dashboard reference.
  const share = Math.max(0, Math.min(1, max ? value / max : 0))
  const r = 38, cx = 50, cy = 50
  const angle = Math.PI * (1 - share) // 180° (left) to 0° (right)
  const x = cx + r * Math.cos(angle), y = cy - r * Math.sin(angle)
  return <svg className="gauge" viewBox="0 0 100 56" role="img" aria-label={`${Math.round(share * 100)}% of capacity`}>
    <path d={`M ${cx - r} ${cy} A ${r} ${r} 0 0 1 ${cx + r} ${cy}`} fill="none" stroke="#e9e9ef" strokeWidth="9" strokeLinecap="round" />
    {share > 0 && <path d={`M ${cx - r} ${cy} A ${r} ${r} 0 0 1 ${x} ${y}`} fill="none" stroke={color} strokeWidth="9" strokeLinecap="round" />}
    <circle cx={x} cy={y} r="7" fill={color} stroke="#fff" strokeWidth="3" />
  </svg>
}

export function AreaChart({ points, label }: { points: { label: string; value: number }[]; label: string }) {
  const id = useId()
  const w = 600, h = 240, left = 44, right = 12, top = 12, bottom = 30
  const iw = w - left - right, ih = h - top - bottom
  const xs = (i: number) => left + (points.length < 2 ? iw / 2 : iw * i / (points.length - 1))
  const ys = (v: number) => top + ih * (1 - Math.min(100, Math.max(0, v)) / 100)
  const line = points.map((point, i) => `${i ? 'L' : 'M'} ${xs(i).toFixed(1)} ${ys(point.value).toFixed(1)}`).join(' ')
  const step = Math.ceil(points.length / 8)
  return <svg className="chart" viewBox={`0 0 ${w} ${h}`} role="img" aria-label={label + ': ' + points.map(point => `${point.label} ${point.value}%`).join(', ')}>
    <defs><linearGradient id={id} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#4a4cf5" stopOpacity=".55" /><stop offset="1" stopColor="#4a4cf5" stopOpacity=".04" /></linearGradient></defs>
    {[0, 20, 40, 60, 80, 100].map(tick => <g key={tick}><line x1={left} x2={w - right} y1={ys(tick)} y2={ys(tick)} stroke="#ececf2" />
      {tick > 0 && <text x={left - 8} y={ys(tick) + 4} textAnchor="end" className="axis">{tick}%</text>}</g>)}
    {points.length > 0 && <path d={`${line} L ${xs(points.length - 1)} ${ys(0)} L ${xs(0)} ${ys(0)} Z`} fill={`url(#${id})`} />}
    <path d={line} fill="none" stroke="#4a4cf5" strokeWidth="2.5" strokeLinejoin="round" />
    {points.map((point, i) => <g key={i}>{i % step === 0 && <text x={xs(i)} y={h - 8} textAnchor="middle" className="axis">{point.label}</text>}
      <circle cx={xs(i)} cy={ys(point.value)} r="9" fill="transparent"><title>{point.label}: {point.value}%</title></circle></g>)}
  </svg>
}

export function BarChart({ bars, format }: { bars: { label: string; value: number }[]; format: (value: number) => string }) {
  const w = 460, h = 240, left = 78, right = 10, top = 12, bottom = 30
  const iw = w - left - right, ih = h - top - bottom
  const max = Math.max(...bars.map(bar => bar.value), 1)
  const nice = Math.pow(10, Math.floor(Math.log10(max))), top_value = Math.ceil(max / nice) * nice
  const slot = iw / Math.max(bars.length, 1), bw = Math.min(46, slot * .5)
  const lead = bars.reduce((best, bar, i) => bar.value > bars[best].value ? i : best, 0)
  return <svg className="chart" viewBox={`0 0 ${w} ${h}`} role="img" aria-label={'Revenue by room type: ' + bars.map(bar => `${bar.label} ${format(bar.value)}`).join(', ')}>
    {[0, .5, 1].map(tick => <g key={tick}><line x1={left} x2={w - right} y1={top + ih * (1 - tick)} y2={top + ih * (1 - tick)} stroke="#ececf2" />
      <text x={left - 8} y={top + ih * (1 - tick) + 4} textAnchor="end" className="axis">{format(top_value * tick)}</text></g>)}
    {bars.map((bar, i) => { const bh = ih * bar.value / top_value, x = left + slot * i + (slot - bw) / 2
      return <g key={bar.label}><rect x={x} y={top + ih - bh} width={bw} height={Math.max(bh, 2)} rx="8" fill={i === lead ? '#4a4cf5' : '#e4e4fd'}><title>{bar.label}: {format(bar.value)}</title></rect>
        <text x={x + bw / 2} y={h - 8} textAnchor="middle" className="axis">{bar.label.length > 12 ? bar.label.slice(0, 11) + '…' : bar.label}</text></g> })}
  </svg>
}
