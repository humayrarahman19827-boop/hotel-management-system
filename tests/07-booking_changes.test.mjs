import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('guests can reschedule their own booking and urgent cancellations enter staff review', async t => {
  const { call, db, guest, other, admin } = await fixture(t)
  const [{ arrive, depart, tomorrow }] = (await db.query("select (hotel.today()+3)::text arrive,(hotel.today()+4)::text depart,(hotel.today()+1)::text tomorrow")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const payload = {from:arrive,to:depart,branch_id:'dhaka',guests:3,room_ids:rooms.room_ids}
  const booking = await call(guest,'create_reservation',payload)
  assert.equal((await call(guest,'availability',{...payload,location:'dhaka',edit:booking.id}))[0].room_ids.length,2)
  assert.equal((await call(other,'availability',{...payload,location:'dhaka',edit:booking.id}))[0].category,'Garden suite')
  await assert.rejects(call(other,'modify_reservation',{...payload,id:booking.id}),/another guest/)
  await call(guest,'modify_reservation',{...payload,id:booking.id,from:tomorrow})
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  assert.equal((await call(guest,'cancel_reservation',{id:booking.id})).status,'cancel_requested')
  assert.equal((await call(admin,'cancel_reservation',{id:booking.id,review:true,decision:'decline'})).status,'confirmed')
  await call(guest,'cancel_reservation',{id:booking.id})
  assert.equal((await call(admin,'cancel_reservation',{id:booking.id,review:true,decision:'approve'})).status,'cancelled')
})