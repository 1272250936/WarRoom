import { test, before } from 'node:test'; import assert from 'node:assert/strict';
import { openDb, as } from '../local/db.mjs';
let db, U = {}, ev, sp, pr;
const denied = (p, re = /permission denied|row-level security|Only|can change only|starts as|Choose someone|not with you/) => assert.rejects(p, re);
before(async () => {
  db = await openDb();
  for (const role of ['super', 'admin', 'sponsor', 'pr', 'member', 'marathon_admin', 'marathon', 'marathon2', 'off']) {
    const { rows: [u] } = await db.query('insert into auth.users(email,pw) values($1,$2) returning id', [role + '@x.test', '-']);
    U[role] = u.id;
    await db.query('insert into profiles(id,name,username,role,active) values($1,$2,$3,$4,$5)', [u.id, role, role + '-user', { off: 'admin', marathon2: 'marathon' }[role] ?? role, role != 'off']);
  }
  ev = (await db.query("select id from events where name like 'Run%'")).rows[0].id;
  sp = (await as(db, U.sponsor, "insert into sponsors(name,year,phone,email,notes) values('Brand',2027,'99','a@b.c','secret') returning id")).rows[0].id;
  pr = (await as(db, U.sponsor, "insert into pr_items(sponsor_id,name,type,due,owner_id) values($1,'Reel','Reel',((now() at time zone 'Asia/Kolkata')::date+1),$2) returning id", [sp, U.pr])).rows[0].id;
  await as(db, U.admin, "insert into transactions(event_id,type,amount,note) values($1,'in',500,'fee'),($1,'out',120,'pens')", [ev]);
});
test('starting data', async () => {
  const n = async t => (await db.query('select count(*)::int n from ' + t)).rows[0].n;
  assert.deepEqual([await n('events'), await n('signers'), await n('deliverables')], [4, 4, 31]);
});
test('sponsor team cannot mark PR work done or add a link', async () => {
  await denied(as(db, U.sponsor, "update pr_items set status='done' where id=$1", [pr]));
  await denied(as(db, U.sponsor, "update pr_items set post_link='https://x.y' where id=$1", [pr]));
  await denied(as(db, U.sponsor, "insert into pr_items(sponsor_id,name,type,due,status) values($1,'x','Reel',now(),'done')", [sp]));
  await as(db, U.sponsor, "update pr_items set details='tag them' where id=$1", [pr]);
});
test('PR team changes only status and link, and never sees contacts', async () => {
  await as(db, U.pr, "update pr_items set status='doing' where id=$1", [pr]);
  await denied(as(db, U.pr, "update pr_items set due=now() where id=$1", [pr]));
  assert.equal((await as(db, U.pr, 'select * from sponsors')).rows.length, 0);
  assert.deepEqual(Object.keys((await as(db, U.pr, 'select * from sponsor_names()')).rows[0]).sort(), ['id', 'name']);
});
test('PR team chooses who does the work, from the PR team and admins only', async () => {
  const to = id => as(db, U.pr, 'update pr_items set owner_id=$2 where id=$1 returning owner_id', [pr, id]);
  assert.equal((await to(U.admin)).rows[0].owner_id, U.admin);
  assert.equal((await to(null)).rows[0].owner_id, null);
  for (const who of ['member', 'sponsor', 'off']) await denied(to(U[who]));
  assert.equal((await to(U.pr)).rows[0].owner_id, U.pr);
  assert.equal((await as(db, U.member, 'update pr_items set owner_id=null where id=$1 returning id', [pr])).rows.length, 0);
});
test('member sees balances, not entries or budgets', async () => {
  assert.equal(+(await as(db, U.member, 'select * from event_balances()')).rows.find(r => r.id == ev).balance, 380);
  for (const t of ['transactions', 'events', 'sponsors', 'pr_items', 'documents', 'signers']) assert.equal((await as(db, U.member, 'select * from ' + t)).rows.length, 0, t);
  await denied(as(db, U.member, "insert into permissions(event_ids,title,authority,due) values(array[$1::uuid],'a','b',now())", [ev]));
});
test('nobody deletes records', async () => {
  for (const r of ['super', 'admin', 'sponsor', 'pr', 'member']) for (const t of ['transactions', 'events', 'sponsors', 'pr_items']) await denied(as(db, U[r], 'delete from ' + t));
});
test('only the super admin deletes permissions and signed copies, and the letter stays', async () => {
  const add = async status => (await db.query("insert into permissions(event_ids,title,authority,due,status) values(array[$1::uuid],'a','b',now(),$2) returning id", [ev, status])).rows[0].id;
  const del = async (who, id) => (await as(db, U[who], 'delete from permissions where id=$1 returning id', [id])).rows.length;
  const ids = {}; for (const s of ['toget', 'pending', 'approved', 'rejected']) ids[s] = await add(s);
  const doc = (await as(db, U.admin, "insert into documents(kind,title,permission_id) values('letter','L',$1) returning id", [ids.approved])).rows[0].id;
  for (const who of ['admin', 'sponsor', 'pr', 'member', 'off']) for (const id of Object.values(ids)) assert.equal(await del(who, id), 0, who);
  for (const id of Object.values(ids)) assert.equal(await del('super', id), 1);
  for (const b of ['signed-copies', 'bills']) await db.query("insert into storage.objects values($1,'del','image/jpeg','x')", [b]);
  const rm = async (who, b) => (await as(db, U[who], "delete from storage.objects where bucket_id=$1 and name='del' returning name", [b])).rows.length;
  assert.deepEqual([await rm('admin', 'signed-copies'), await rm('super', 'signed-copies'), await rm('admin', 'bills')], [0, 1, 1]);
  assert.equal((await db.query('select permission_id from documents where id=$1', [doc])).rows[0].permission_id, null);
});
test('only the super admin changes who signs, admins read, and admins add deliverables', async () => {
  const add = who => as(db, U[who], "insert into signers(name,title,org) values('N','T','O') returning id");
  for (const who of ['admin', 'sponsor', 'pr', 'member', 'off']) await denied(add(who));
  const id = (await add('super')).rows[0].id;
  assert.equal((await as(db, U.admin, 'select * from signers')).rows.length, 5);
  assert.equal((await as(db, U.admin, "update signers set name='X' where id=$1 returning id", [id])).rows.length, 0);
  assert.equal((await as(db, U.admin, 'delete from signers where id=$1 returning id', [id])).rows.length, 0);
  assert.equal((await as(db, U.super, "update signers set active=false where id=$1 returning id", [id])).rows.length, 1);
  assert.equal((await as(db, U.super, 'delete from signers where id=$1 returning id', [id])).rows.length, 1);
  for (const who of ['super', 'admin']) await as(db, U[who], "insert into deliverables(grp,type,name) values('Extras','Other',$1)", ['New ' + who]);
  await denied(as(db, U.pr, "insert into deliverables(grp,type,name) values('Extras','Other','Z')"));
});
test('documents: sponsorship team has MOUs and proposals only, and only the super admin deletes', async () => {
  const add = (who, kind, perm = null) => as(db, U[who], "insert into documents(kind,title,permission_id) values($1,'D',$2) returning id", [kind, perm]);
  const perm = (await db.query('select id from permissions limit 1')).rows[0]?.id ?? (await db.query("insert into permissions(event_ids,title,authority,due) values(array[$1::uuid],'a','b',now()) returning id", [ev])).rows[0].id;
  const ids = {}; for (const k of ['letter', 'email', 'mou', 'proposal']) ids[k] = (await add('admin', k)).rows[0].id;
  const mine = (await add('sponsor', 'mou')).rows[0].id; await add('sponsor', 'proposal');
  for (const k of ['letter', 'email']) await denied(add('sponsor', k));
  await denied(add('sponsor', 'mou', perm));
  for (const who of ['pr', 'member', 'off']) { await denied(add(who, 'mou')); assert.equal((await as(db, U[who], 'select * from documents')).rows.length, 0, who); }
  assert.deepEqual([...new Set((await as(db, U.sponsor, 'select kind from documents')).rows.map(r => r.kind))].sort(), ['mou', 'proposal']);
  const change = (id, set) => as(db, U.sponsor, `update documents set ${set} where id=$1 returning id`, [id]);
  assert.equal((await change(mine, "title='E'")).rows.length, 1);
  assert.equal((await change(ids.letter, "title='E'")).rows.length, 0);
  await denied(change(mine, "kind='letter'"));
  const del = async (who, id) => (await as(db, U[who], 'delete from documents where id=$1 returning id', [id])).rows.length;
  for (const who of ['admin', 'sponsor', 'pr', 'member', 'off']) assert.equal(await del(who, mine), 0, who);
  for (const id of [mine, ...Object.values(ids)]) assert.equal(await del('super', id), 1);
  assert.equal((await as(db, U.sponsor, 'select * from signers')).rows.length, 4);
  await denied(as(db, U.sponsor, "insert into signers(name,title,org) values('N','T','O')"));
  await db.query("insert into storage.objects values('brand','lh','image/jpeg','x')");
  const see = async who => (await as(db, U[who], "select name from storage.objects where bucket_id='brand'")).rows.length;
  assert.deepEqual([await see('sponsor'), await see('pr'), await see('member')], [1, 0, 0]);
  await denied(as(db, U.sponsor, "insert into storage.objects values('brand','lh2','image/jpeg','x')"));
  await db.query("delete from storage.objects where bucket_id='brand'");
});
test('nobody changes people directly, and only admins read usernames', async () => {
  for (const r of ['super', 'admin', 'member']) await denied(as(db, U[r], "update profiles set role='admin'"));
  assert.equal((await as(db, U.pr, 'select * from profiles')).rows.length, 1);
  assert.equal((await as(db, U.admin, 'select * from profiles')).rows.length, 9);
  assert.ok(!('username' in (await as(db, U.pr, 'select * from people()')).rows[0]));
  await assert.rejects(db.query("update profiles set role='super' where id=$1", [U.admin]), /one_super_admin/);
});
test('switched-off and logged-out people see nothing', async () => {
  for (const t of ['events', 'permissions', 'sponsors', 'transactions', 'pr_items']) assert.equal((await as(db, U.off, 'select * from ' + t)).rows.length, 0);
  assert.equal((await as(db, U.off, 'select * from people()')).rows.length, 0);
  await denied(as(db, null, 'select * from events', [], 'anon')); await denied(as(db, null, 'select * from people()', [], 'anon'));
});
test('files: members see signed copies only, PR and sponsors nothing', async () => {
  const put = (r, b) => as(db, U[r], "insert into storage.objects values($1,$2,'image/jpeg','x')", [b, r + b]);
  await put('admin', 'bills'); await put('admin', 'signed-copies');
  for (const r of ['member', 'pr', 'sponsor']) await denied(put(r, 'signed-copies'));
  assert.deepEqual((await as(db, U.member, 'select bucket_id from storage.objects')).rows.map(r => r.bucket_id), ['signed-copies']);
  assert.equal((await as(db, U.pr, 'select * from storage.objects')).rows.length, 0);
});

