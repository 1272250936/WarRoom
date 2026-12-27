// A stand-in for Supabase on this computer, for trying the app before the real project exists.
// Real migrations and real server functions; made-up people and records. Nothing is kept when it stops.
//   npm run server
import http from 'node:http';
import crypto from 'node:crypto';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { openDb, as } from './db.mjs';

const PORT = Number(process.env.PORT ?? 54321), ROOT = fileURLToPath(new URL('../../', import.meta.url));
// Fixed, so a phone stays logged in when this restarts. It guards made-up records on this computer only.
const SECRET = 'local stand-in', SERVICE = crypto.randomBytes(24).toString('hex'), PASSWORD = 'warroom-test';
const db = await openDb();

const b64 = x => Buffer.from(JSON.stringify(x)).toString('base64url');
const hmac = s => crypto.createHmac('sha256', SECRET).update(s).digest('base64url');
const sign = claims => { const s = b64({ alg: 'HS256', typ: 'JWT' }) + '.' + b64(claims); return s + '.' + hmac(s); };
const verify = t => {
  const [h, p, s] = String(t).split('.');
  if (!s || hmac(h + '.' + p) !== s) return null;
  const c = JSON.parse(Buffer.from(p, 'base64url')); return c.exp * 1000 > Date.now() ? c : null;
};
const hash = pw => crypto.scryptSync(pw, 'local', 32).toString('hex');
const now = () => Math.floor(Date.now() / 1000);
class Err extends Error { constructor(status, body) { super(body.message ?? body.msg); this.status = status; this.body = body; } }
const authErr = (status, code, msg) => new Err(status, { code: status, error_code: code, msg });
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

// ---------- sample people and records ----------
const people = [['super', 'Sample Super'], ['admin', 'Sample Admin'], ['sponsor', 'Sample Sponsor'], ['pr', 'Sample Pr'], ['member', 'Sample Member']];
for (const [i, [role, name]] of people.entries()) {
  await db.query('insert into auth.users (id, email, pw) values ($1,$2,$3)', [id(i + 1), (role === 'pr' ? 'prteam' : role) + '@warroom.invalid', hash(PASSWORD)]);
  await db.query('insert into profiles (id, name, username, role) values ($1,$2,$3,$4)', [id(i + 1), name, role === 'pr' ? 'prteam' : role, role]);
}
await db.exec(`
  insert into permissions (event_ids, title, authority, status, due, owner_id)
    select array[e.id], x.t, x.a, x.s, current_date + x.d, x.o::uuid from (values
      ('Run for Peace Marathon','Road use for the 10 km route','Traffic police','pending',3,'${id(1)}'),
      ('Aarohan fest','Loudspeaker use after 8 pm','City police','toget',1,'${id(2)}'),
      ('Aarohan fest','Main ground for three days','University','approved',9,'${id(1)}'),
      ('Sports week','Football turf','Sports department','rejected',5,'${id(1)}')) x(ev,t,a,s,d,o) join events e on e.name = x.ev;
  insert into transactions (event_id, type, amount, note, date) select e.id, x.t, x.a, x.n, current_date - x.d from (values
      ('Run for Peace Marathon','in',150000,'Registrations',4),('Run for Peace Marathon','out',21500.50,'Medals, advance',0),('Aarohan fest','in',50000,'Sample sponsor money',2)) x(ev,t,a,n,d) join events e on e.name = x.ev;
  update events set budget = 200000 where name = 'Run for Peace Marathon';
  insert into sponsors (id, name, status, contact, email, phone, year, notes) values
    ('${id(101)}','Sample Water','confirmed','Sample Contact','water@brand.example','+91 555 010 0001',2027,'8,000 bottles'),
    ('${id(102)}','Sample Audio','approached','Second Contact','audio@brand.example','+91 555 010 0002',2027,'');
  insert into pr_items (sponsor_id, name, type, details, due, owner_id, status) values
    ('${id(101)}','Instagram reel','Reel','30 seconds','${new Date(Date.now() + 2 * 864e5).toISOString().slice(0, 10)}','${id(4)}','doing'),
    ('${id(101)}','Banners','Banner','','${new Date(Date.now() + 9 * 864e5).toISOString().slice(0, 10)}',null,'todo');`);

