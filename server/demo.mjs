import { createHash, randomBytes, scryptSync, timingSafeEqual } from 'node:crypto'
import { readFile } from 'node:fs/promises'
import { isAbsolute, resolve } from 'node:path'
import { openDatabase, callHotel } from './database.mjs'

const key = token => createHash('sha256').update(token).digest('hex')

function passwordHash(password, salt = randomBytes(16).toString('hex')) {
  return salt + ':' + scryptSync(password, salt, 64).toString('hex')
}

async function readBody(req) {
  let input = ''
  for await (const chunk of req) {
    input += chunk.toString()
    if (input.length > 20000) throw new Error('Request is too large.')
  }
  return input ? JSON.parse(input) : {}
}

export function demoApi() {
  let database
  function mount(server) {
    server.httpServer?.once('close', () => { void database?.then(db => db.close()).catch(console.error) })
    server.middlewares.use('/__redmere', async (req, res) => {
      res.setHeader('Content-Type', 'application/json')
      res.setHeader('Cache-Control', 'no-store')
      const reply = (value, status = 200) => {
        res.statusCode = status
        res.end(JSON.stringify(value))
      }
      try {
        const origin = req.headers.origin
        if (req.method !== 'POST' || (origin && new URL(origin).host !== req.headers.host)) return reply({ error: 'Invalid request.' }, 403)
        const data = await readBody(req)
        const storage = process.env.REDMERE_DEMO_DATA || '.redmere/db'
        database ??= openDatabase(storage === ':memory:' ? undefined : (isAbsolute(storage) ? storage : resolve(storage))).then(async db => {
          const email = 'staff@nestora.test'
          await db.query("insert into auth.users(email,password_hash,raw_user_meta_data) values ($1,$2,'{\"name\":\"Nestora Manager\"}') on conflict do nothing", [email, passwordHash('RedmereDemo99!')])
          await db.query("update hotel.profiles set role='admin' where email=$1", [email])
          await db.transaction(async tx => { // sample data: hotels, staff, guests, stays and finances, loaded once
            if ((await tx.query("select 1 from public.demo_migrations where name='demo-seed-v10'")).rows.length) return
            await tx.exec(await readFile(new URL('./demo-seed.sql', import.meta.url), 'utf8'))
            await tx.query("insert into public.demo_migrations values ('demo-seed-v10')")
          })
          return db
        }).catch(error => { database = undefined; throw error })
        const db = await database
        const token = req.headers.authorization?.replace(/^Bearer /, '')
        const user = token && (await db.query('select user_id from auth.demo_sessions where id=$1 and expires_at > now()', [key(token)])).rows[0]?.user_id
        const request = new URL(req.url, 'http://localhost').pathname
        if (request === '/rpc') return reply({ data: await callHotel(db, user, data.action, data.payload) })
        if (request === '/logout') {
          if (token) await db.query('delete from auth.demo_sessions where id=$1', [key(token)])
          return reply({ data: null })
        }
        if (request === '/password') {
          if (!user) return reply({ error: 'Please sign in first.' }, 401)
          if (typeof data.password !== 'string' || data.password.length < 8 || data.password.length > 128) return reply({ error: 'Use a password of 8–128 characters.' }, 400)
          await db.query('update auth.users set password_hash=$1 where id=$2', [passwordHash(data.password), user])
          await db.query('delete from auth.demo_sessions where user_id=$1 and id<>$2', [user, key(token)])
          return reply({ data: null })
        }
        if (!['/register','/login'].includes(request)) return reply({ error: 'Unknown operation.' }, 404)
        const email = String(data.email || '').trim().toLowerCase()
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254 ||
          typeof data.password !== 'string' || data.password.length < 8 || data.password.length > 128) {
          return reply({ error: 'Enter a valid email and a password of 8–128 characters.' }, 400)
        }
        let id
        if (request === '/register') {
          const inserted = await db.query('insert into auth.users(email,password_hash,raw_user_meta_data) values ($1,$2,$3) on conflict do nothing returning id', [email, passwordHash(data.password), JSON.stringify({name: String(data.name || '').slice(0,100)})])
          if (!inserted.rows.length) return reply({ error: 'An account already exists for this email.' }, 409)
          id = inserted.rows[0].id
        } else {
          const account = (await db.query('select id,password_hash from auth.users where email=$1', [email])).rows[0]
          const [salt, saved] = (account?.password_hash || ':').split(':')
          const supplied = passwordHash(data.password, salt).split(':')[1]
          if (!saved || !timingSafeEqual(Buffer.from(saved, 'hex'), Buffer.from(supplied, 'hex'))) return reply({ error: 'Email or password is incorrect.' }, 401)
          id = account.id
        }
        const session = randomBytes(32).toString('hex')
        await db.query('insert into auth.demo_sessions(id,user_id) values ($1,$2)', [key(session), id])
        return reply({ data: { token: session } })
      } catch (error) {
        if (!error.code || !/^[0-9A-Z]{5}$/.test(error.code)) console.error(error)
        return reply({ error: error.code === '42501' || error.code === 'P0001' ? error.message :
          error.code === '23503' ? 'This record is in use or a related record is missing.' :
          error.code === '23505' ? 'A record with these details already exists.' :
          error.code === '23514' || error.code === '22P02' ? 'Check the entered values.' :
          'The operation could not be completed.' }, 400)
      }
    })
  }
  return {
    name: 'redmere-local-postgres',
    configureServer: mount,
  }
}