import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('categories publish capacity and prices, while rooms remain staff managed', async t => {
  const { admin, guest, call } = await fixture(t)
  const categories = await call(null, 'catalog', { resource:'categories' })
  assert.deepEqual([categories[0].capacity, categories[0].price], [2,6300])
  await assert.rejects(call(guest, 'catalog', { resource:'rooms' }), /permission/)
  const room = await call(admin, 'catalog', { resource:'rooms', operation:'save', data:{ branch_id:'dhaka', category_id:categories[0].id, number:'105' } })
  await call(admin, 'catalog', { resource:'rooms', operation:'remove', id:room.id })
  assert.equal((await call(admin, 'catalog', { resource:'rooms', manage:true })).find(row => row.id === room.id).active, false)
})