// ---------- login ----------
const showUser = u => ({ id: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, app_metadata: {}, user_metadata: u.meta, created_at: u.created_at, email_confirmed_at: u.created_at });
const userBy = async (k, v) => (await db.query(`select * from auth.users where ${k} = $1`, [v])).rows[0];
const refresh = new Map();
const session = u => {
  const r = crypto.randomUUID(); refresh.set(r, u.id);
  return { access_token: sign({ sub: u.id, role: 'authenticated', email: u.email, exp: now() + 3600 }), token_type: 'bearer', expires_in: 3600, expires_at: now() + 3600, refresh_token: r, user: showUser(u) };
};
async function auth(req, path, url, who) {
  const b = req.json();
  if (path === '/token') {
    if (url.searchParams.get('grant_type') === 'password') {
      const u = await userBy('email', b.email);
      if (!u || u.pw !== hash(b.password)) throw authErr(400, 'invalid_credentials', 'Invalid login credentials');
      if (u.banned) throw authErr(400, 'user_banned', 'User is banned');
      return session(u);
    }
    const u = refresh.has(b.refresh_token) && await userBy('id', refresh.get(b.refresh_token));
    if (!u || u.banned) throw authErr(400, 'refresh_token_not_found', 'Invalid Refresh Token');
    refresh.delete(b.refresh_token); return session(u);
  }
  if (path === '/signup') throw authErr(422, 'signup_disabled', 'Signups not allowed for this instance');
  if (path === '/logout') return null;
  if (path === '/user') {
    if (!who.uid) throw authErr(401, 'no_authorization', 'Not logged in');
    if (req.method === 'PUT') await db.query('update auth.users set pw = coalesce($2, pw), meta = meta || $3::text::jsonb where id = $1', [who.uid, b.password ? hash(b.password) : null, JSON.stringify(b.data ?? {})]);
    const u = await userBy('id', who.uid);
    if (!u) throw authErr(403, 'user_not_found', 'User not found');
    return showUser(u);
  }
  if (path.startsWith('/admin/users')) {
    if (who.role !== 'service_role') throw authErr(403, 'not_admin', 'User not allowed');
    const uid = path.split('/')[3];
    if (!uid) {
      if (await userBy('email', b.email)) throw authErr(422, 'email_exists', 'A user with this email address has already been registered');
      await db.query('insert into auth.users (email, pw, meta) values ($1,$2,$3::text::jsonb)', [b.email, hash(b.password), JSON.stringify(b.user_metadata ?? {})]);
      return showUser(await userBy('email', b.email));
    }
    if (req.method === 'DELETE') { await db.query('delete from auth.users where id = $1', [uid]); return {}; }
    await db.query('update auth.users set pw = coalesce($2, pw), meta = meta || $3::text::jsonb, banned = coalesce($4, banned) where id = $1',
      [uid, b.password ? hash(b.password) : null, JSON.stringify(b.user_metadata ?? {}), b.ban_duration ? b.ban_duration !== 'none' : null]);
    return showUser(await userBy('id', uid));
  }
  throw new Err(404, { message: 'Not found' });
}

