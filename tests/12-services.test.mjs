import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('service charges are server priced and visible after staff scheduling and completion', async t => {
  const {call, db, guest, admin} = await fixture(t)
  const [{arrive,depart}] = (await db.query("select hotel.today()::text arrive,(hotel.today()+1)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',room_ids:rooms.room_ids.slice(0,1)})
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  const item = (await call(null,'catalog',{resource:'services'})).find(item => item.name==='Laundry')
  const order = await call(guest,'service_order_create',{id:booking.id,service_id:item.id,price:1,note:'Pick up after 8 am'})
  assert.equal(order.price,450)
  await assert.rejects(call(guest,'service_order_update',{id:order.id,status:'scheduled'}),/permission/)
  for (const status of ['scheduled','completed']) await call(admin,'service_order_update',{id:order.id,status})
  assert.equal((await call(guest,'service_orders_list',{id:booking.id}))[0].status,'completed')
})