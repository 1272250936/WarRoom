// Opens build/web in a real Chrome the size of an iPhone, with the stand-in server and made-up records.
// Build first:  bash tools/web.sh .local/q/local-env.json     Pictures go to test/shots/web-*.png
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os'; import { spawn } from 'node:child_process'; import { fileURLToPath } from 'node:url'; import assert from 'node:assert/strict';
const ROOT = fileURLToPath(new URL('../', import.meta.url)), WEB = path.join(ROOT, 'build/web'), wait = ms => new Promise(r => setTimeout(r, ms));
const types = { html: 'text/html', js: 'text/javascript', json: 'application/json', wasm: 'application/wasm', png: 'image/png', webp: 'image/webp', ttf: 'font/ttf' };
let build = null;
const site = http.createServer((q, r) => {
  const p = path.join(WEB, decodeURIComponent(new URL(q.url, 'http://x').pathname)), f = fs.existsSync(p) && fs.statSync(p).isFile() ? p : p.endsWith(path.sep) ? path.join(p, 'index.html') : null;
  if (!f || !fs.existsSync(f)) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { 'Content-Type': types[f.split('.').pop()] ?? 'application/octet-stream', 'Cache-Control': 'no-cache' });
  r.end(build && f.endsWith('version.json') ? JSON.stringify({ build_number: build }) : fs.readFileSync(f));
}).listen(8099, '127.0.0.1');
const api = spawn(process.execPath, ['local/server.mjs'], { cwd: path.join(ROOT, 'tools'), stdio: 'ignore' });
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'warroom-chrome-'));
const chrome = spawn(process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--remote-debugging-port=9333', `--user-data-dir=${home}`, '--no-first-run', '--window-size=390,844', 'about:blank'], { stdio: 'ignore' });
let ws, n = 0; const open = new Map(), errors = [];
const send = (method, params = {}) => new Promise((ok, no) => { const id = ++n; open.set(id, [ok, no]); ws.send(JSON.stringify({ id, method, params })); });
const js = async x => (await send('Runtime.evaluate', { expression: x, awaitPromise: true, returnByValue: true })).result.value;
const shot = async name => fs.writeFileSync(path.join(ROOT, `test/shots/web-${name}.png`), Buffer.from((await send('Page.captureScreenshot')).data, 'base64'));
// Flutter draws on a canvas. Its accessibility layer says what is there and where.
const all = `[...document.querySelectorAll('flt-semantics,input,textarea')]`;
const find = text => js(`(()=>{const l=${all}.filter(e=>((e.getAttribute('aria-label')||'')+' '+(e.childElementCount?'':e.textContent)).includes(${JSON.stringify(text)}));const e=l[l.length-1];if(!e)return null;const r=e.getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]})()`);
const see = async (text, s = 20) => { for (let i = 0; i < s * 5; i++) { const p = await find(text); if (p) return p; await wait(200); } await shot('failed'); throw Error('Not on the screen: ' + text + '\n' + await js(`${all}.map(e=>e.getAttribute('aria-label')||(e.childElementCount?'':e.textContent)).filter(Boolean).join(' | ')`)); };
const press = async ([x, y]) => { for (const type of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); await wait(600); };
const tap = async t => press(await see(t));
const semantics = () => js(`document.querySelector('flt-semantics-placeholder')?.click()`);
const load = async () => { for (let i = 0; i < 150 && !await js(`!!document.querySelector('flt-semantics-placeholder, flt-semantics')`); i++) await wait(200); await wait(800); await semantics(); await wait(500); };
try {
  for (let i = 0; i < 100; i++) try { await fetch('http://127.0.0.1:54321/auth/v1/health'); break; } catch { await wait(200); }
  let page; for (let i = 0; i < 50 && !page; i++) try { page = (await (await fetch('http://127.0.0.1:9333/json')).json()).find(p => p.type === 'page'); } catch { await wait(200); }
  ws = new WebSocket(page.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id) { const [ok, no] = open.get(d.id); d.error ? no(Error(d.error.message)) : ok(d.result); } else if (d.method === 'Runtime.exceptionThrown') errors.push(d.params.exceptionDetails.exception?.description ?? d.params.exceptionDetails.text); else if (d.method === 'Network.requestWillBeSent') { const h = new URL(d.params.request.url); if (h.protocol.startsWith('http') && !['127.0.0.1', 'fonts.gstatic.com'].includes(h.hostname)) errors.push('asked ' + h.hostname); } };
  for (const d of ['Page', 'Runtime', 'Network']) await send(d + '.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
  const t0 = Date.now(); await send('Page.navigate', { url: 'http://127.0.0.1:8099/' }); await load(); console.log('opened in', Date.now() - t0, 'ms');
  await shot('login');
  const boxes = await js(`[...document.querySelectorAll('input')].map(e=>{const r=e.getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]})`);
  await press(boxes[0]); await send('Input.insertText', { text: 'super' }); await wait(300);
  await press(boxes[1]); await send('Input.insertText', { text: 'warroom-test' }); await wait(300);
  await tap('Log in'); await see('Hello'); await wait(1000); await shot('home'); console.log('ok login and records');
  // Closed and opened again: still logged in, also without internet.
  await send('Page.reload'); await load(); await see('Hello'); await wait(1500);
  await send('Page.reload'); await load(); await see('Hello'); console.log('ok still logged in');
  api.kill(); site.closeAllConnections(); await new Promise(r => site.close(r));
  await send('Page.reload'); await load(); await see('Hello'); await wait(500); await shot('offline'); console.log('ok opens without internet');
  site.listen(8099, '127.0.0.1'); build = '1'; await wait(300);
  await send('Page.reload'); await load(); await see('A new version is ready'); await shot('update'); console.log('ok notices a new version');
  build = null; await tap('Update'); await wait(1500); await load(); await see('Hello'); assert.equal(await find('A new version is ready'), null); console.log('ok updates');
  await send('Emulation.setDeviceMetricsOverride', { width: 1280, height: 800, deviceScaleFactor: 1, mobile: false }); await wait(800); await shot('computer');
  // The question to add it to the Home Screen.
  const phones = { iphone: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1', android: 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36' };
  phones.whatsapp = phones.iphone.replace(' Safari/604.1', '');
  await send('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
  const said = () => js(`document.getElementById('add')?.innerText ?? ''`), press2 = c => js(`document.querySelector('#add ${c}').click()`);
  const as = async (who, before = '') => { await js('sessionStorage.clear()'); await send('Emulation.setUserAgentOverride', { userAgent: phones[who] }); const { identifier } = await send('Page.addScriptToEvaluateOnNewDocument', { source: before }); await send('Page.reload'); await wait(1500); return () => send('Page.removeScriptToEvaluateOnNewDocument', { identifier }); };
  let off = await as('iphone'); assert.match(await said(), /Share[^]*Add to Home Screen/); await wait(1500); await shot('add-iphone'); assert.equal(await js(`document.getElementById('add').className`), '');
  await press2('.no'); assert.equal(await said(), ''); await load(); await see('Hello'); await send('Page.reload'); await wait(1500); assert.equal(await said(), ''); await off();
  off = await as('iphone', 'Object.defineProperty(navigator,"standalone",{value:true})'); await wait(1500); assert.equal(await said(), ''); await off();
  await js(`localStorage.setItem('flutter.look','"dark"')`); off = await as('iphone'); assert.equal(await js(`document.getElementById('add').className`), 'dark'); await wait(1500); await shot('add-dark'); await js(`localStorage.removeItem('flutter.look')`); await off();
  off = await as('whatsapp'); assert.match(await said(), /Open this link in Safari/); await shot('add-whatsapp'); await off();
  const fake = `addEventListener('load',()=>setTimeout(()=>{const e=new Event('beforeinstallprompt',{cancelable:true});e.prompt=()=>{window.asked=true};e.userChoice=Promise.resolve({outcome:'accepted'});dispatchEvent(e)},300))`;
  off = await as('android', fake); assert.match(await said(), /like an app/); await shot('add-android'); await press2('.yes'); await wait(300); assert.deepEqual([await js('window.asked'), await said()], [true, '']); await wait(5000); await off();
  off = await as('android'); await wait(1500); assert.match(await said(), /like an app/); await off(); // Chrome's own offer: it can really be installed.
  off = await as('android', `addEventListener('beforeinstallprompt',e=>e.stopImmediatePropagation())`); await wait(5000); assert.match(await said(), /Add to Home screen/); await off(); console.log('ok asks to add it to the Home Screen');
} catch (e) { console.log('FAILED', e.message); process.exitCode = 1; }
console.log('errors:', [...new Set(errors)].map(x => String(x).slice(0, 200)));
chrome.kill(); api.kill(); site.closeAllConnections(); site.close(); ws?.close(); await wait(800); try { fs.rmSync(home, { recursive: true, force: true }); } catch {}
process.exit();
