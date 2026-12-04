import { PGlite } from '@electric-sql/pglite'
import { mkdir, readdir, readFile } from 'node:fs/promises'

const migrationDirectory = new URL('../supabase/migrations/', import.meta.url)

export async function openDatabase(directory) {
  if (directory) await mkdir(directory, { recursive: true })
  const db = await PGlite.create(directory ? { dataDir: directory } : {})
  try {
    await db.exec(`
      create schema if not exists auth;
      create table if not exists auth.users (
        id uuid primary key default gen_random_uuid(),
        email text unique not null,
        raw_user_meta_data jsonb not null default '{}',
        password_hash text
      );
      create table if not exists auth.demo_sessions (
        id text primary key,
        user_id uuid not null references auth.users(id) on delete cascade,
        expires_at timestamptz default now() + interval '1 day'
      );
      create or replace function auth.uid() returns uuid language sql stable as $$
        select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
      $$;
      do $$ begin
        if not exists(select 1 from pg_roles where rolname = 'anon') then create role anon; end if;
        if not exists(select 1 from pg_roles where rolname = 'authenticated') then create role authenticated; end if;
        if not exists(select 1 from pg_roles where rolname = 'service_role') then create role service_role; end if;
      end $$;
      create table if not exists public.demo_migrations(name text primary key);
    `)
    const migrations = (await readdir(migrationDirectory)).filter(name => name.endsWith('.sql')).sort()
    for (const name of migrations) {
      const sql = await readFile(new URL(name, migrationDirectory), 'utf8')
      await db.transaction(async tx => {
        if ((await tx.query('select 1 from public.demo_migrations where name=$1', [name])).rows.length) return
        await tx.exec(sql)
        await tx.query('insert into public.demo_migrations values ($1)', [name])
      })
    }
    return db
  } catch (error) {
    await db.close()
    throw error
  }
}

export function callHotel(db, user, action, payload = {}) {
  return db.transaction(async tx => {
    await tx.query("select set_config('request.jwt.claim.sub',$1,true)", [user || ''])
    await tx.exec(user ? 'set local role authenticated' : 'set local role anon')
    const { rows } = await tx.query('select public.hotel_api($1,$2::jsonb) as result', [action, JSON.stringify(payload)])
    return rows[0].result
  })
}