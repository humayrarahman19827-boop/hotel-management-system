import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('availability filters by branch, rate and capacity, with exclusive checkout dates', async t => {
  const { call, db, guest } = await fixture(t)
  const [{ start_date: day, next_date: next, later }] = (await db.query("select (hotel.today()+2)::text as start_date,(hotel.today()+3)::text as next_date,(hotel.today()+4)::text later")).rows
  const params = { location:'dhaka', from:day, to:next, budget:10000, capacity:3 }
  const [suite] = await call(null,'availability',params)
  assert.equal(suite.category,'Garden suite')
  assert.ok(suite.facilities.includes('Wi-Fi'))
  await call(guest, 'create_reservation', { branch_id:'dhaka', from:day, to:next, guests:3, room_ids:suite.room_ids })
  assert.deepEqual(await call(null,'availability',params),[])
  assert.equal((await call(null,'availability',{...params,from:next,to:later})).length,1)
  await assert.rejects(call(null,'availability',{...params,to:day}),/valid dates/)
})