test('one permission can be for several events, and only real ones', async () => {
  const all = (await db.query('select id from events order by name')).rows.map(r => r.id);
  const add = ids => as(db, U.admin, "insert into permissions(event_ids,title,authority,due) values($1::uuid[],'Ground','Dean',now()) returning event_ids", [ids]);
  assert.deepEqual((await add([all[2], all[0], all[0]])).rows[0].event_ids, [all[0], all[2]]);
  await assert.rejects(add([]), /Choose at least one event/);
  await assert.rejects(add([U.pr]), /Choose at least one event/);
});

// ---------- marathon calling ----------
const one = async (who, sql, args) => Object.values((await as(db, U[who], sql, args)).rows[0])[0];
const list = async (who, extra = '') => (await as(db, U[who], 'select * from marathon_contacts ' + extra + ' order by seq')).rows;
const people = (n, from = 0) => JSON.stringify(Array.from({ length: n }, (_, i) => ({ name: 'P' + (from + i), phone: '+91' + (9800000000 + from + i) })));
const upload = (who, l) => one(who, 'select add_marathon_contacts($1::jsonb)', [l]);
const give = (who, to, n) => one(who, 'select give_marathon_contacts($1,$2)', [U[to] ?? to, n]);
const said = (who, id, a) => as(db, U[who], 'select marathon_result($1,$2)', [id, a]);
const outsiders = ['admin', 'sponsor', 'pr', 'member', 'marathon', 'off'];

