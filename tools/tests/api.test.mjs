// Every role against the server's own API, not the app. Uses the local stand-in (npm run server).
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import http from 'node:http';
const PORT = 54421, U = `http://127.0.0.1:${PORT}`, T = {};
let srv, asked, answer = { status: 200, body: {} };
// Stands in for Groq, so the tests need no key and no internet.
const groq = http.createServer(async (q, r) => { let b = ''; for await (const c of q) b += c; asked = JSON.parse(b); r.writeHead(answer.status); r.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(answer.body) } }] })); });
const call = async (who, method, path, body, headers = {}) => {
  const r = await fetch(U + path, { method, headers: { ...(T[who] ? { authorization: 'Bearer ' + T[who] } : {}), 'content-type': 'application/json', prefer: 'return=representation', ...headers }, body: body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body) });
  const t = await r.text(); let d; try { d = JSON.parse(t); } catch { d = t; } return { s: r.status, d };
};
const login = (username, password) => call(null, 'POST', '/auth/v1/token?grant_type=password', { email: username + '@warroom.invalid', password });
before(async () => {
  await new Promise(ok => groq.listen(0, '127.0.0.1', ok));
  srv = spawn(process.execPath, ['local/server.mjs'], { env: { ...process.env, PORT, GROQ_API_KEY: 'test', GROQ_URL: `http://127.0.0.1:${groq.address().port}` }, stdio: ['ignore', 'pipe', 'inherit'] });
  await new Promise((ok, no) => { srv.stdout.on('data', d => String(d).includes('Ready') && ok()); srv.on('exit', () => no(new Error('server stopped'))); });
  for (const r of ['super', 'admin', 'sponsor', 'pr', 'member']) T[r] = (await login(r === 'pr' ? 'prteam' : r, 'warroom-test')).d.access_token;
}, { timeout: 120000 });
after(() => { srv.kill('SIGTERM'); groq.close(); });

