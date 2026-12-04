import React from 'react'
import { createRoot } from 'react-dom/client'
import { Provider } from 'react-redux'
import { useEffect } from 'react'
import { BrowserRouter, Navigate, Route, Routes, Link, useLocation, useParams } from 'react-router'
import '@fontsource-variable/inter'
import '@fontsource-variable/playfair-display'
import '@fontsource/instrument-serif/latin-400.css'
import '@fontsource/pinyon-script/latin-400.css'
import './styles.css'
import './portal.css'
import { Dining } from './dining'
import { Stays } from './stays'
import { Home } from './landing'
import { Page } from './components'
import { StayDetails } from './stay-details'
import { Account, Session } from './account'
import { Operations } from './operations'
import { store } from './store'

// Every new page opens at its top; links with a #section still jump to that section.
function ScrollToTop() {
  const { pathname, hash } = useLocation()
  useEffect(() => { if (!hash) window.scrollTo(0, 0) }, [pathname, hash])
  return null
}

// Old staff links keep working.
function OldPath() { const { section } = useParams(); return <Navigate to={'/dashboard' + (section ? '/' + section : '')} replace /> }

createRoot(document.getElementById('root')!).render(
  <React.StrictMode><Provider store={store}><BrowserRouter><ScrollToTop /><Session /><Routes>
    <Route path="/" element={<Home />} />
    <Route path="/stays" element={<Stays />} />
    <Route path="/dining" element={<Dining />} />
    <Route path="/account" element={<Account />} />
    <Route path="/account/stays/:id" element={<StayDetails />} />
    <Route path="/dashboard/:section?" element={<Operations />} />
    <Route path="/operations/:section?" element={<OldPath />} />
    <Route path="*" element={<Page title="Page unavailable"><Link to="/">Return home</Link></Page>} />
  </Routes></BrowserRouter></Provider></React.StrictMode>,
)