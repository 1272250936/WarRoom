// A throwaway Postgres in this process, dressed like Supabase, running the real migrations.
import { PGlite } from '@electric-sql/pglite';
import fs from 'node:fs';
const MIG = new URL('../../supabase/migrations/', import.meta.url);
export async function openDb(dir) {
  const db = new PGlite(dir);
  const { rows } = await db.query("select to_regclass('public.profiles') r");
  if (rows[0].r) return db;
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    grant usage on schema public to anon, authenticated, service_role;
    alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
    alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
    create schema auth; grant usage on schema auth to anon, authenticated, service_role;
    create table auth.users (id uuid primary key default gen_random_uuid(), email text unique not null, pw text not null,
      meta jsonb not null default '{}', banned boolean not null default false, created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.uid', true), '')::uuid $$;
    create schema storage; grant usage on schema storage to authenticated, service_role;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (bucket_id text, name text, mime text, body bytea, primary key (bucket_id, name));
    alter table storage.objects enable row level security;
    grant select, insert, update, delete on storage.objects to authenticated, service_role;
    grant select on storage.buckets to authenticated, service_role;`);
  for (const f of fs.readdirSync(MIG).sort()) await db.exec(fs.readFileSync(new URL(f, MIG), 'utf8'));
  return db;
}
/** Runs one statement as a logged-in person, exactly under their row level security. */
export const as = (db, uid, sql, params = [], role = 'authenticated') => db.transaction(async tx => {
  await tx.query("select set_config('request.uid', $1, true)", [uid ?? '']);
  await tx.exec('set local role ' + role);
  return tx.query(sql, params);
});
