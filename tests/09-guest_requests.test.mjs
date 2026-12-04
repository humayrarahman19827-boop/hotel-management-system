import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('guests submit preferences and lost property, and staff can respond', async t => {
  const {call, db, guest, other, admin} = await fixture(t)
  const [{arrive, depart}] = (await db.query("select hotel.today()::text arrive,(hotel.today()+1)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',room_ids:rooms.room_ids.slice(0,1)})
  const made = await call(guest,'request_create',{id:booking.id,kind:'airport_pickup',detail:'Flight BG 201'})
  await assert.rejects(call(other,'request_create',{id:booking.id,kind:'extra_bed',detail:'One bed'}),/unavailable/)
  assert.deepEqual(await call(other,'requests_list',{id:booking.id}),[])
  await call(admin,'request_update',{id:made.id,status:'completed',staff_note:'Pickup arranged.'})
  assert.equal((await call(guest,'requests_list',{id:booking.id}))[0].staff_note,'Pickup arranged.')
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  await call(admin,'record_stay',{id:booking.id,event:'check_in'})
  await call(admin,'record_stay',{id:booking.id,event:'check_out'})
  assert.equal((await call(guest,'request_create',{id:booking.id,kind:'lost_item',detail:'A navy jacket'})).kind,'lost_item')
})