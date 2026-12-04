import { useState } from 'react'
import { ArrowRight, CalendarDays, ChevronLeft, ChevronRight, LocateFixed, Plus, Star, Users } from 'lucide-react'
import { Link, useNavigate } from 'react-router'
import { Field, localDate } from './home'
import { SiteFooter, SiteHeader } from './chrome'
import './landing.css'

const mod = (value: number, size: number) => ((value % size) + size) % size
const dateAfter = (days: number) => {
  const date = new Date()
  date.setDate(date.getDate() + days)
  return localDate(date)
}

const approach = [
  { title: 'Flexible Options', image: '/images/arrival.webp', text: 'Choose flexible booking cancellation for freedom when plans change.' },
  { title: 'Stay With Confidence', image: '/images/suite.webp', text: 'Clear details, verified reviews, trusted stays help you book confidently.' },
  { title: 'Curated With Care', image: '/images/dhaka.webp', text: 'Each property is chosen for its design, location, and hospitality.' },
]

const spots = [
  { place: 'Amalfi Coast, Italy', name: 'The Aurelia House', stay: '3 Day - 2 Night', guests: '2 People', rating: '4.8/5', reviews: '6.2K', price: 402, image: '/images/bay-terraces.webp' },
  { place: 'Kyoto, Japan', name: 'Kiyomi House', stay: '4 Day - 3 Night', guests: '2 Adult 2 Kids', rating: '4.7/5', reviews: '8.3K', price: 262, image: '/images/sylhet-lodge.webp' },
  { place: 'Malé, Maldives', name: 'Azure Haven Resort', stay: '2 Day - 1 Night', guests: '4 People', rating: '4.9/5', reviews: '2.4K', price: 358, image: '/images/dhaka-terrace.webp' },
  { place: 'Lake Como, Italy', name: 'Villa Solenne', stay: '3 Day - 2 Night', guests: '2 Adult 1 Kids', rating: '4.9/5', reviews: '3.1K', price: 489, image: '/images/sylhet.webp' },
  { place: 'Santorini, Greece', name: 'Sunset Terrace Villa', stay: '7 Day - 5 Night', guests: '2 People', rating: '4.8/5', reviews: '5.4K', price: 421, image: '/images/bay.webp' },
  { place: 'Algarve, Portugal', name: 'Marina Bluff Residence', stay: '1 Day - 1 Night', guests: '2 Adult 1 Kids', rating: '4.6/5', reviews: '1.9K', price: 296, image: '/images/daylight-hotel.webp' },
]

const features = [
  { title: 'Exceptional by Design', text: 'Choose flexible booking cancellation for freedom when plans change.', glyph: 'red' },
  { title: 'Plans on Your Terms', text: 'Clear details, verified reviews, trusted stays help you book confidently.', glyph: 'green' },
  { title: 'Your Kind of Comfort', text: 'Our support team is here to help with bookings and your stay.', glyph: 'teal' },
  { title: 'Travel With Clarity', text: 'Each property is chosen for its design, location, and hospitality.', glyph: 'orange' },
]

const services = [
  { title: 'Villas & Private Retreats', image: '/images/sylhet.webp', text: 'Find private villas and quiet retreats designed for slow, restful stays.' },
  { title: 'Exceptional Hotel Booking', image: '/images/daylight-hotel.webp', text: 'Book handpicked hotels with clear details and flexible cancellation.' },
  { title: 'Destination Discovery', image: '/images/bay.webp', text: 'Explore inspiring locations, local highlights, and distinctive neighborhoods worth building your journey around.' },
  { title: 'Curated Travel Experiences', image: '/images/arrival.webp', text: 'Add airport pickup, dining, and local experiences to your stay.' },
]

