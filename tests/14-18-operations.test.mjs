import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

async function staffSetup(t) {
  const f = await fixture(t)
  const { call, db, admin } = f
  const departments = await call(admin, 'catalog', { resource: 'departments', manage: true })
  const dept = name => departments.find(d => d.name === name).id
  const hire = async (email, department) => {
    const { rows } = await db.query("insert into auth.users(email,raw_user_meta_data) values ($1,'{}') returning id", [email])
    const employee = await call(admin, 'catalog', { resource: 'employees', operation: 'save', data: { name: email.split('@')[0], email, branch_id: 'dhaka', department_id: dept(department), designation: 'Associate', salary: 30000 } })
    return { id: rows[0].id, employee }
  }
  return { ...f, hire, dept }
}

test('employees are managed by admins and linked accounts receive their department role', async t => {
  const { call, guest, admin, hire, db } = await staffSetup(t)
  await assert.rejects(call(guest, 'catalog', { resource: 'employees', manage: true }), /permission/)
  const maid = await hire('maid@test.invalid', 'Housekeeping')
  assert.equal(maid.employee.profile_id, maid.id)
  assert.equal((await db.query('select role from hotel.profiles where id=$1', [maid.id])).rows[0].role, 'housekeeping')
  await call(admin, 'catalog', { resource: 'employees', operation: 'remove', id: maid.employee.id })
  assert.equal((await db.query('select role from hotel.profiles where id=$1', [maid.id])).rows[0].role, 'guest')
})

test('administrators schedule shifts and attendance that employees can view', async t => {
  const { call, admin, hire, guest, db } = await staffSetup(t)
  const clerk = await hire('clerk@test.invalid', 'Front office')
  const [{ today }] = (await db.query('select hotel.today()::text today')).rows
  await call(admin, 'catalog', { resource: 'shifts', operation: 'save', data: { employee_id: clerk.employee.id, shift_date: today, starts: '08:00', ends: '16:00' } })
  await assert.rejects(call(admin, 'catalog', { resource: 'shifts', operation: 'save', data: { employee_id: clerk.employee.id, shift_date: today, starts: '08:00', ends: '17:00' } }), /already exists|unique|duplicate/i)
  await call(admin, 'catalog', { resource: 'attendance', operation: 'save', data: { employee_id: clerk.employee.id, work_date: today, status: 'late', clock_in: '08:20' } })
  const mine = await call(clerk.id, 'my_schedule')
  assert.equal(mine.shifts.length, 1)
  assert.equal(mine.attendance[0].status, 'late')
  assert.equal((await call(guest, 'my_schedule')).employee, null)
  await assert.rejects(call(clerk.id, 'catalog', { resource: 'shifts', manage: true }), /permission/)
})

test('checkout creates a cleaning task that housekeeping completes', async t => {
  const { call, admin, hire, guest, other, db } = await staffSetup(t)
  const maid = await hire('maid@test.invalid', 'Housekeeping')
  const [{ arrive, depart }] = (await db.query("select hotel.today()::text arrive,(hotel.today()+1)::text depart")).rows
  const [rooms] = await call(null, 'availability', { location: 'dhaka' })
  const booking = await call(guest, 'create_reservation', { from: arrive, to: depart, branch_id: 'dhaka', room_ids: rooms.room_ids.slice(0, 1) })
  await call(admin, 'reservation_admin', { id: booking.id, decision: 'confirmed' })
  await call(admin, 'record_stay', { id: booking.id, event: 'check_in' })
  await call(admin, 'record_stay', { id: booking.id, event: 'check_out' })
  const [task] = await call(admin, 'hk_tasks')
  assert.equal(task.room_status, 'dirty')
  assert.deepEqual(await call(maid.id, 'hk_tasks'), [])
  await assert.rejects(call(other, 'hk_tasks'), /permission/)
  await call(admin, 'hk_task_save', { id: task.id, employee_id: maid.employee.id })
  await assert.rejects(call(maid.id, 'hk_task_update', { id: task.id, status: 'done' }), /next cleaning/)
  await call(maid.id, 'hk_task_update', { id: task.id, status: 'in_progress' })
  assert.equal((await call(maid.id, 'hk_tasks'))[0].room_status, 'cleaning')
  await call(maid.id, 'hk_task_update', { id: task.id, status: 'done' })
  assert.equal((await call(admin, 'hk_tasks'))[0].room_status, 'clean')
})

test('maintenance issues are reported, assigned, repaired and costed', async t => {
  const { call, admin, hire, guest } = await staffSetup(t)
  const fixer = await hire('fixer@test.invalid', 'Maintenance')
  const clerk = await hire('clerk@test.invalid', 'Front office')
  await assert.rejects(call(guest, 'maint_report', { branch_id: 'dhaka', title: 'Leak' }), /permission/)
  const issue = await call(clerk.id, 'maint_report', { branch_id: 'dhaka', title: 'Broken lamp', priority: 'high' })
  assert.equal((await call(fixer.id, 'maint_list')).length, 0)
  await assert.rejects(call(clerk.id, 'maint_assign', { id: issue.id, employee_id: fixer.employee.id }), /permission/)
  await assert.rejects(call(admin, 'maint_assign', { id: issue.id, employee_id: clerk.employee.id }), /maintenance employee/)
  await call(admin, 'maint_assign', { id: issue.id, employee_id: fixer.employee.id })
  assert.equal((await call(fixer.id, 'maint_list')).length, 1)
  await assert.rejects(call(clerk.id, 'maint_update', { id: issue.id, status: 'in_progress' }), /unavailable/)
  await call(fixer.id, 'maint_update', { id: issue.id, status: 'in_progress' })
  const done = await call(fixer.id, 'maint_update', { id: issue.id, status: 'resolved', cost: 1250 })
  assert.equal(done.cost, 1250)
  assert.ok(done.resolved_at)
})

test('inventory tracks stock, flags low items and turns them into purchase requests', async t => {
  const { call, admin, guest } = await staffSetup(t)
  const supplier = await call(admin, 'catalog', { resource: 'suppliers', operation: 'save', data: { name: 'Fresh Foods Ltd' } })
  const item = await call(admin, 'catalog', { resource: 'inventory_items', operation: 'save', data: { branch_id: 'dhaka', name: 'Rice', category: 'food', unit: 'kg', reorder_level: 20, supplier_id: supplier.id } })
  await assert.rejects(call(guest, 'inventory_list'), /permission/)
  await call(admin, 'stock_move', { id: item.id, reason: 'purchase', quantity: 50 })
  await assert.rejects(call(admin, 'stock_move', { id: item.id, reason: 'usage', quantity: 60 }), /Not enough/)
  await call(admin, 'stock_move', { id: item.id, reason: 'usage', quantity: 35 })
  const [low] = await call(admin, 'inventory_list')
  assert.equal(low.low, true)
  assert.equal(low.quantity, 15)
  assert.equal((await call(admin, 'purchase_generate')).created, 1)
  assert.equal((await call(admin, 'purchase_generate')).created, 0)
  const [request] = await call(admin, 'purchase_list')
  assert.equal(request.quantity, 25)
  await assert.rejects(call(admin, 'purchase_update', { id: request.id, status: 'received' }), /next purchase/)
  await call(admin, 'purchase_update', { id: request.id, status: 'ordered' })
  await call(admin, 'purchase_update', { id: request.id, status: 'received', cost: 4000 })
  const [stocked] = await call(admin, 'inventory_list')
  assert.equal(stocked.quantity, 40)
  assert.equal(stocked.low, false)
})
