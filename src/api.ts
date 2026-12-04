import { createClient } from '@supabase/supabase-js'

const url = import.meta.env.VITE_SUPABASE_URL
const publicKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY
export const supabase = url && publicKey ? createClient(url, publicKey) : null
export const isDemo = import.meta.env.DEV && !url

export type Profile = {
  id: string
  email: string
  name: string
  phone: string
  photo?: string | null
  role: 'guest' | 'admin' | 'front_desk' | 'restaurant' | 'housekeeping' | 'maintenance' | 'employee'
}

async function local<T>(route: string, body = {}): Promise<T> {
  const token = localStorage.getItem('redmere-session')
  const response = await fetch('/__redmere/' + route, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
    body: JSON.stringify(body),
  })
  const result = await response.json()
  if (result.error) throw new Error(result.error)
  return result.data
}

export async function api<T>(action: string, payload: Record<string, unknown> = {}): Promise<T> {
  if (!supabase) {
    if (isDemo) return local<T>('rpc', { action, payload })
    throw new Error('Nestora’s hotel connection is unavailable.')
  }
  const { data, error } = await supabase.rpc('hotel_api', { action, payload })
  if (error) throw new Error(error.code === '23503' ? 'This record is in use or a related record is missing.'
    : error.code === '23505' ? 'A record with these details already exists.'
    : error.code === '23514' || error.code === '22P02' ? 'Check the entered values.' : error.message)
  return data as T
}

export async function authenticate(email: string, password: string, name?: string) {
  if (!supabase) {
    if (!isDemo) throw new Error('Account services are unavailable.')
    const { token } = await local<{ token: string }>(name === undefined ? 'login' : 'register', { email, password, name })
    localStorage.setItem('redmere-session', token)
    return true
  }
  const result = name === undefined ? await supabase.auth.signInWithPassword({ email, password })
    : await supabase.auth.signUp({ email, password, options: { data: { name }, emailRedirectTo: location.origin + '/account' } })
  if (result.error) throw result.error
  return Boolean(result.data.session)
}

export async function signOut() {
  if (supabase) {
    const { error } = await supabase.auth.signOut()
    if (error) throw error
  } else if (isDemo) {
    await local('logout')
    localStorage.removeItem('redmere-session')
  }
}

export async function updatePassword(password: string) {
  if (supabase) {
    const { error } = await supabase.auth.updateUser({ password })
    if (error) throw error
  } else if (isDemo) await local('password', { password })
}