import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('records can be saved with blank optional fields and defaults still apply', async t => {
  const {call, db, admin} = await fixture(t)
  const [{today}] = (await db.query("select hotel.today()::text today")).rows
  const [dept] = await call(admin,'catalog',{resource:'departments',manage:true})
  const employee = await call(admin,'catalog',{resource:'employees',operation:'save',data:{name:'Blank Photo',email:'blank@test.invalid',branch_id:'dhaka',department_id:dept.id,designation:'',photo:'',salary:1000,hired_on:null}})
  assert.ok(employee.hired_on)
  const attendance = await call(admin,'catalog',{resource:'attendance',operation:'save',data:{employee_id:employee.id,work_date:today,status:'present',clock_in:null,clock_out:null,note:''}})
  assert.equal(attendance.clock_in,null)
  const offer = await call(admin,'catalog',{resource:'offers',operation:'save',data:{code:'BLANK5',title:'Blank',percent:5,valid_from:null,valid_until:today}})
  assert.equal(offer.valid_from,today)
  const expense = await call(admin,'catalog',{resource:'expenses',operation:'save',data:{branch_id:'dhaka',category:'other',amount:10,spent_on:null}})
  assert.equal(expense.spent_on,today)
  const cleared = await call(admin,'catalog',{resource:'attendance',operation:'save',id:attendance.id,data:{clock_in:null,status:'late'}})
  assert.equal(cleared.status,'late')
})
