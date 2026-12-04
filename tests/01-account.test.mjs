import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('guest registration initializes a profile and profile edits cannot grant privileges', async t => {
  const { guest, call } = await fixture(t)
  assert.equal(await call(null, 'me'), null)
  assert.equal((await call(guest, 'me')).name, 'Guest')
  const result = await call(guest, 'save_profile', { name: ' Alex ', phone: '+880123', role: 'admin' })
  assert.deepEqual([result.name, result.phone, result.role], ['Alex', '+880123', 'guest'])
  await assert.rejects(call(null, 'save_profile', { name: 'Unexpected' }), /sign in/)
  await assert.rejects(call(guest, 'new_profile'), /Unknown/)
})