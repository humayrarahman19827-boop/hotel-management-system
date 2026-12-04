import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture } from './db-fixture.mjs'

test('customers can view active restaurants and updated menu prices', async t => {
  const {call,guest,admin} = await fixture(t)
  const [restaurant] = await call(null,'dining_menu',{branch_id:'dhaka'})
  assert.equal(restaurant.items.length,3)
  const item = restaurant.items[0]
  const payload = {resource:'menu_items',operation:'save',id:item.id,data:{price:200}}
  await assert.rejects(call(guest,'catalog',payload),/permission/)
  await call(admin,'catalog',payload)
  assert.equal((await call(null,'dining_menu',{branch_id:'dhaka'}))[0].items[0].price,200)
  await call(admin,'catalog',{resource:'restaurants',operation:'remove',id:restaurant.id})
  assert.deepEqual(await call(null,'dining_menu',{branch_id:'dhaka'}),[])
})