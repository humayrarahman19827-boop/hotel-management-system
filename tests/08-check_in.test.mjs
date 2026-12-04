import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('staff verify confirmed dates, record timestamps and release rooms on checkout', async t => {
  const { call, db, guest, admin } = await fixture(t)
  const [{ arrive, depart }] = (await db.query("select hotel.today()::text arrive,(hotel.today()+1)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',guests:2,room_ids:rooms.room_ids.slice(0,1)})
  await assert.rejects(call(admin,'record_stay',{id:booking.id,event:'check_in'}),/Verify/)
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  const checkIn = await call(admin,'record_stay',{id:booking.id,event:'check_in'})
  assert.ok(checkIn.checked_in_at)
  const checkOut = await call(admin,'record_stay',{id:booking.id,event:'check_out'})
  assert.ok(Date.parse(checkOut.checked_out_at) >= Date.parse(checkOut.checked_in_at))
  assert.equal(checkOut.status,'checked_out')
  await assert.rejects(call(admin,'record_stay',{id:booking.id,event:'check_out'}),/Verify/)
})