test('marathon: the marathon roles see nothing else in the app', async () => {
  for (const who of ['marathon_admin', 'marathon']) for (const t of ['permissions', 'transactions', 'events', 'sponsors', 'pr_items', 'documents', 'signers', 'deliverables', 'sponsor_names()', 'event_balances()', 'storage.objects'])
    assert.equal(await as(db, U[who], 'select * from ' + t).then(r => r.rows.length, () => 0), 0, who + ' ' + t);
  await denied(as(db, U.marathon_admin, "insert into sponsors(name,year) values('x',2027)"));
  assert.equal((await as(db, U.marathon_admin, "update profiles set role='super' where id=$1 returning id", [U.marathon_admin]).catch(() => ({ rows: [] }))).rows.length, 0);
});
test('marathon: only the marathon admin and the super admin upload, in order, each number once', async () => {
  for (const who of outsiders) await denied(upload(who, people(1)));
  assert.equal(await upload('marathon_admin', people(300)), 300);
  assert.equal(await upload('marathon_admin', people(300)), 0);
  assert.equal(await upload('super', people(20, 290)), 10);
  assert.equal(await upload('super', JSON.stringify([{ name: '  ', phone: '+919700000001' }, { name: 'Again', phone: '+919700000001' }])), 1);
  const l = await list('marathon_admin');
  assert.deepEqual([l.length, l[0].name, l[309].name, l[310].name], [311, 'P0', 'P309', 'No name']);
  assert.ok(l.every((x, i) => !i || Number(x.seq) > Number(l[i - 1].seq)));
  for (const bad of ['{}', '"x"', 'null', people(1001)]) await assert.rejects(upload('super', bad), /That list cannot be added/);
  for (const phone of ['98', '9800000000', '+91 98', null]) await assert.rejects(upload('super', JSON.stringify([{ name: 'x', phone }])));
  assert.equal((await list('super')).length, 311);
  for (const who of ['admin', 'sponsor', 'pr', 'member', 'marathon', 'off']) assert.equal((await list(who)).length, 0, who);
});
test('marathon: contacts are given in order, never twice, and to the marathon team only', async () => {
  for (const who of outsiders) await denied(give(who, 'marathon', 5));
  for (const to of ['admin', 'sponsor', 'pr', 'member', 'off', 'super', '00000000-0000-0000-0000-000000000000']) await denied(give('marathon_admin', to, 5));
  for (const n of [0, -5, null]) await assert.rejects(give('marathon_admin', 'marathon', n), /Choose how many/);
  assert.equal(await give('marathon_admin', 'marathon', 100), 100);
  assert.equal(await give('marathon_admin', 'marathon2', 150), 150);
  assert.equal(await give('marathon_admin', 'marathon_admin', 50), 50);
  const names = async who => (await list(who)).map(x => x.name);
  assert.deepEqual([(await names('marathon'))[0], (await names('marathon'))[99], (await names('marathon2'))[0], (await names('marathon2'))[149]], ['P0', 'P99', 'P100', 'P249']);
  assert.equal(await give('super', 'super', 500), 11);
  await assert.rejects(give('super', 'marathon', 1), /No contacts are left/);
  assert.deepEqual([(await names('marathon')).length, (await names('marathon2')).length, (await names('marathon_admin')).length], [100, 150, 311]);
});
test('marathon: a person answers only their own calls, and nobody writes to the table directly', async () => {
  const [a, b, c] = await list('marathon'), other = (await list('marathon2'))[0];
  await said('marathon', a.id, 'later');
  let x = (await list('marathon'))[0]; assert.ok(x.called_at); assert.equal(x.result, null);
  await said('marathon', a.id, 'probable'); await said('marathon', a.id, 'registered'); await said('marathon', a.id, 'later');
  x = (await list('marathon_admin'))[0]; assert.deepEqual([x.result, x.result_by], ['registered', U.marathon]);
  await said('marathon', b.id, 'rejected'); await said('marathon_admin', c.id, 'probable');
  for (const w of ['yes', '', null]) await assert.rejects(said('marathon', a.id, w), /Choose what came/);
  for (const who of outsiders.filter(w => w != 'marathon')) await denied(said(who, a.id, 'rejected'));
  await denied(said('marathon', other.id, 'rejected'));
  for (const who of ['super', 'marathon_admin', 'marathon']) {
    await denied(as(db, U[who], "update marathon_contacts set result='registered'"));
    await denied(as(db, U[who], 'delete from marathon_contacts'));
    await denied(as(db, U[who], "insert into marathon_contacts(name,phone) values('x','+919999999999')"));
  }
});
test('marathon: taking back, leaving, and deleting keep every answer', async () => {
  const back = (who, id) => one(who, 'select take_back_marathon_contacts($1)', [U[id]]), wipe = who => one(who, 'select delete_marathon_contacts()');
  for (const who of outsiders) { await denied(back(who, 'marathon')); await denied(wipe(who)); }
  assert.equal(await back('marathon_admin', 'marathon'), 97);
  assert.equal((await list('marathon')).length, 3);
  // They go first again, in the order of the sheet.
  assert.equal(await give('super', 'marathon2', 1), 1);
  assert.equal((await list('marathon2'))[0].name, 'P3');
  // A login without access sees nothing and can answer nothing.
  const id = (await list('marathon2'))[0].id;
  await db.query('update profiles set active=false where id=$1', [U.marathon2]);
  assert.equal((await list('marathon2')).length, 0);
  await denied(said('marathon2', id, 'probable'));
  await denied(give('super', 'marathon2', 1));
  // A deleted person's answers stay, and the rest can be given again.
  await db.query('update marathon_contacts set result=$2, result_by=$3 where id=$1', [id, 'probable', U.marathon2]);
  await db.query('delete from auth.users where id=$1', [U.marathon2]);
  const x = (await list('super')).find(r => r.id == id); assert.deepEqual([x.assigned_to, x.result], [null, 'probable']);
  const free = (await list('super')).filter(r => !r.assigned_to && !r.result).length; assert.equal(free, 96 + 150);
  assert.equal(await wipe('marathon_admin'), free);
  const left = await list('super'); assert.equal(left.filter(r => r.result).length, 4); assert.equal(left.length, 311 - free);
});
test('marathon: the whole list is deleted from the database, by the two admins only', async () => {
  const wipe = who => one(who, 'select delete_marathon_list()'), n = async () => (await db.query('select count(*)::int n from marathon_contacts')).rows[0].n, had = await n();
  assert.ok(had > 0);
  for (const who of outsiders) await denied(wipe(who));
  assert.equal(await n(), had);
  assert.equal(await wipe('marathon_admin'), had);
  assert.equal(await n(), 0);
  // The same numbers can be uploaded again, and given and answered ones go too.
  const again = JSON.stringify([{ name: 'A', phone: '+919700000001' }, { name: 'B', phone: '+919700000002' }]);
  assert.equal(await one('super', 'select add_marathon_contacts($1)', [again]), 2);
  assert.equal(await give('super', 'marathon', 1), 1);
  await said('marathon', (await list('marathon'))[0].id, 'registered');
  assert.equal(await wipe('super'), 2);
  assert.deepEqual([await n(), (await list('marathon')).length], [0, 0]);
});
test('meetings and to-dos: every role has its own, and nobody else can see or touch them', async () => {
  const all = ['super', 'admin', 'sponsor', 'pr', 'member', 'marathon_admin', 'marathon'];
  for (const t of ['meetings', 'todos']) {
    for (const who of all) {
      const id = (await as(db, U[who], `insert into ${t}(title) values('Mine') returning id`)).rows[0].id, n = async (o, q) => (await as(db, U[o], q, [id])).rows.length;
      for (const o of [...all.filter(o => o != who), 'off']) {
        assert.equal(await n(o, `select * from ${t} where id=$1`), 0, o);
        assert.equal(await n(o, `update ${t} set title='x' where id=$1 returning id`), 0, o);
        assert.equal(await n(o, `delete from ${t} where id=$1 returning id`), 0, o);
      }
      assert.equal(await n(who, `update ${t} set title='New' where id=$1 returning id`), 1);
      await denied(as(db, U[who], `update ${t} set created_by=$2 where id=$1`, [id, U[who == 'pr' ? 'admin' : 'pr']]));
      assert.equal(await n(who, `delete from ${t} where id=$1 returning id`), 1);
    }
    await denied(as(db, U.off, `insert into ${t}(title) values('x')`));
    await denied(as(db, U.member, `insert into ${t}(title,created_by) values('x',$1)`, [U.super]));
    await assert.rejects(as(db, U.member, `insert into ${t}(title) values('  ')`));
  }
});
test('deleting a meeting keeps its to-dos, and deleting a person deletes their notes only', async () => {
  const m = (await as(db, U.pr, "insert into meetings(title) values('M') returning id")).rows[0].id;
  await as(db, U.pr, "insert into todos(title,meeting_id) values('From it',$1)", [m]);
  await as(db, U.pr, 'delete from meetings where id=$1', [m]);
  assert.deepEqual((await as(db, U.pr, 'select title,meeting_id from todos')).rows, [{ title: 'From it', meeting_id: null }]);
  const u = (await db.query("insert into auth.users(email,pw) values('gone@x.test','-') returning id")).rows[0].id;
  await db.query("insert into profiles(id,name,username,role,active) values($1,'Gone','gone-user','member',true)", [u]);
  await as(db, u, "insert into todos(title) values('gone')"); await as(db, u, "insert into meetings(title) values('gone')");
  await db.query('delete from auth.users where id=$1', [u]);
  assert.deepEqual((await db.query('select title from todos union all select title from meetings')).rows, [{ title: 'From it' }]);
});
