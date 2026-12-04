import { useEffect, useRef, useState } from 'react'
import { ArrowRight, ChevronDown, Menu, X } from 'lucide-react'
import { Link } from 'react-router'
import { useAppSelector } from './store'
import './landing.css'
import './portal-theme.css'

export function LogoMark({ size = 34 }: { size?: number }) {
  return <svg className="logo-mark" width={size} height={size} viewBox="0 0 64 64" aria-hidden="true">
    <rect width="64" height="64" rx="18" fill="currentColor" />
    <g fill="none" stroke="var(--logo-ink, #f2f0e6)" strokeWidth="4" strokeLinecap="round" strokeLinejoin="round">
      <path d="M18 45V30a14 14 0 0 1 28 0v15" />
      <path d="M13 45h38" />
    </g>
    <path d="M25.500 45a6.500 6.500 0 0 1 13 0z" fill="var(--logo-ink, #f2f0e6)" />
  </svg>
}

export function Logo({ light = false }: { light?: boolean }) {
  return <Link className={light ? 'nestora-logo light' : 'nestora-logo'} to="/" aria-label="Nestora home">
    <LogoMark /><span>Nestora</span>
  </Link>
}

const navItems = [['Home', 'top'], ['About', 'approach'], ['Service', 'services'], ['FAQ', 'faq'], ['Event', 'discover']]

export function SiteHeader({ home = false }: { home?: boolean }) {
  const [open, setOpen] = useState(false)
  const toggle = useRef<HTMLButtonElement>(null)
  const signedIn = useAppSelector(state => Boolean(state.account.profile))
  const isStaff = useAppSelector(state => Boolean(state.account.profile && state.account.profile.role !== 'guest'))
  useEffect(() => {
    if (!open) return
    const close = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setOpen(false)
        toggle.current?.focus()
      }
    }
    document.addEventListener('keydown', close)
    return () => document.removeEventListener('keydown', close)
  }, [open])
  const prefix = home ? '' : '/'
  return <header className="landing-header">
    <a className="skip" href="#content">Skip to content</a>
    <div className="landing-header-inner">
      <Logo />
      <nav aria-label="Main navigation" className={open ? 'landing-nav open' : 'landing-nav'} id="main-nav">
        {navItems.map(([label, id], index) => <a key={id} className={home && index === 0 ? 'current' : undefined} href={prefix + '#' + id} onClick={() => setOpen(false)}>{label}</a>)}
        <Link className="mobile-account" to="/account">My account</Link>
      </nav>
      <div className="header-pill">
        <button type="button" className="language" aria-label="Language: English">EN <ChevronDown size={17} aria-hidden="true" /></button>
        <span className="pill-divider" aria-hidden="true" />
        <Link className="contact-button" to={isStaff ? '/dashboard' : '/account'}>{isStaff ? 'Dashboard' : signedIn ? 'Account' : 'Sign In'}</Link>
      </div>
      <button className="landing-menu" aria-expanded={open} aria-controls="main-nav" aria-label={open ? 'Close menu' : 'Open menu'} ref={toggle} onClick={() => setOpen(!open)}>
        {open ? <X size={24} /> : <Menu size={24} />}
      </button>
    </div>
  </header>
}

const social = {
  instagram: <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><rect x="3" y="3" width="18" height="18" rx="5" /><circle cx="12" cy="12" r="4" /><circle cx="17.3" cy="6.7" r="1" fill="currentColor" stroke="none" /></svg>,
  facebook: <svg viewBox="0 0 24 24" fill="currentColor"><path d="M14 8.5V6.9c0-.7.2-1.1 1.2-1.1H17V3h-2.6C11.7 3 10.6 4.6 10.6 6.7v1.8H8.5V11.5h2.1V21H14v-9.5h2.6l.4-3z" /></svg>,
  linkedin: <svg viewBox="0 0 24 24" fill="currentColor"><path d="M4.5 9h3.2v10.5H4.5zM6.1 3.7a1.9 1.9 0 1 1 0 3.800 1.9 1.9 0 0 1 0-3.800zM9.8 9h3v1.4h.1c.5-.9 1.600-1.700 3.200-1.700 3.400 0 4 2.200 4 5.100v5.700h-3.200v-5c0-1.200 0-2.700-1.700-2.700s-1.900 1.300-1.900 2.600v5.100H9.800z" /></svg>,
  x: <svg viewBox="0 0 24 24" fill="currentColor"><path d="M17.800 3h2.900l-6.300 7.200L21.800 21h-5.800l-4.500-5.900L6.300 21H3.400l6.700-7.700L2.900 3h5.900l4.100 5.400zm-1 16.300h1.600L7.900 4.600H6.200z" /></svg>,
}

export function SiteFooter({ home = false }: { home?: boolean }) {
  const prefix = home ? '' : '/'
  return <footer className="landing-footer">
    <div className="footer-top">
      <nav aria-label="Explore"><h2>Explore</h2><Link to="/stays">Discover Stays</Link><a href={prefix + '#discover'}>Destinations</a><Link to="/dining">Dining</Link><Link to="/stays">Special Offers</Link></nav>
      <nav aria-label="About"><h2>About</h2><a href={prefix + '#approach'}>Our Story</a><a href={prefix + '#services'}>How It Works</a><Link to="/dashboard">Staff Portal</Link><Link to="/account">Sign In</Link></nav>
      <nav aria-label="Guest support"><h2>Guest Support</h2><a href={prefix + '#faq'}>Help Center</a><Link to="/account">Manage Booking</Link><a href={prefix + '#faq'}>Legal Operations</a><a href={prefix + '#faq'}>Cancellation Policy</a></nav>
      <div className="footer-brand">
        <Logo light />
        <p>Discover exceptional hotels, private retreats, and remarkable destinations curated for the way you love to travel.</p>
        <div className="follow"><span>Follow us on</span>{Object.entries(social).map(([name, icon], index) => <a key={name} href={prefix + '#top'} className={index === 0 ? 'on' : undefined} aria-label={name}>{icon}</a>)}</div>
      </div>
    </div>
    <div className="footer-rule" />
    <div className="footer-mid">
      <div className="newsletter">
        <h2>Newsletter</h2>
        <p>Get the latest travel tips, stay offers, and destination updates straight to your inbox every month.</p>
        <form onSubmit={event => event.preventDefault()}><input type="email" placeholder="Your email address" aria-label="Email address" /><button type="submit" aria-label="Subscribe"><ArrowRight size={22} /></button></form>
      </div>
      <div className="touch"><span>Get in touch</span><a href="mailto:hello@nestora.com">hello@nestora.com</a></div>
    </div>
    <Link className="footer-photo" to="/" aria-label="Nestora home"><span>Nestora</span></Link>
    <div className="footer-bottom-bar">
      <span>2026 ©Nestora. All rights reserved</span>
      <span className="legal"><a href={prefix + '#top'}>Privacy Policy</a><i aria-hidden="true" /><a href={prefix + '#top'}>Terms and Condition</a></span>
    </div>
  </footer>
}
