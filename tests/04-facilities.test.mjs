import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('a category publishes only its assigned facilities and rejects unknown assignments', async t => {
  const { call, admin } = await fixture(t)
  const [facility] = await call(null, 'catalog', { resource:'facilities' })
  const [category] = await call(null, 'catalog', { resource:'categories' })
  const base = { resource:'categories', operation:'save', id:category.id }
  await call(admin, 'catalog', {...base, data:{facility_ids:[facility.id]}})
  assert.deepEqual((await call(null, 'catalog', { resource:'categories' }))[0].facility_ids, [facility.id])
  await assert.rejects(call(admin, 'catalog', {...base,data:{facility_ids:['ffffffff-ffff-ffff-ffff-ffffffffffff']}}), /existing facilities/)
})