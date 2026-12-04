import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('multi-room bookings hold stock, safely retry, and release rooms when rejected', async t => {
  const { call, db, guest, other, admin } = await fixture(t)
  const [{ arrive, depart }] = (await db.query("select (hotel.today()+2)::text arrive,(hotel.today()+4)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka',from:arrive,to:depart})
  const booking = {from:arrive,to:depart,branch_id:'dhaka',guests:4,room_ids:rooms.room_ids,request_id:crypto.randomUUID()}
  const reserved = await call(guest,'create_reservation',booking)
  assert.equal(reserved.rooms.length,2)
  assert.equal(reserved.room_total,25200)
  assert.match(reserved.code,/^RM-/)
  assert.equal((await call(guest,'create_reservation',booking)).id,reserved.id)
  assert.deepEqual(await call(other,'reservation_list'),[])
  await assert.rejects(call(other,'create_reservation',{...booking,request_id:crypto.randomUUID()}),/no longer available/)
  await assert.rejects(call(guest,'reservation_admin',{id:reserved.id,decision:'confirmed'}),/permission/)
  await call(admin,'reservation_admin',{id:reserved.id,decision:'rejected'})
  assert.equal((await call(null,'availability',{location:'dhaka',from:arrive,to:depart}))[0].room_ids.length,2)
})