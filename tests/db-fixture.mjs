import { openDatabase, callHotel } from '../server/database.mjs'

export async function fixture(t) {
  const db = await openDatabase()
  t.after(() => db.close())
  const { rows } = await db.query("insert into auth.users(email,raw_user_meta_data) values ('guest@test.invalid','{\"name\":\"Guest\"}'),('other@test.invalid','{}'),('admin@test.invalid','{}') returning id")
  const [guest, other, admin] = rows.map(row => row.id)
  await db.query("update hotel.profiles set role='admin' where id=$1", [admin])
  return { db, guest, other, admin, call: (user, action, payload) => callHotel(db, user, action, payload) }
}