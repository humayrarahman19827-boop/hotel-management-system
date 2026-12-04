import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('members earn points, tier and offer discounts reduce the bill', async t => {
  const {call, db, guest, other, admin} = await fixture(t)
  const [{arrive,depart}] = (await db.query("select hotel.today()::text arrive,(hotel.today()+1)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',room_ids:rooms.room_ids.slice(0,1)})
  assert.equal((await call(guest,'membership_get')).member, false)
  assert.equal((await call(null,'offers_list')).length, 2)
  await assert.rejects(call(guest,'offer_apply',{id:booking.id,code:'MEMBER5'}),/members/)
  await assert.rejects(call(guest,'offer_apply',{id:booking.id,code:'NOPE'}),/not valid/)
  await assert.rejects(call(other,'offer_apply',{id:booking.id,code:'WELCOME10'}),/unavailable/)
  let bill = await call(guest,'offer_apply',{id:booking.id,code:'welcome10'})
  assert.equal(bill.discount, booking.room_total*0.1)
  const joined = await call(guest,'membership_join')
  assert.equal(joined.tier.id,'bronze')
  bill = await call(guest,'offer_apply',{id:booking.id,code:'MEMBER5'})
  assert.equal(bill.discount, booking.room_total*0.08)
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  await call(guest,'payment_create',{id:booking.id,amount:1000,method:'card'})
  assert.equal((await call(guest,'membership_get')).points, 10)
  await assert.rejects(call(guest,'offer_apply',{id:booking.id,code:'WELCOME10'}),/before making a payment/)
  await call(admin,'refund_create',{id:booking.id,amount:500})
  const after = await call(guest,'membership_get')
  assert.equal(after.points, 5)
  assert.equal(after.ledger.length, 2)
  assert.equal(after.next_tier.id,'silver')
  await call(admin,'catalog',{resource:'offers',operation:'save',data:{code:'SPRING20',title:'Spring',percent:20,valid_until:depart}})
  assert.equal((await call(null,'offers_list')).length, 3)
  await assert.rejects(call(guest,'catalog',{resource:'offers',manage:true}),/permission/)
  assert.equal((await call(null,'catalog',{resource:'membership_tiers'})).length, 3)
})
