import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('overview analytics reflect bookings and are limited to staff', async t => {
  const {call, db, guest, admin} = await fixture(t)
  const [{arrive,depart}] = (await db.query("select hotel.today()::text arrive,(hotel.today()+2)::text depart")).rows
  const [rooms] = await call(null,'availability',{location:'dhaka'})
  const booking = await call(guest,'create_reservation',{from:arrive,to:depart,branch_id:'dhaka',room_ids:rooms.room_ids.slice(0,2),guests:2})
  await assert.rejects(call(guest,'dashboard_overview',{}),/permission/)
  let empty = await call(admin,'dashboard_overview',{period:'today'})
  assert.equal(empty.occupancy.value,0)
  await call(admin,'reservation_admin',{id:booking.id,decision:'confirmed'})
  const total = (await call(admin,'dashboard_overview',{period:'today'})).rooms_total
  const today = await call(admin,'dashboard_overview',{period:'today'})
  assert.equal(today.occupancy.value, Math.round(1000*2/total)/10)
  assert.equal(today.available.value, total-2)
  assert.equal(today.reservations.value,1)
  assert.equal(today.trend.length,7)
  assert.equal(today.trend.at(-1).value, today.occupancy.value)
  const week = await call(admin,'dashboard_overview',{period:'week'})
  assert.equal(week.trend.length,7)
  assert.ok(week.occupancy.value>0)
  assert.equal(week.revenue_by_type.reduce((sum,row) => sum+row.amount,0) > 0, true)
  const month = await call(admin,'dashboard_overview',{period:'month'})
  assert.ok(month.trend.length>=28)
  assert.equal(week.performance.guests[0],2)
  assert.equal(week.performance.avg_stay[0],2)
  assert.equal((await call(admin,'dashboard_overview',{period:'bogus'})).period,'week')
})
