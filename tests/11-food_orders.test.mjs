import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('room orders use server menu prices and move through preparation and delivery', async t => {
  const {call, db, guest, other, admin} = await fixture(t)
  const [{arrive,depart}] = (await db.query("select hotel.today()::text arrive,(hotel.today()+1)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',room_ids:rooms.room_ids.slice(0,1)})
  const [restaurant] = await call(null,'dining_menu',{branch_id:'dhaka'})
  const item = restaurant.items[0]
  const payload = {id:booking.id, restaurant_id:restaurant.id, room_id:booking.rooms[0].id,items:{[item.id]:2},total:0}
  await assert.rejects(call(guest,'food_order_create',payload),/checked-in guests/)
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  await call(admin,'record_stay',{id:booking.id,event:'check_in'})
  const order = await call(guest,'food_order_create',payload)
  assert.equal(order.total,item.price*2)
  assert.deepEqual(await call(other,'food_orders_list',{id:booking.id}),[])
  for (const status of ['accepted','preparing','out_for_delivery','delivered']) await call(admin,'food_order_update',{id:order.id,status})
  assert.equal((await call(guest,'food_orders_list',{id:booking.id}))[0].status,'delivered')
})