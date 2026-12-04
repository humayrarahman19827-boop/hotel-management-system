import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('branch contacts can be edited and archived by admins', async t => {
  const { admin, guest, call } = await fixture(t)
  const request = { resource: 'branches' }
  await assert.rejects(call(guest, 'catalog', {...request, manage:true}), /permission/)
  const branch = { id:'test', name:'Test Hotel', city:'Dhaka', address:'Road 1', phone:'8801212', email:'desk@test.invalid' }
  await call(admin, 'catalog', {...request, operation:'save', data:branch})
  await call(admin, 'catalog', {...request, operation:'save', id:'test', data:{address:'Road 2'}})
  const rows = await call(null, 'catalog', request)
  assert.equal(rows.find(row => row.id === 'test').address, 'Road 2')
  await call(admin, 'catalog', {...request, operation:'remove', id:'test'})
  assert.equal((await call(null, 'catalog', request)).some(row => row.id === 'test'), false)
})