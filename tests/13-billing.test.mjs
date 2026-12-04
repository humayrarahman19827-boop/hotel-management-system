import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('bills combine room, food and service charges with partial payments, refunds and receipts', async t => {
  const {call, db, guest, other, admin} = await fixture(t)
  const [{arrive,depart}] = (await db.query("select hotel.today()::text arrive,(hotel.today()+2)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',room_ids:rooms.room_ids.slice(0,1)})
  await assert.rejects(call(guest,'payment_create',{id:booking.id,amount:10}),/confirmed/)
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  await call(admin,'record_stay',{id:booking.id,event:'check_in'})
  const [restaurant] = await call(null,'dining_menu',{branch_id:'dhaka'})
  const item = restaurant.items[0]
  await call(guest,'food_order_create',{id:booking.id,restaurant_id:restaurant.id,room_id:booking.rooms[0].id,items:{[item.id]:2}})
  const laundry = (await call(null,'catalog',{resource:'services'})).find(s => s.name==='Laundry')
  await call(guest,'service_order_create',{id:booking.id,service_id:laundry.id})
  const bill = await call(guest,'bill_get',{id:booking.id})
  assert.equal(bill.rooms, booking.room_total)
  assert.equal(bill.total, booking.room_total + item.price*2 + 450)
  await assert.rejects(call(other,'bill_get',{id:booking.id}),/unavailable/)
  const payment = await call(guest,'payment_create',{id:booking.id,amount:1000,method:'card'})
  await assert.rejects(call(guest,'payment_create',{id:booking.id,amount:bill.total,method:'card'}),/balance/)
  await assert.rejects(call(guest,'payment_create',{id:booking.id,amount:5,method:'cash'}),/method/)
  assert.equal((await call(guest,'bill_get',{id:booking.id})).balance, bill.total-1000)
  await call(admin,'payment_create',{id:booking.id,amount:bill.total-1000,method:'cash'})
  assert.equal((await call(guest,'bill_get',{id:booking.id})).balance, 0)
  await assert.rejects(call(guest,'refund_create',{id:booking.id,amount:100}),/permission/)
  await assert.rejects(call(admin,'refund_create',{id:booking.id,amount:bill.total+1}),/Refund/)
  await call(admin,'refund_create',{id:booking.id,amount:200})
  assert.equal((await call(guest,'bill_get',{id:booking.id})).balance, 200)
  const receipt = await call(guest,'receipt_get',{id:payment.id})
  assert.equal(receipt.booking, booking.code)
  await assert.rejects(call(other,'receipt_get',{id:payment.id}),/unavailable/)
  assert.equal((await call(admin,'payments_list')).length, 3)
})
