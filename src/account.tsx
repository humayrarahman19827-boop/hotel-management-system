import { useEffect, useState } from 'react'
import { Link, Navigate, useNavigate, useSearchParams } from 'react-router'
import { api, authenticate, isDemo, signOut, supabase, updatePassword, type Profile } from './api'
import { Alert, formValues, Page, useAction } from './components'
import { ReservationList } from './reservations'
import { MembershipPanel, Notifications } from './membership'
import { setProfile, useAppDispatch, useAppSelector } from './store'

export function Session() {
  const dispatch = useAppDispatch()
  useEffect(() => {
    let live = true
    const load = () => api<Profile | null>('me').then(profile => { if (live) dispatch(setProfile(profile)) })
      .catch(() => { if (live) dispatch(setProfile(null)) })
    void load()
    const subscription = supabase?.auth.onAuthStateChange((event) => {
      if (event !== 'INITIAL_SESSION') setTimeout(() => { if (live) void load() }, 0)
    }).data.subscription
    return () => { live = false; subscription?.unsubscribe() }
  }, [dispatch])
  return null
}

export function SignIn() {
  const [register, setRegister] = useState(false)
  const [notice, setNotice] = useState('')
  const [params] = useSearchParams()
  const navigate = useNavigate()
  const dispatch = useAppDispatch()
  const action = useAction()
  const returnTo = params.get('next')
  return <div className="panel auth-panel">
    <h2>{register ? 'Create an account' : 'Sign in'}</h2>
    <form className="fields" key={String(register)} onSubmit={event => {
      const fields = formValues(event)
      setNotice('')
      void action.run(async () => {
        if (!(await authenticate(fields.email, fields.password, register ? fields.name : undefined))) {
          setNotice('Check your email to confirm your account, then return to sign in.')
          return
        }
        const me = await api<Profile>('me')
        dispatch(setProfile(me))
        if (returnTo && /^\/(stays|dashboard|operations)(\?|\/|$)/.test(returnTo)) navigate(returnTo, { replace: true })
        else if (me && me.role !== 'guest') navigate('/dashboard', { replace: true })
      })
    }}>
      {register && <label>Full name<input name="name" autoComplete="name" required maxLength={100} /></label>}
      <label>Email<input name="email" type="email" autoComplete="email" required /></label>
      <label>Password<input name="password" type="password" autoComplete={register ? 'new-password' : 'current-password'} minLength={8} maxLength={128} required /></label>
      <button className="button button-primary" disabled={action.busy}>{register ? 'Create account' : 'Sign in'}</button>
    </form>
    <Alert>{action.error}</Alert><Alert success>{notice}</Alert>
    <button className="text-button" onClick={() => { setRegister(!register); setNotice('') }}>{register ? 'Already registered? Sign in' : 'New to Nestora? Create an account'}</button>
    {isDemo && <details className="demo-details"><summary>Local demo staff credentials</summary><p>staff@nestora.test<br />RedmereDemo99!</p></details>}
  </div>
}

export function ProfileEditor({ profile }: { profile: Profile }) {
  const dispatch = useAppDispatch()
  const profileAction = useAction()
  const passwordAction = useAction()
  return <div className="panel-grid">
    <section className="panel"><h2>Personal information</h2>
      <form className="fields" onSubmit={event => {
        const fields = formValues(event)
        void profileAction.run(async () => { dispatch(setProfile(await api('save_profile', fields))) }, 'Profile saved.')
      }}>
        <label>Email<input value={profile.email} disabled /></label>
        <label>Full name<input name="name" defaultValue={profile.name} maxLength={100} required /></label>
        <label>Phone<input name="phone" type="tel" defaultValue={profile.phone} maxLength={40} /></label>
        <button className="button button-primary" disabled={profileAction.busy}>Save profile</button>
      </form>
      <Alert>{profileAction.error}</Alert><Alert success>{profileAction.message}</Alert>
    </section>
    <section className="panel"><h2>Change password</h2>
      <form className="fields" onSubmit={event => {
        const form = event.currentTarget
        const fields = formValues(event)
        void passwordAction.run(async () => { await updatePassword(fields.password); form.reset() }, 'Password updated.')
      }}>
        <label>New password<input name="password" type="password" autoComplete="new-password" minLength={8} maxLength={128} required /></label>
        <button className="button button-primary" disabled={passwordAction.busy}>Update password</button>
      </form>
      <Alert>{passwordAction.error}</Alert><Alert success>{passwordAction.message}</Alert>
    </section>
  </div>
}

export function Account() {
  const { profile, ready } = useAppSelector(state => state.account)
  const dispatch = useAppDispatch()
  const action = useAction()
  if (ready && profile && profile.role !== 'guest') return <Navigate to="/dashboard" replace />
  return <Page title={profile?.name ? 'Welcome, ' + profile.name.split(' ')[0] : 'Your Nestora account'}>
    {!ready ? <p role="status">Loading account…</p> : !profile ? <SignIn /> : <>
      <div className="toolbar">
        <Link className="button button-primary" to="/stays">Explore stays</Link>
        {profile.role !== 'guest' && <Link className="button button-secondary" to="/dashboard">Staff portal</Link>}
        <button className="button button-secondary" disabled={action.busy} onClick={() => action.run(async () => { await signOut(); dispatch(setProfile(null)) })}>Sign out</button>
      </div>
      <Alert>{action.error}</Alert>
      <ReservationList />
      <div className="panel-grid"><Notifications /><MembershipPanel /></div>
      <ProfileEditor profile={profile} />
    </>}
  </Page>
}