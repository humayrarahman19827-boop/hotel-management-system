import { useEffect, useMemo, useRef, useState, type ComponentType } from 'react'
import { Link, NavLink, useNavigate, useParams } from 'react-router'
import '@fontsource-variable/dm-sans'
import {
  Bell, BedDouble, CalendarDays, ChevronsUpDown, Clock, ConciergeBell, CreditCard, FileText, Filter, Home, LifeBuoy, Menu, MessageSquare,
  Package, PanelLeftClose, Receipt, Search, SignOut, SprayCan, Star, Tag, User, Users, Utensils, Wrench, Layers,
} from '../icons'
import { signOut } from '../api'
import { Page, readable, useHotel } from '../components'
import { LogoMark } from '../chrome'
import { Avatar, Drawer, ToastHost } from '../ui'
import { ProfileEditor } from '../account'
import { Notifications } from '../membership'
import { setProfile, useAppDispatch, useAppSelector } from '../store'
import { CollectionPanel } from './collection-panel'
import { collections } from './config'
import './config-more'
import { operationPages } from './pages'
import '../dashboard.css'
import '../dashboard-v2.css'
import '../dashboard-v3.css'
import '../dashboard-v4.css'

type Icon = ComponentType<{ size?: number; strokeWidth?: number; 'aria-hidden'?: boolean }>
// Sidebar structure: groups in display order, each item pointing at a workflow page or an admin collection.
const navigation: { group: string; items: [key: string, icon: Icon, label?: string][] }[] = [
  { group: 'Dashboard', items: [['overview', Home], ['reservations', CalendarDays], ['rooms', BedDouble], ['reports', FileText, 'Analytic'], ['billing', CreditCard, 'Revenue'], ['housekeeping', SprayCan]] },
  { group: 'Operations', items: [['maintenance', Wrench], ['staff', Users], ['my-schedule', Clock], ['service-orders', ConciergeBell],
    ['food-orders', Utensils], ['guest-requests', MessageSquare], ['inventory', Package], ['feedback', Star]] },
  { group: 'Finance', items: [['expenses', Receipt], ['offers', Tag]] },
  { group: 'Setup', items: [['branches', Layers], ['categories', BedDouble], ['facilities', Layers], ['restaurants', Utensils], ['menu_items', Utensils], ['services', ConciergeBell],
    ['departments', Users], ['employees', Users], ['shifts', Clock], ['attendance', Clock], ['suppliers', Package], ['inventory_items', Package], ['membership_tiers', Star]] },
]