const faqs = [
  ['How do I make a reservation?', 'Choose a destination, your dates, and the number of guests. Pick available rooms and sign in to send a reservation request. You can follow its status from your account.'],
  ['Can I book more than one room?', 'Yes. Select the rooms you need at the same hotel for the same dates and send one reservation request.'],
  ['Can I change or cancel a reservation?', 'Open the reservation in your account. You can change rooms or dates before arrival, subject to availability. Free cancellation is available until two days before check-in. The hotel can review later requests.'],
  ['How can I request airport pickup?', 'Open your reservation and add an airport pickup request. Include your flight number and arrival time so the hotel team can follow up.'],
  ['Where can I see my bill?', 'Your account shows your room charges, dining orders, services, and payment history for each stay. Receipts are available after payment.'],
]

function Flounce({ children }: { children: string }) {
  return <><span className="sr-only">{children}</span><span aria-hidden="true"><em className="script flounce">{children.slice(0, 1)}</em>{children.slice(1)}</span></>
}

function HeroSearch() {
  const navigate = useNavigate()
  const [arrival, setArrival] = useState(() => dateAfter(7))
  const [departure, setDeparture] = useState(() => dateAfter(9))
  const openPicker = (input: HTMLInputElement) => { try { input.showPicker() } catch { /* unsupported */ } }
  return <form id="book" className="hero-search" onSubmit={event => {
    event.preventDefault()
    const values = new URLSearchParams()
    new FormData(event.currentTarget).forEach((value, key) => { if (value) values.set(key, String(value)) })
    navigate('/stays?' + values.toString())
  }}>
    <Field label="Location" tone="yellow" icon={<LocateFixed size={17} aria-hidden="true" />}>
      <select name="location" defaultValue="dhaka">
        <option value="dhaka">Dhaka, Bangladesh</option><option value="cox-bazar">Cox’s Bazar, Bangladesh</option><option value="sylhet">Sylhet, Bangladesh</option><option value="">All destinations</option>
      </select>
    </Field>
    <Field label="Guest" tone="blue" icon={<Users size={17} aria-hidden="true" />}>
      <select name="guests" defaultValue="3">{Array.from({ length: 12 }, (_, i) => <option key={i + 1} value={i + 1}>{i + 1} {i === 0 ? 'Person' : 'People'}</option>)}</select>
    </Field>
    <Field label="Check In" tone="lavender" icon={<CalendarDays size={17} aria-hidden="true" />}>
      <input name="from" type="date" required min={localDate()} value={arrival} onClick={event => openPicker(event.currentTarget)} onChange={event => {
        setArrival(event.target.value)
        if (event.target.value && departure <= event.target.value) { const next = new Date(event.target.value + 'T12:00:00'); next.setDate(next.getDate() + 1); setDeparture(localDate(next)) }
      }} />
    </Field>
    <Field label="Check Out" tone="green" icon={<CalendarDays size={17} aria-hidden="true" />}>
      <input name="to" type="date" required min={arrival} value={departure} onClick={event => openPicker(event.currentTarget)} onChange={event => setDeparture(event.target.value)} />
    </Field>
    <button className="hero-submit" type="submit">Search Hotel</button>
  </form>
}

function Medallion() {
  return <a href="#approach" className="medallion" aria-label="Scroll to explore">
    <svg viewBox="0 0 150 150" aria-hidden="true">
      <defs><path id="ring" d="M75 75 m-55 0 a55 55 0 1 1 110 0 a55 55 0 1 1 -110 0" /></defs>
      <text className="ring-text"><textPath href="#ring">Our solutions • Scroll now. Explore • Our solutions • Scroll now. Explore •</textPath></text>
    </svg>
    <span>Nestora</span>
  </a>
}

