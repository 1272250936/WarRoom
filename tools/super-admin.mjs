// Makes the super admin, renames their username, or gives them a new password when they forgot it.
//   node tools/super-admin.mjs PROJECT_REF username "Full Name"          first time, or a new username
//   node tools/super-admin.mjs PROJECT_REF username --new-password       forgotten password
// Needs `npx supabase login`. A temporary password is written to .local/first-login.txt, never to the screen.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const [ref, username, ...rest] = process.argv.slice(2), fresh = rest.includes('--new-password'), name = rest.find(x => !x.startsWith('--'));
if (!/^[a-z]{20}$/.test(ref ?? '') || !/^[a-z0-9][a-z0-9._-]{2,29}$/.test(username ?? '')) throw new Error('Give the project ref and a username of 3 to 30 small letters, numbers, dots or dashes');
const U = `https://${ref}.supabase.co`, email = username + '@warroom.invalid';
const key = JSON.parse(execFileSync('npx', ['--yes', 'supabase', 'projects', 'api-keys', `--remote=${ref}`, '--reveal'], { shell: true, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })).keys.find(k => k.type === 'secret').api_key;
const api = async (method, path, body) => {
  const r = await fetch(U + path, { method, headers: { apikey: key, 'content-type': 'application/json', prefer: 'return=representation' }, body: body && JSON.stringify(body) }), d = await r.json().catch(() => null);
  if (!r.ok) throw new Error(`${path.split('?')[0]} answered ${r.status}: ${d?.msg ?? d?.message ?? ''}`);
  return d;
};
const abc = 'abcdefghjkmnpqrstuvwxyz23456789', four = () => Array.from({ length: 4 }, () => abc[crypto.randomInt(abc.length)]).join('');
const password = [four(), four(), four()].join('-'), temporary = { password, user_metadata: { choose_password: true } };
const [old] = await api('GET', '/rest/v1/profiles?role=eq.super&select=id,username,name');
if (old) {
  await api('PATCH', `/rest/v1/profiles?id=eq.${old.id}`, { username, ...(name ? { name } : {}) });
  await api('PUT', `/auth/v1/admin/users/${old.id}`, { email, email_confirm: true, ...(fresh ? temporary : {}) });
} else {
  if (!name) throw new Error('Give the full name too');
  const u = await api('POST', '/auth/v1/admin/users', { email, email_confirm: true, ...temporary });
  try { await api('POST', '/rest/v1/profiles', { id: u.id, name, username, role: 'super' }); } catch (e) { await api('DELETE', `/auth/v1/admin/users/${u.id}`); throw e; }
}
if (!old || fresh) {
  const dir = new URL('../.local/', import.meta.url), file = new URL('first-login.txt', dir);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(file, `WarRoom first login\r\n\r\nUsername: ${username}\r\nTemporary password: ${password}\r\n\r\nThe app asks you to choose your own password straight away. Then delete this file.\r\n`);
  console.log('The temporary password is in ' + fileURLToPath(file));
}
console.log(`Super admin: ${name ?? old.name}, username ${username}`);