test('what each role can read', async () => {
  const n = async (who, t) => (r => Array.isArray(r.d) ? r.d.length : r.s)(await call(who, 'GET', `/rest/v1/${t}?select=*`));
  const want = { //         permissions transactions sponsors pr_items documents profiles
    super: [4, 3, 2, 2, 0, 5], admin: [4, 3, 2, 2, 0, 5], sponsor: [0, 0, 2, 2, 0, 1], pr: [0, 0, 0, 2, 0, 1], member: [4, 0, 0, 0, 0, 1], nobody: [403, 403, 403, 403, 403, 403] };
  for (const [who, w] of Object.entries(want)) assert.deepEqual(await Promise.all(['permissions', 'transactions', 'sponsors', 'pr_items', 'documents', 'profiles'].map(t => n(who, t))), w, who);
  assert.deepEqual(Object.keys((await call('pr', 'POST', '/rest/v1/rpc/sponsor_names', {})).d[0]).sort(), ['id', 'name']);
  assert.equal((await call(null, 'POST', '/auth/v1/signup', { email: 'x@x.example', password: 'password1' })).s, 422);
});
test('PR work: sponsor team cannot finish it, PR team can', async () => {
  const p = '/rest/v1/pr_items?name=eq.Banners';
  assert.equal((await call('sponsor', 'PATCH', p, { status: 'done' })).d.message, 'Only the PR team and admins can update this');
  assert.equal((await call('pr', 'PATCH', p, { details: 'x' })).d.message, 'The PR team can change only the status, the link and who does it');
  assert.equal((await call('pr', 'PATCH', p, { status: 'done', post_link: 'https://a.example/1' })).d[0].status, 'done');
  assert.equal((await call('admin', 'DELETE', '/rest/v1/transactions?type=eq.in')).s, 403);
});
test('files are private', async () => {
  const jpg = { 'content-type': 'image/jpeg' }, f = new Uint8Array([255, 216, 255, 1]);
  assert.equal((await call('admin', 'POST', '/storage/v1/object/signed-copies/a.jpg', f, jpg)).s, 200);
  assert.equal((await call('admin', 'POST', '/storage/v1/object/bills/b.jpg', f, jpg)).s, 200);
  assert.equal((await call('admin', 'POST', '/storage/v1/object/bills/c.exe', f, { 'content-type': 'application/x-msdownload' })).s, 400);
  assert.equal((await call('member', 'POST', '/storage/v1/object/bills/d.jpg', f, jpg)).s, 403);
  for (const [who, file, s] of [['member', 'signed-copies/a.jpg', 200], ['member', 'bills/b.jpg', 400], ['pr', 'signed-copies/a.jpg', 400], ['sponsor', 'bills/b.jpg', 400], ['nobody', 'bills/b.jpg', 400]])
    assert.equal((await call(who, 'POST', '/storage/v1/object/sign/' + file, { expiresIn: 600 })).s === 200, s === 200, who + ' ' + file);
  const link = (await call('admin', 'POST', '/storage/v1/object/sign/bills/b.jpg', { expiresIn: 600 })).d.signedURL;
  assert.equal((await fetch(U + '/storage/v1' + link)).status, 200);
  assert.equal((await fetch(U + '/storage/v1' + link.slice(0, -3) + 'xxx')).status, 400);
});
test('a deleted permission takes its signed copies with it', async () => {
  const f = new Uint8Array([255, 216, 255, 1]), up = p => call('admin', 'POST', '/storage/v1/object/signed-copies/' + p, f, { 'content-type': 'image/jpeg' }), list = async who => (await call(who, 'POST', '/storage/v1/object/list/signed-copies', { prefix: 'perm1' })).d.map(x => x.name);
  await up('perm1/1.jpg'); await up('perm1/2.jpg'); await up('perm10/1.jpg');
  assert.deepEqual(await list('admin'), ['1.jpg', '2.jpg']);
  assert.deepEqual((await call('member', 'DELETE', '/storage/v1/object/signed-copies', { prefixes: ['perm1/1.jpg'] })).d, []);
  assert.deepEqual((await call('admin', 'DELETE', '/storage/v1/object/signed-copies', { prefixes: ['perm1/1.jpg'] })).d, []);
  assert.equal((await call('super', 'DELETE', '/storage/v1/object/signed-copies', { prefixes: ['perm1/1.jpg', 'perm1/2.jpg'] })).d.length, 2);
  assert.deepEqual(await list('admin'), []);
  assert.equal((await call('admin', 'POST', '/storage/v1/object/sign/signed-copies/perm10/1.jpg', { expiresIn: 60 })).s, 200);
});
test('people: only the super admin, and never the super admin', async () => {
  const f = (who, b) => call(who, 'POST', '/functions/v1/manage-users', b), neu = { action: 'create', name: 'New Person', username: 'new.person', password: 'first-pass', role: 'member' };
  for (const who of ['admin', 'sponsor', 'pr', 'member']) assert.equal((await f(who, neu)).s, 403, who);
  assert.equal((await f('nobody', neu)).s, 401);
  assert.equal((await f('super', { ...neu, role: 'super' })).s, 400);
  assert.equal((await f('super', { ...neu, password: 'short' })).s, 400);
  for (const username of ['ab', 'Has Space', 'a@b.example', undefined]) assert.equal((await f('super', { ...neu, username })).s, 400, username);
  const { s, d } = await f('super', neu); assert.equal(s, 200, JSON.stringify(d));
  assert.equal((await f('super', neu)).d.error, 'Someone already uses this username');
  const first = await login(neu.username, neu.password); assert.equal(first.d.user.user_metadata.choose_password, true);
  T.neu = first.d.access_token;
  assert.equal((await call('neu', 'PUT', '/auth/v1/user', { password: 'second-pass', data: { choose_password: false } })).d.user_metadata.choose_password, false);
  assert.equal((await login(neu.username, neu.password)).s, 400);
  assert.equal((await f('super', { action: 'remove', id: d.id })).s, 200);
  assert.equal((await login(neu.username, 'second-pass')).d.msg, 'User is banned');
  assert.deepEqual((await call('neu', 'GET', '/rest/v1/permissions?select=*')).d, []);
  assert.equal((await f('super', { action: 'restore', id: d.id })).s, 200);
  assert.equal((await login(neu.username, 'second-pass')).s, 200);
  assert.equal((await f('super', { action: 'remove', id: '00000000-0000-4000-8000-000000000001' })).s, 403);
  // Deleting takes the login. What they added stays.
  assert.equal((await f('super', { action: 'update', id: d.id, role: 'admin' })).s, 200);
  T.neu = (await login(neu.username, 'second-pass')).d.access_token;
  const ev = (await call('admin', 'GET', '/rest/v1/events?select=*')).d[0].id, money = (await call('neu', 'POST', '/rest/v1/transactions', { event_id: ev, type: 'in', amount: 7, note: 'kept' })).d[0], perm = (await call('neu', 'POST', '/rest/v1/permissions', { event_ids: [ev], title: 'kept', authority: 'a', due: '2027-01-01', owner_id: d.id })).d[0];
  assert.equal(money.created_by, d.id);
  for (const who of ['admin', 'sponsor', 'pr', 'member', 'neu']) assert.equal((await f(who, { action: 'delete', id: d.id })).s, 403, who);
  assert.equal((await f('super', { action: 'delete', id: '00000000-0000-4000-8000-000000000001' })).s, 403);
  assert.equal((await f('super', { action: 'delete', id: d.id })).s, 200);
  assert.equal((await f('super', { action: 'delete', id: d.id })).s, 404);
  assert.equal((await login(neu.username, 'second-pass')).s, 400);
  assert.deepEqual((await call('neu', 'GET', '/rest/v1/permissions?select=*')).d, []);
  const row = async (t, id) => (await call('admin', 'GET', `/rest/v1/${t}?select=*&id=eq.${id}`)).d[0];
  assert.deepEqual([(await row('transactions', money.id)).created_by, +(await row('transactions', money.id)).amount, (await row('permissions', perm.id)).owner_id], [null, 7, null]);
  assert.equal((await f('super', neu)).s, 200, 'the username is free again');
});
test('online writing: admins only, sends names but never contacts or money', async () => {
  const f = (who, b) => call(who, 'POST', '/functions/v1/write-document', b), sponsors = (await call('admin', 'GET', '/rest/v1/sponsors?select=*')).d, perm = (await call('admin', 'GET', '/rest/v1/permissions?select=*')).d[0];
  const b = { kind: 'letter', said: 'we need the ground', permission_id: perm.id, sponsor_id: sponsors[0].id };
  for (const who of ['sponsor', 'pr', 'member']) assert.equal((await f(who, b)).s, 403, who);
  assert.equal((await f('nobody', b)).s, 401);
  assert.equal(asked, undefined);
  answer = { status: 200, body: { subject: 'x', to: 'y', paras: ['z'], annexure: { title: '', cols: [], rows: [] } } };
  const { s, d } = await f('admin', b); assert.equal(s, 200, JSON.stringify(d)); assert.deepEqual(d.paras, ['z']);
  const sent = JSON.stringify(asked);
  assert.ok(sent.includes(perm.title) && sent.includes(sponsors[0].name));
  let checked = 0;
  for (const x of sponsors) for (const k of ['contact', 'phone', 'email', 'notes']) if (x[k]) { checked++; assert.ok(!sent.includes(x[k]), k); }
  assert.ok(checked > 0);
  for (const [bad, status] of [[{ ...b, kind: 'poem' }, 400], [{ ...b, kind: 'constructor' }, 400], [{ ...b, said: ' ' }, 400], [{ ...b, said: 'a'.repeat(7000) }, 400]]) assert.equal((await f('admin', bad)).s, status);
  // The sponsorship team: MOUs and proposals, and nothing about a permission.
  answer = { status: 200, body: { ours: [], theirs: [], packages: [] } };
  for (const kind of ['mou', 'proposal']) { assert.equal((await f('sponsor', { ...b, kind })).s, 200, kind); assert.ok(!JSON.stringify(asked).includes(perm.title)); }
  for (const kind of ['letter', 'email']) assert.equal((await f('sponsor', { ...b, kind })).s, 403, kind);
  for (const who of ['pr', 'member']) assert.equal((await f(who, { ...b, kind: 'mou' })).s, 403, who);
  // Chosen deliverables are passed on, and an MOU then takes the promises from them.
  answer = { status: 200, body: { ours: [], theirs: [] } };
  assert.equal((await f('admin', { ...b, kind: 'mou', chosen: ['2 x Instagram story', 5] })).s, 200);
  assert.ok(asked.messages[1].content.includes('2 x Instagram story') && !asked.messages[1].content.includes('already promised'));
  await f('admin', { ...b, kind: 'mou' }); assert.ok(asked.messages[1].content.includes('already promised'));
  answer = { status: 200, body: { edits: [] } };
  assert.deepEqual((await f('admin', { kind: 'mou', said: 'make it warmer', lines: [{ n: 0, t: 'p', x: 'Hello' }] })).d, { edits: [] });
  answer = { status: 429, body: {} };
  assert.deepEqual([(await f('super', b)).s, (await f('super', b)).d.code], [503, 'ai_limit']);
  answer = { status: 200, body: { nonsense: 1 } };
  assert.equal((await f('admin', b)).d.code, 'ai_failed');
});
test('marathon: from creating the logins to the last answer', async () => {
  const f = b => call('super', 'POST', '/functions/v1/manage-users', b), rpc = (who, n, b) => call(who, 'POST', '/rest/v1/rpc/' + n, b), rows = async who => (await call(who, 'GET', '/rest/v1/marathon_contacts?select=*&order=id.asc&offset=0&limit=1000')).d;
  const id = {};
  for (const [who, role] of [['lead', 'marathon_admin'], ['caller', 'marathon']]) {
    const r = await f({ action: 'create', name: who, username: who, password: 'first-pass', role }); assert.equal(r.s, 200, JSON.stringify(r.d));
    id[who] = r.d.id; T[who] = (await login(who, 'first-pass')).d.access_token;
  }
  const contacts = Array.from({ length: 120 }, (_, i) => ({ name: 'P' + i, phone: '+91' + (9800000000 + i) }));
  assert.equal((await rpc('lead', 'add_marathon_contacts', { contacts })).d, 120);
  assert.equal((await rpc('caller', 'add_marathon_contacts', { contacts })).d.message, 'Only the marathon admin can do this');
  assert.equal((await rpc('lead', 'give_marathon_contacts', { person: id.caller, amount: 100 })).d, 100);
  const mine = await rows('caller'); assert.equal(mine.length, 100); assert.equal((await rows('lead')).length, 120);
  assert.ok((await rpc('caller', 'marathon_result', { contact: mine[0].id, answer: 'registered' })).s < 300);
  assert.equal((await rows('lead')).find(r => r.id === mine[0].id).result, 'registered');
  for (const who of ['admin', 'sponsor', 'pr', 'member']) assert.deepEqual(await rows(who), [], who);
  assert.equal((await rows('nobody')).length, undefined);
  for (const who of ['lead', 'caller']) { assert.equal((await call(who, 'POST', '/functions/v1/manage-users', { action: 'delete', id: id.caller })).s, 403); assert.deepEqual((await call(who, 'GET', '/rest/v1/sponsors?select=*')).d, []); }
  assert.equal((await rpc('lead', 'take_back_marathon_contacts', { person: id.caller })).d, 99);
  assert.equal((await f({ action: 'delete', id: id.caller })).s, 200);
  assert.equal((await rows('lead')).filter(r => r.result === 'registered').length, 1);
  assert.equal((await rpc('lead', 'delete_marathon_contacts', {})).d, 119);
  assert.ok((await rpc('pr', 'delete_marathon_list', {})).s >= 400); assert.ok((await rpc('nobody', 'delete_marathon_list', {})).s >= 400);
  assert.equal((await rpc('lead', 'delete_marathon_list', {})).d, 1); assert.deepEqual(await rows('lead'), []);
});
test('meetings and to-dos: private through the API, and nothing without a login', async () => {
  const add = async (who, t, b) => call(who, 'POST', '/rest/v1/' + t, b), see = async (who, t) => (await call(who, 'GET', `/rest/v1/${t}?select=*&order=id.asc&offset=0&limit=1000`)).d;
  assert.ok((await add('member', 'todos', { title: 'Private' })).s < 300); assert.ok((await add('member', 'meetings', { title: 'Private', points: 'a' })).s < 300);
  for (const t of ['todos', 'meetings']) {
    assert.equal((await see('member', t)).length, 1, t);
    for (const who of ['super', 'admin', 'sponsor', 'pr']) assert.deepEqual(await see(who, t), [], who);
    assert.equal((await see('nobody', t)).length, undefined);
    assert.ok((await add('nobody', t, { title: 'x' })).s >= 400);
  }
});