function Approach() {
  const [pos, setPos] = useState(0)
  const center = pos + 1
  const cards = Array.from({ length: 7 }, (_, i) => center - 3 + i)
  const step = (amount: number) => setPos(pos + amount)
  return <section id="approach" className="approach landing-section">
    <div className="approach-heading">
      <h2>The<em className="script approach-script">Nestora</em>Approach</h2>
      <p>Nestora curates unique hotels, villas, and retreats that offer more than just a room, and <span>they provide a sense of place, warm hospitality, and memorable experiences.</span></p>
    </div>
    <div className="approach-stage" aria-label="The Nestora approach">
      {cards.map(virtual => {
        const offset = virtual - center
        const item = approach[mod(virtual, approach.length)]
        return <article key={virtual} className="ap-card" data-o={offset} aria-hidden={Math.abs(offset) > 1}>
          <img className="full" src={item.image} alt="" loading="lazy" />
          <img className="small" src={item.image} alt="" loading="lazy" />
          <i className="shade" />
          <Link className="arrow" to="/stays" tabIndex={offset === 0 ? 0 : -1} aria-label={item.title}><ArrowRight size={18} style={{ transform: 'rotate(-45deg)' }} /></Link>
          <div className="copy"><h3>{item.title}</h3><p>{item.text}</p></div>
        </article>
      })}
    </div>
    <div className="approach-controls">
      <button className="circle-control" type="button" aria-label="Previous experience" onClick={() => step(-1)}><ChevronLeft size={20} /></button>
      <span className="count">01</span>
      <div className="progress" aria-hidden="true"><i style={{ left: (mod(pos, approach.length) / (approach.length - 1)) * 75 + '%' }} /></div>
      <span className="count">{String(approach.length).padStart(2, '0')}</span>
      <button className="circle-control filled" type="button" aria-label="Next experience" onClick={() => step(1)}><ChevronRight size={20} /></button>
    </div>
    <p className="sr-only" aria-live="polite">{approach[mod(center, approach.length)].title}</p>
  </section>
}

function Discover() {
  return <section id="discover" className="discover landing-section">
    <div className="landing-shell">
      <div className="discover-title">
        <h2><Flounce>Discover</Flounce> a Spot<br />You’ll Love Hanging Out In</h2>
        <p>Explore handpicked hotels, private retreats, and distinctive stays chosen for their location, design, and unforgettable hospitality.</p>
      </div>
      <div className="spot-grid">
        {spots.map(spot => <article className="spot" key={spot.name}>
          <Link to="/stays" className="spot-photo" aria-label={'Explore ' + spot.name}>
            <img src={spot.image} alt="" loading="lazy" />
            <span className="tag solid">{spot.stay}</span><span className="tag glass">{spot.guests}</span>
          </Link>
          <div className="spot-body">
            <p className="spot-place">{spot.place}</p>
            <h3><Link to="/stays">{spot.name}</Link></h3>
            <Link to="/stays" className="spot-arrow" aria-label={'View ' + spot.name}><ArrowRight size={18} style={{ transform: 'rotate(-45deg)' }} /></Link>
            <div className="spot-foot">
              <span className="rating"><Star size={19} fill="currentColor" aria-hidden="true" /> {spot.rating} <small>({spot.reviews})</small></span>
              <span className="price">$ {spot.price}<small>/PN</small></span>
            </div>
          </div>
        </article>)}
      </div>
    </div>
  </section>
}

function Glyph({ kind }: { kind: string }) {
  if (kind === 'red') return <svg viewBox="0 0 64 64" aria-hidden="true"><path d="M8 6 32 20 56 6V26L32 40 8 26Z" fill="#e8504f" /><path d="M8 30 32 44 56 30V50L32 64 8 50Z" fill="#7b3a37" /><path d="M8 26 32 40V44L8 30Z" fill="#f08a84" /></svg>
  if (kind === 'green') return <svg viewBox="0 0 64 64" aria-hidden="true"><path d="M32 0 64 32 32 64 0 32Z" fill="#8cc152" /><path d="M32 0 64 32 32 32Z" fill="#4e6a2c" /><path d="M0 32 32 32 32 64Z" fill="#4e6a2c" /><path d="M32 18 46 32 32 46 18 32Z" fill="#fff" /></svg>
  if (kind === 'teal') return <svg viewBox="0 0 64 64" aria-hidden="true"><path d="M2 8 30 0V28L2 36Z" fill="#8dd6c0" /><path d="M34 36 62 28V56L34 64Z" fill="#8dd6c0" /><path d="M2 40 30 32V60L2 40Z" fill="#8dd6c0" /><path d="M34 6 62 28 34 36Z" fill="#3c4a4b" /></svg>
  return <svg viewBox="0 0 64 64" aria-hidden="true"><path d="M2 20 32 4 62 20V32L32 16 2 32Z" fill="#f7a24b" /><path d="M2 36 32 20 62 36V50L32 34 2 50Z" fill="#f7a24b" /><path d="M2 32 32 16 62 32 32 28Z" fill="#7a4a2d" /><path d="M2 50 32 34 62 50 62 56 32 44 2 56Z" fill="#7a4a2d" /></svg>
}

