// The whole NEH School Store flow against the real game in Peter's house: buy Ông già Noel on the
// page, the courier brings the box, it is taken, then the skin is worn. Pretend wallet
// (NEH_STORE_DEMO=1), so the real account is never touched: node hub/test/store_flow.js
process.env.NEH_PHONE_PORT ??= '0';
process.env.NEH_STORE_NO_NET = '1';
const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const assert = require('assert');
const web = require('../web/server');

const ROOT = path.join(__dirname, '..', '..');
const TEMP = fs.mkdtempSync(path.join(os.tmpdir(), 'neh-flow-'));
const SESSION = path.join(TEMP, 'hub.json');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let stack;
let jar = '';
function ask(pathname, form) {
  const body = form ? new URLSearchParams(form).toString() : undefined;
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port: stack.port, path: pathname, method: form ? 'POST' : 'GET',
      headers: { host: `127.0.0.1:${stack.port}`, 'x-fake-host': 'store-nehschool.com', ...(jar ? { cookie: jar } : {}), ...(body ? { 'content-type': 'application/x-www-form-urlencoded', 'content-length': Buffer.byteLength(body) } : {}) } }, (res) => {
      let text = ''; res.setEncoding('utf8'); res.on('data', (p) => { text += p; });
      res.on('end', () => { const c = res.headers['set-cookie']?.[0]?.split(';')[0]; if (c) jar = c; resolve({ status: res.statusCode, text, location: res.headers.location }); });
    });
    req.on('error', reject); req.end(body);
  });
}
(async () => {
  stack = await web.start();
  fs.writeFileSync(SESSION, JSON.stringify({ port: stack.port, token: stack.token }));
  const lines = [];
  const godot = spawn('godot', ['--headless', '--path', ROOT, '--script', 'tools/validate_store_flow.gd'], { env: { ...process.env, NEH_HUB_SESSION: SESSION, NEH_STORE_DEMO: '1' }, stdio: ['ignore', 'pipe', 'inherit'] });
  godot.stdout.on('data', (d) => { for (const l of d.toString().split('\n')) if (/^(READY|COURIER|TAKEN|WORN)/.test(l)) { lines.push(l); console.log('game:', l); } });
  const exit = new Promise((r) => godot.on('exit', r));
  for (let i = 0; i < 600 && !(stack.story.game && lines.includes('READY')); i++) await sleep(100);
  assert.ok(stack.story.game, 'the game is linked to the hub');
  const home = await ask('/');
  assert.ok(home.text.includes('Chế độ thử') && home.text.includes('1.000$'), 'demo wallet shown');
  const santa = await ask('/products/skin-ong-gia-noel');
  assert.ok(santa.text.includes('Mua ngay') && !santa.text.includes('Sắp mở bán'), 'Santa can be bought in the demo');
  await ask('/cart/add', { item: 'skin-ong-gia-noel', qty: '1', go: 'cart' });
  await ask('/cart/add', { item: 'phan', qty: '2', go: 'cart' });
  const paid = await ask('/checkout', {});
  assert.ok(paid.location.startsWith('/thank-you'), `paid (${paid.location})`);
  const thanks = await ask(paid.location);
  assert.ok(thanks.text.includes('Cảm ơn bạn!') && thanks.text.includes('Shipper đang tới'), 'thank-you page');
  const coming = await ask('/products/skin-ong-gia-noel');
  assert.ok(coming.text.includes('Đang giao'), 'on its way: not wearable yet');
  for (let i = 0; i < 300 && !lines.some((l) => l.startsWith('TAKEN')); i++) await sleep(100);
  assert.ok(lines.some((l) => l.startsWith('COURIER waiting') && l.includes('Ông già Noel') && l.includes('Phấn ×2')), 'the courier knocked with the box');
  const worn = await ask('/tai-khoan/mac', { item: 'skin-ong-gia-noel', back: '/tai-khoan' });
  assert.ok(worn.location.includes('kq=ok'), `worn after the box was taken (${decodeURIComponent(worn.location)})`);
  const account = await ask('/tai-khoan');
  const wearing = account.text.match(/Đang mặc: <b>([^<]+)<\/b>/)?.[1];
  const money = account.text.match(/Ví: <b[^>]*>([^<]+)<\/b>/)?.[1];
  assert.ok(wearing === 'Ông già Noel' && money === '680$', `account: Santa worn, 1000 − 300 − 2 × 10 (${wearing}, ${money})`);
  assert.equal(await exit, 0, 'game exits cleanly');
  assert.ok(lines.some((l) => l === 'WORN skin-ong-gia-noel wardrobe=worn'), 'the wardrobe sees it worn');
  stack.close();
  fs.rmSync(TEMP, { recursive: true, force: true });
  console.log('store flow OK');
})().catch((e) => { console.error(e); process.exit(1); });