// ---------- tables ----------
const word = s => { if (!/^[a-z_]+$/.test(s)) throw new Err(400, { code: 'PGRST100', message: 'Bad name ' + s }); return '"' + s + '"'; };
async function rest(req, path, url, who) {
  const run = (sql, p) => as(db, who.uid, sql, p, who.role).then(r => r.rows[0].j ?? []);
  if (path.startsWith('/rpc/')) {
    const f = word(path.slice(5)), args = Object.entries(req.json() ?? {});
    const table = (await db.query('select proretset r from pg_proc where proname = $1', [path.slice(5)])).rows[0]?.r;
    const call = `public.${f}(${args.map(([k], i) => `${word(k)} => $${i + 1}`)})`;
    return run(table ? `select json_agg(q) j from ${call} q` : `select to_json(${call}) j`, args.map(a => a[1]));
  }
  const t = word(path.slice(1)), p = [], where = [];
  let tail = '';
  for (const [k, v] of url.searchParams) {
    if (['select', 'columns', 'on_conflict'].includes(k)) continue;
    if (k === 'order') tail += ' order by ' + v.split(',').map(o => { const [c, d] = o.split('.'); return `t.${word(c)} ${d === 'desc' ? 'desc' : 'asc'}`; });
    else if (k === 'limit' || k === 'offset') tail += ` ${k} ${Number(v)}`;
    else { const m = /^eq\.(.*)$/s.exec(v); if (!m) throw new Err(400, { message: 'This stand-in knows only eq' }); p.push(m[1]); where.push(`t.${word(k)}::text = $${p.length}`); }
  }
  const cols = (url.searchParams.get('select') ?? '*').split(/,(?![^(]*\))/).map(c => {
    const m = /^(\w+)\((\w+)\)$/.exec(c.trim());
    return c === '*' ? 't.*' : m ? `(select json_build_object('${m[2]}', e.${word(m[2])}) from ${word(m[1])} e where e.id = t.${word(m[1].replace(/s$/, '_id'))}) ${word(m[1])}` : 't.' + word(c.trim());
  }).join(',');
  const w = where.length ? ' where ' + where.join(' and ') : '';
  let rows;
  if (req.method === 'GET') rows = await run(`select json_agg(q) j from (select ${cols} from public.${t} t${w}${tail}) q`, p);
  else {
    const body = req.json(), list = Array.isArray(body) ? body : [body], keys = [...new Set(list.flatMap(Object.keys))].map(word);
    // Like PostgREST, rows are read back only when the app asked for them.
    const back = (req.headers.prefer ?? '').includes('representation');
    const wrap = sql => back ? run(`with q as (${sql} returning ${req.method === "POST" ? "*" : "t.*"}) select json_agg(q) j from q`, p) : as(db, who.uid, sql, p, who.role).then(() => null);
    if (req.method === 'POST') { p.push(JSON.stringify(list)); rows = await wrap(`insert into public.${t} (${keys}) select ${keys} from json_populate_recordset(null::public.${t}, $${p.length}::text::json)`); }
    else if (req.method === 'PATCH') { p.push(JSON.stringify(body)); rows = await wrap(`update public.${t} t set ${keys.map(k => `${k} = n.${k}`)} from json_populate_record(null::public.${t}, $${p.length}::text::json) n${w}`); }
    else if (req.method === 'DELETE') rows = await wrap(`delete from public.${t} t${w}`);
    else throw new Err(405, { message: 'Not known' });
    if (!back) return null;
  }
  if ((req.headers.accept ?? '').includes('vnd.pgrst.object')) {
    if (rows.length !== 1) throw new Err(406, { code: 'PGRST116', message: 'Cannot coerce the result to a single JSON object', details: `The result contains ${rows.length} rows` });
    return rows[0];
  }
  return rows;
}

// ---------- private files ----------
async function storage(req, path, url, who) {
  const run = (sql, p) => as(db, who.uid, sql, p, who.role), parts = decodeURIComponent(path).split('/').slice(2);
  const get = async (bucket, name, q) => {
    const f = (await q('select mime, body from storage.objects where bucket_id = $1 and name = $2', [bucket, name])).rows[0];
    if (!f) throw new Err(400, { statusCode: '404', error: 'not_found', message: 'Object not found' });
    return f;
  };
  if (parts[0] === 'list') {
    const b = req.json(), dir = b.prefix ? b.prefix + '/' : '', r = await run(`select name from storage.objects where bucket_id = $1 and starts_with(name, $2) order by name ${b.sortBy?.order === 'desc' ? 'desc' : 'asc'} limit ${Number(b.limit ?? 100)}`, [parts[1], dir]);
    return r.rows.map(x => ({ name: x.name.slice(dir.length), id: x.name, metadata: {} }));
  }
  if (parts[0] === 'sign') {
    const key = parts.slice(1).join('/');
    if (req.method === 'POST') { await get(parts[1], parts.slice(2).join('/'), run); return { signedURL: `/object/sign/${key}?token=${sign({ key, exp: now() + Number(req.json().expiresIn) })}` }; }
    if (verify(url.searchParams.get('token'))?.key !== key) throw new Err(400, { error: 'InvalidJWT', message: 'The link has expired' });
    return { file: await get(parts[1], parts.slice(2).join('/'), (s, p) => db.query(s, p)) };
  }
  if (parts[0] === 'authenticated') parts.shift();
  const [bucket, ...n] = parts, name = n.join('/');
  if (req.method === 'GET') return { file: await get(bucket, name, run) };
  if (req.method === 'DELETE') return (await run('delete from storage.objects where bucket_id = $1 and name = any($2::text[]) returning name', [bucket, req.json().prefixes])).rows;
  if (!who.uid) throw new Err(400, { statusCode: '403', message: 'new row violates row-level security policy' });
  let body = req.body, mime = req.headers['content-type'];
  if (mime?.startsWith('multipart/')) {
    const file = [...(await new Response(body, { headers: { 'content-type': mime } }).formData()).values()].find(v => typeof v !== 'string');
    mime = file.type; body = Buffer.from(await file.arrayBuffer());
  }
  const rule = (await db.query('select * from storage.buckets where id = $1', [bucket])).rows[0];
  if (!rule) throw new Err(400, { message: 'Bucket not found' });
  if (body.length > rule.file_size_limit) throw new Err(400, { statusCode: '413', message: 'The object exceeded the maximum allowed size' });
  if (!rule.allowed_mime_types.includes(mime.split(';')[0])) throw new Err(400, { statusCode: '415', message: `mime type ${mime} is not supported` });
  await run('insert into storage.objects values ($1,$2,$3,$4)', [bucket, name, mime.split(';')[0], new Uint8Array(body)]);
  return { Key: `${bucket}/${name}`, Id: name };
}