function Designed() {
  return <section className="designed" aria-labelledby="designed-title">
    <div className="designed-inner">
      <h2 id="designed-title"><Flounce>Designed</Flounce> Around the<br />Way You Travel</h2>
      <p className="designed-intro">From discovering hidden gems to booking with confidence, we make every step of your hotel experience feel effortless.</p>
      <div className="designed-grid">
        <div className="stat t-stat1"><strong>12K+</strong><span>Curated Properties</span></div>
        {features.map((feature, index) => <article key={feature.title} className={'feature f' + (index + 1)}><Glyph kind={feature.glyph} /><div><h3>{feature.title}</h3><p>{feature.text}</p></div></article>)}
        <div className="stat t-stat2"><strong>40K+</strong><span>Happy Travelers</span></div>
      </div>
    </div>
  </section>
}

function Services() {
  const [open, setOpen] = useState(2)
  return <section id="services" className="services landing-section">
    <div className="landing-shell">
      <h2><Flounce>Everything</Flounce> You Need<br />for an Extraordinary Journey</h2>
      <div className="service-list">
        {services.map((item, index) => <div key={item.title} className={index === open ? 'service-row expanded' : 'service-row'}>
          <span className="service-number">{String(index + 1).padStart(2, '0')}</span>
          <div className="service-copy">
            <h3><button type="button" aria-expanded={index === open} aria-controls={'service-' + index} onClick={() => setOpen(index === open ? -1 : index)}>{item.title}</button></h3>
            <div className="service-reveal" id={'service-' + index}><div><p>{item.text}</p><Link className="learn-more" to="/stays" tabIndex={index === open ? 0 : -1}>Learn More</Link></div></div>
          </div>
          <img src={item.image} alt="" loading="lazy" />
        </div>)}
      </div>
    </div>
  </section>
}

function Faq() {
  const [open, setOpen] = useState<number | null>(null)
  return <section id="faq" className="landing-faq landing-section">
    <div className="landing-shell faq-shell">
      <h2>Before You <em className="script">Arrive</em></h2>
      <div className="faq-list">{faqs.map(([question, answer], index) => <div className={open === index ? 'faq-item open' : 'faq-item'} key={question}>
        <button type="button" aria-expanded={open === index} aria-controls={'faq-' + index} onClick={() => setOpen(open === index ? null : index)}>{question}<Plus aria-hidden="true" size={22} /></button>
        <div className="faq-reveal" id={'faq-' + index}><div><p>{answer}</p></div></div>
      </div>)}</div>
    </div>
  </section>
}

export function Home() {
  return <div className="landing-site" id="top">
    <SiteHeader home />
    <main id="content">
      <section className="landing-hero" aria-labelledby="hero-title">
        <div className="landing-intro">
          <h1 id="hero-title"><em className="script">Find a Stay</em><span>that Feels Like Your Destination</span></h1>
          <p>Discover exceptional hotels, private retreats, and unique stays selected for how they make you feel, not just where they are.</p>
        </div>
        <div className="landing-hero-photo">
          <picture><source media="(max-width: 760px)" srcSet="/images/pavilion.webp" /><img src="/images/daylight-hotel.webp" alt="A modern hotel beside a reflecting pool and tropical garden" fetchPriority="high" width="1728" height="972" /></picture>
          <Medallion />
        </div>
        <div className="landing-booking"><HeroSearch /></div>
      </section>
      <Approach />
      <Discover />
      <Designed />
      <Services />
      <Faq />
    </main>
    <SiteFooter home />
  </div>
}
