// Checks every role against the real Supabase project, through its API and not the app.
// Makes five test accounts and a few marked records, and removes them all at the end.
// Run before real people use the project:  node live-check.mjs PROJECT_REF   (needs `supabase login`)
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const ref = process.argv[2]; if (!/^[a-z]{20}$/.test(ref ?? '')) throw new Error('Give the project ref');
const ROOT = new URL('..', import.meta.url), U = `https://${ref}.supabase.co`, tag = 'zz-check-' + crypto.randomBytes(4).toString('hex');
const cli = a => execFileSync('npx', ['--yes', 'supabase', ...a], { cwd: ROOT, shell: true, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const sql = q => { const f = path.join(os.tmpdir(), tag + '.sql'); fs.writeFileSync(f, q); try { return JSON.parse(cli(['db', 'query', `--remote=${ref}`, '--yes', '--file', `"${f}"`])).rows ?? []; } finally { fs.unlinkSync(f); } };
const keys = JSON.parse(cli(['projects', 'api-keys', `--remote=${ref}`, '--reveal'])).keys; // never printed
const SECRET = keys.find(k => k.type === 'secret').api_key, PUBLIC = keys.find(k => k.type === 'publishable').api_key;
const T = {}, ID = {}, password = crypto.randomBytes(12).toString('base64url'), user = r => `${tag}-${r}`, mail = r => user(r) + '@warroom.invalid';
const req = async (key, token, method, p, body, headers = {}) => {
  const r = await fetch(U + p, { method, headers: { apikey: key, ...(token ? { authorization: 'Bearer ' + token } : {}), 'content-type': 'application/json', prefer: 'return=representation', ...headers }, body: body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body) });
  const t = await r.text(); let d; try { d = JSON.parse(t); } catch { d = t; } return { s: r.status, d };
};
const call = (who, ...a) => req(PUBLIC, T[who], ...a), root = (...a) => req(SECRET, null, ...a);
const login = (email, pw) => call(null, 'POST', '/auth/v1/token?grant_type=password', { email, password: pw });
let bad = 0;
const check = async (name, f) => { try { await f(); console.log('ok   ' + name); } catch (e) { bad++; console.log('FAIL ' + name + ': ' + String(e.message).split('\n').slice(0, 6).join(' ')); } };
const jpg = new Uint8Array([255, 216, 255, 1]), image = { 'content-type': 'image/jpeg' };
let started = false;
try {
  assert.equal(sql('select count(*)::int n from public.profiles')[0].n, 0, 'This project already has people. Not running.');
  started = true;
  for (const r of ['super', 'admin', 'sponsor', 'pr', 'member']) { const x = await root('POST', '/auth/v1/admin/users', { email: mail(r), password, email_confirm: true }); assert.equal(x.s, 200, 'test account ' + x.s); ID[r] = x.d.id; }
  const sp = crypto.randomUUID();
  sql(`insert into public.profiles (id,name,username,role) values ${Object.entries(ID).map(([r, i]) => `('${i}','${tag}','${user(r)}','${r}')`).join(',')};
insert into public.permissions (event_ids,title,authority,status,due) select array[id],'${tag}','x','toget',current_date from public.events limit 1;
insert into public.transactions (event_id,type,amount,note,date) select id,'in',100,'${tag}',current_date from public.events limit 1;
insert into public.sponsors (id,name,status,contact,email,phone,year) values ('${sp}','${tag}','confirmed','Secret Contact','secret@example.com','000',2027);
insert into public.pr_items (sponsor_id,name,type,status,due) values ('${sp}','${tag}','Reel','todo',current_date);`);
  for (const r in ID) { const x = await login(mail(r), password); assert.equal(x.s, 200, r); T[r] = x.d.access_token; }

  const tables = ['permissions', 'transactions', 'sponsors', 'pr_items', 'documents'];
  await check('what each role can read', async () => {
    const want = { super: [1, 1, 1, 1, 0], admin: [1, 1, 1, 1, 0], sponsor: [0, 0, 1, 1, 0], pr: [0, 0, 0, 1, 0], member: [1, 0, 0, 0, 0] };
    for (const [who, w] of Object.entries(want)) assert.deepEqual(await Promise.all(tables.map(async t => (await call(who, 'GET', `/rest/v1/${t}?select=*`)).d.length)), w, who);
    for (const t of [...tables, 'profiles', 'events', 'signers']) { const x = await call('nobody', 'GET', `/rest/v1/${t}?select=*`); assert.ok(x.s >= 400 || x.d.length === 0, 'logged out: ' + t); }
  });
  await check('only admins read other people', async () => { for (const [w, n] of [['admin', 5], ['member', 1], ['pr', 1], ['sponsor', 1]]) assert.equal((await call(w, 'GET', '/rest/v1/profiles?select=*')).d.length, n, w); });
  await check('PR team gets brand names only', async () => { const x = await call('pr', 'POST', '/rest/v1/rpc/sponsor_names', {}); assert.deepEqual(Object.keys(x.d[0]).sort(), ['id', 'name']); assert.ok(!JSON.stringify(x.d).includes('Secret')); });
  await check('public sign-up is off', async () => assert.equal((await call(null, 'POST', '/auth/v1/signup', { email: `${tag}-x@example.com`, password: 'password1' })).s, 422));
  const p = `/rest/v1/pr_items?name=eq.${tag}`;
  await check('sponsor team cannot finish PR work, PR team can', async () => {
    assert.ok((await call('sponsor', 'PATCH', p, { status: 'done' })).s >= 400);
    assert.ok((await call('pr', 'PATCH', p, { details: 'x' })).s >= 400);
    assert.equal((await call('pr', 'PATCH', p, { status: 'done' })).d[0].status, 'done');
  });
  await check('nobody deletes finance, nobody raises their own role', async () => {
    assert.ok((await call('super', 'DELETE', `/rest/v1/transactions?note=eq.${tag}`)).s >= 400);
    for (const w of ['member', 'admin']) { await call(w, 'PATCH', `/rest/v1/profiles?id=eq.${ID[w]}`, { role: 'admin', name: 'changed' }); }
    const now = (await call('super', 'GET', '/rest/v1/profiles?select=id,role,name')).d; assert.equal(now.find(x => x.id === ID.member).role, 'member'); assert.ok(now.every(x => x.name === tag));
  });
  await check('files are private', async () => {
    for (const b of ['signed-copies', 'bills']) assert.equal((await call('admin', 'POST', `/storage/v1/object/${b}/${tag}.jpg`, jpg, image)).s, 200, b);
    assert.ok((await call('member', 'POST', `/storage/v1/object/bills/${tag}2.jpg`, jpg, image)).s >= 400);
    for (const [who, b, ok] of [['member', 'signed-copies', true], ['member', 'bills', false], ['pr', 'signed-copies', false], ['sponsor', 'bills', false], ['nobody', 'signed-copies', false]]) assert.equal((await call(who, 'POST', `/storage/v1/object/sign/${b}/${tag}.jpg`, { expiresIn: 60 })).s === 200, ok, who + ' ' + b);
    const l = (await call('admin', 'POST', `/storage/v1/object/sign/bills/${tag}.jpg`, { expiresIn: 60 })).d.signedURL;
    assert.equal((await fetch(U + '/storage/v1' + l)).status, 200); assert.ok((await fetch(`${U}/storage/v1/object/public/bills/${tag}.jpg`)).status >= 400);
  });
  await check('only the super admin manages people', async () => {
    const f = (w, b) => call(w, 'POST', '/functions/v1/manage-users', b), neu = { action: 'create', name: tag, username: user('new'), password: 'first-pass-1', role: 'member' };
    for (const w of ['admin', 'sponsor', 'pr', 'member']) assert.equal((await f(w, neu)).s, 403, w);
    assert.equal((await f('nobody', neu)).s, 401);
    const x = await f('super', neu); assert.equal(x.s, 200, JSON.stringify(x.d)); ID.new = x.d.id;
    assert.equal((await login(mail('new'), neu.password)).s, 200);
    assert.equal((await f('super', { action: 'remove', id: ID.new })).s, 200); assert.equal((await login(mail('new'), neu.password)).s, 400);
    assert.equal((await f('super', { action: 'remove', id: ID.super })).s, 403);
  });
  await check('writing: admins only', async () => {
    const f = w => call(w, 'POST', '/functions/v1/write-document', { kind: 'letter', said: 'we need the main ground on 5 February 2027 for stage setup' });
    for (const w of ['sponsor', 'pr', 'member']) assert.equal((await f(w)).s, 403, w);
    const x = await f('admin'); assert.ok(x.s === 200 || x.d.code === 'ai_off', JSON.stringify(x)); console.log('     online writing is ' + (x.s === 200 ? 'on' : 'off, no key yet'));
  });
} catch (e) { bad++; console.log('STOPPED ' + e.message.split('\n')[0], /"message":"[^"]*/.exec(String(e.stdout) + e.stderr)?.[0] ?? ''); } finally {
  if (started) {
    await root('DELETE', '/storage/v1/object/bills', { prefixes: [`${tag}.jpg`, `${tag}2.jpg`] }); await root('DELETE', '/storage/v1/object/signed-copies', { prefixes: [`${tag}.jpg`] });
    sql(`delete from public.pr_items where name='${tag}'; delete from public.transactions where note='${tag}'; delete from public.permissions where title='${tag}'; delete from public.sponsors where name='${tag}'; delete from public.profiles where username like '${tag}-%';`);
    const l = (await root('GET', '/auth/v1/admin/users?per_page=200')).d.users ?? [];
    for (const u of l) if (u.email.startsWith(tag + '-')) await root('DELETE', '/auth/v1/admin/users/' + u.id);
    const left = sql(`select (select count(*) from auth.users)::int users,(select count(*) from public.profiles)::int people,(select count(*) from public.permissions)::int permissions,(select count(*) from public.transactions)::int money,(select count(*) from public.sponsors)::int sponsors,(select count(*) from public.pr_items)::int pr,(select count(*) from storage.objects)::int files,(select count(*) from public.events)::int events,(select count(*) from public.signers)::int signers,(select count(*) from public.deliverables)::int deliverables`)[0];
    console.log('left on the server:', JSON.stringify(left));
  }
}
console.log(bad ? `${bad} problem(s)` : 'All checks passed'); process.exitCode = bad ? 1 : 0;