// ---------- the real server functions ----------
const fns = {};
for (const [i, name] of ['manage-users', 'write-document'].entries()) {
  const port = PORT + 10 + i; fns[name] = port;
  const env = { ...process.env, SUPABASE_URL: `http://127.0.0.1:${PORT}`, SUPABASE_SERVICE_ROLE_KEY: SERVICE, DENO_SERVE_ADDRESS: `tcp:127.0.0.1:${port}` };
  const child = spawn(process.execPath, [fileURLToPath(new URL('../node_modules/deno/bin.cjs', import.meta.url)), 'run', '--quiet', '--no-lock', '--allow-net', '--allow-env', '--allow-read', '--allow-sys', `${ROOT}supabase/functions/${name}/index.ts`], { env, stdio: ['ignore', 'inherit', 'inherit'] });
  const stop = () => child.kill();
  process.on('exit', stop);
}
process.on('SIGINT', () => process.exit()); process.on('SIGTERM', () => process.exit());

http.createServer(async (q, res) => {
  // As the real one: any website may ask, and the login decides what it gets.
  res.setHeader('access-control-allow-origin', '*'); res.setHeader('access-control-allow-headers', q.headers['access-control-request-headers'] ?? '*'); res.setHeader('access-control-allow-methods', 'GET,POST,PATCH,PUT,DELETE,HEAD,OPTIONS'); res.setHeader('access-control-expose-headers', '*');
  if (q.method === 'OPTIONS') { res.writeHead(200); return res.end(); }
  const send = (status, body, type = 'application/json') => { res.writeHead(status, { 'content-type': type }); res.end(body); };
  const url = new URL(q.url, 'http://x');
  try {
    const bits = []; for await (const c of q) bits.push(c);
    const body = Buffer.concat(bits), req = { method: q.method, headers: q.headers, body, json: () => body.length ? JSON.parse(body) : {} };
    const token = (q.headers.authorization ?? '').replace('Bearer ', ''), c = verify(token);
    const who = token === SERVICE ? { uid: null, role: 'service_role' } : c?.sub ? { uid: c.sub, role: 'authenticated' } : { uid: null, role: 'anon' };
    const at = p => url.pathname.startsWith(p) && url.pathname.slice(p.length);
    let out, path;
    if ((path = at('/auth/v1'))) out = await auth(req, path, url, who);
    else if ((path = at('/rest/v1'))) out = await rest(req, path, url, who);
    else if ((path = at('/storage/v1'))) out = await storage(req, path, url, who);
    else if ((path = at('/functions/v1/')) && fns[path]) {
      const r = await fetch(`http://127.0.0.1:${fns[path]}`, { method: q.method, headers: { authorization: q.headers.authorization ?? '', 'content-type': 'application/json' }, body });
      return send(r.status, Buffer.from(await r.arrayBuffer()));
    } else throw new Err(404, { message: 'Not found' });
    if (out?.file) return send(200, Buffer.from(out.file.body), out.file.mime);
    if (out === null) return send(204);
    send(req.method === 'POST' && url.pathname.startsWith('/rest/v1') && !url.pathname.includes('/rpc/') ? 201 : 200, JSON.stringify(out));
  } catch (e) {
    if (e instanceof Err) return send(e.status, JSON.stringify(e.body));
    if (e.code && /^[0-9A-Z]{5}$/.test(e.code)) return send(e.code === '42501' ? 403 : e.code === '23505' ? 409 : 400, JSON.stringify({ code: e.code, message: e.message }));
    console.error(q.method, url.pathname, e); send(500, JSON.stringify({ message: 'The stand-in failed' }));
  }
}).listen(PORT, '127.0.0.1', async () => {
  for (const port of Object.values(fns)) for (let i = 0; i < 240; i++) { try { await fetch(`http://127.0.0.1:${port}`, { method: 'OPTIONS' }); break; } catch { await new Promise(r => setTimeout(r, 500)); } }
  console.log(`Ready on http://127.0.0.1:${PORT}\nLog in as ${people.map(p => p[0] === 'pr' ? 'prteam' : p[0]).join(', ')}  password: ${PASSWORD}`);
});