export function Operations() {
  const { section } = useParams()
  const { profile, ready } = useAppSelector(state => state.account)
  const dispatch = useAppDispatch()
  const navigate = useNavigate()
  const [collapsed, setCollapsed] = useState(false)
  const [open, setOpen] = useState(false)
  const [menu, setMenu] = useState(false)
  const [profileOpen, setProfileOpen] = useState(false)
  const [alertsOpen, setAlertsOpen] = useState(false)
  const userBox = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!menu) return
    const away = (event: MouseEvent) => { if (!userBox.current?.contains(event.target as Node)) setMenu(false) }
    document.addEventListener('mousedown', away)
    return () => document.removeEventListener('mousedown', away)
  }, [menu])
  const [query, setQuery] = useState('')
  const search = useRef<HTMLInputElement>(null)
  const alerts = useHotel<{ unread: number }>('notifications_list', {}, !!profile)
  const admin = profile?.role === 'admin'
  const workflows = useMemo(() => operationPages.filter(item => admin || (profile && item.roles.includes(profile.role))), [admin, profile])
  const available = useMemo(() => {
    const labels = new Map<string, string>()
    for (const item of workflows) labels.set(item.key, item.label)
    if (admin) for (const item of collections) labels.set(item.key, item.label)
    return labels
  }, [workflows, admin])
  const items = navigation.map(group => ({ ...group, items: group.items.filter(([key]) => available.has(key)).map(([key, icon, label]) => ({ key, icon, label: label || available.get(key)! })) })).filter(group => group.items.length)
  const current = section || (admin ? 'overview' : workflows[0]?.key)
  const label = current ? items.flatMap(group => group.items).find(item => item.key === current)?.label ?? available.get(current) : undefined

  useEffect(() => {
    const shortcut = (event: KeyboardEvent) => { if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') { event.preventDefault(); search.current?.focus() } }
    document.addEventListener('keydown', shortcut)
    return () => document.removeEventListener('keydown', shortcut)
  }, [])
  useEffect(() => setOpen(false), [section])

  if (!ready) return <Page title="Staff portal"><p role="status">Loading account…</p></Page>
  if (!profile) return <main style={{ minHeight: '70vh', display: 'grid', placeItems: 'center', padding: '48px 16px' }}>
    <section style={{ width: '100%', maxWidth: 400, textAlign: 'center', background: '#fff', border: '1px solid #e7e0d8', borderRadius: 20, padding: '40px 32px' }}>
      <h1 style={{ fontSize: '2rem', margin: '0 0 8px' }}>Staff portal</h1>
      <p style={{ margin: '0 0 24px', color: '#6b625b' }}>Sign in with your staff account to continue.</p>
      <Link className="button button-primary" style={{ display: 'inline-flex', justifyContent: 'center', minWidth: 180 }} to={'/account?next=' + encodeURIComponent('/dashboard' + (section ? '/' + section : ''))}>Sign in</Link>
    </section></main>
  if (profile.role === 'guest') return <Page title="Staff portal"><p>Staff access is required.</p><Link className="text-button" to="/account">My account</Link></Page>

  const collection = admin ? collections.find(item => item.key === current) : undefined
  const workflow = workflows.find(item => item.key === current)
  const View = workflow?.view
  const matches = query.trim() ? items.flatMap(group => group.items).filter(item => item.label.toLowerCase().includes(query.trim().toLowerCase())) : []
  const display = profile.name || profile.email

  return <div className={'dash' + (collapsed ? ' collapsed' : '') + (open ? ' open' : '')}>
    <aside className="dash-side" aria-label="Hotel operations">
      <div className="dash-brand">
        <Link to="/" className="dash-logo" aria-label="Nestora home"><LogoMark size={30} /><span>Nestora</span></Link>
        <button className="icon-button collapse" aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'} onClick={() => setCollapsed(!collapsed)}><PanelLeftClose size={16} /></button>
      </div>
      <nav className="dash-nav">
        {items.map(group => <div key={group.group}>
          <h2>{group.group}</h2>
          {group.items.map(({ key, icon: Icon, label: text }) => <NavLink key={key} to={'/dashboard/' + key} title={text} className={key === current ? 'current' : ''}><Icon size={19} strokeWidth={1.6} aria-hidden /><span>{text}</span></NavLink>)}
        </div>)}
        <div><h2>Settings</h2>
          <a href="#profile" title="Profile" onClick={event => { event.preventDefault(); setProfileOpen(true); setOpen(false) }}><User size={19} strokeWidth={1.6} aria-hidden /><span>Profile</span></a>
          <Link to="/#faq" title="Help Center"><LifeBuoy size={19} strokeWidth={1.6} aria-hidden /><span>Help Center</span></Link></div>
      </nav>
      <div className="dash-user" ref={userBox}>
        <button aria-expanded={menu} aria-haspopup="menu" onClick={() => setMenu(!menu)}><Avatar name={display} photo={profile.photo} size={40} /><span><b>{display}</b><small>{readable(profile.role)}</small></span><ChevronsUpDown size={16} aria-hidden /></button>
        {menu && <div role="menu"><button role="menuitem" onClick={() => { setMenu(false); setProfileOpen(true) }}><User size={16} /> My profile</button><button role="menuitem" onClick={async () => { await signOut(); dispatch(setProfile(null)); navigate('/account') }}><SignOut size={16} /> Sign out</button></div>}
      </div>
    </aside>
    {open && <button className="dash-scrim" aria-label="Close menu" onClick={() => setOpen(false)} />}
    <div className="dash-main">
      <header className="dash-top">
        <button className="icon-button menu-toggle" aria-label="Open menu" onClick={() => setOpen(true)}><Menu size={18} /></button>
        <h1 className="dash-title">{current === 'overview' ? <>Welcome back, <b>{display.split(' ')[0]}!</b></> : label || 'Operations'}</h1>
        <div className="dash-search">
          <Search size={17} aria-hidden />
          <input ref={search} value={query} onChange={event => setQuery(event.target.value)} aria-label="Search pages" placeholder="Search"
            onKeyDown={event => { if (event.key === 'Enter' && matches[0]) { navigate('/dashboard/' + matches[0].key); setQuery('') } if (event.key === 'Escape') setQuery('') }} />
          <Filter size={17} aria-hidden />
          {!!query.trim() && <ul role="listbox" aria-label="Matching pages">{matches.length ? matches.slice(0, 6).map(item => <li key={item.key}><Link to={'/dashboard/' + item.key} onClick={() => setQuery('')}>{item.label}</Link></li>) : <li className="none">No matching pages</li>}</ul>}
        </div>
        <button className="icon-button bell" onClick={() => setAlertsOpen(true)} aria-label={alerts.data?.unread ? alerts.data.unread + ' unread notifications' : 'Notifications'}><Bell size={19} />{!!alerts.data?.unread && <i aria-hidden />}</button>
        <Link className="icon-button" to="/dashboard/guest-requests" aria-label="Guest requests"><MessageSquare size={19} /></Link>
      </header>
      <main className="dash-content" id="content">
        {View ? <View key={workflow!.key} /> : collection ? <CollectionPanel key={collection.key} collection={collection} /> : <section className="panel"><h2>Choose an operation</h2></section>}
      </main>
    </div>
    <Drawer open={profileOpen} onClose={() => setProfileOpen(false)} title="My profile">{profile && <ProfileEditor profile={profile} />}</Drawer>
    <Drawer open={alertsOpen} onClose={() => { setAlertsOpen(false); alerts.refresh() }} title="Notifications"><Notifications /></Drawer>
    <ToastHost />
  </div>
}
