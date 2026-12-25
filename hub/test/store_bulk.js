// Many things bought at once on NEH School Store, skins and items of a match together, against the
// real game in Peter's house with the pretend wallet (NEH_STORE_DEMO=1): node hub/test/store_bulk.js
process.env.NEH_PHONE_PORT ??= '0';
process.env.NEH_STORE_NO_NET = '1';
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const assert = require('assert');
const web = require('../web/server');

const ROOT = path.join(__dirname, '..', '..');
const TEMP = fs.mkdtempSync(path.join(os.tmpdir(), 'neh-bulk-'));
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
const wallet = (text) => text.match(/class="wallet"[^>]*>[\s\S]*?<b>([^<]+)<\/b>/)?.[1];
const step = (text) => console.log('  ✓', text);

(async () => {
  // Where Godot keeps user:// for this project, for the "done" flag the game script waits on.
  const userDir = execFileSync('godot', ['--headless', '--path', ROOT, '--quit', '--script', 'tools/print_user_dir.gd'], { encoding: 'utf8' }).split('\n').find((l) => l.startsWith('USER '))?.slice(5).trim();
  stack = await web.start();
  fs.writeFileSync(SESSION, JSON.stringify({ port: stack.port, token: stack.token }));
  const lines = [];
  const godot = spawn('godot', ['--headless', '--path', ROOT, '--script', 'tools/validate_store_bulk.gd'], { env: { ...process.env, NEH_HUB_SESSION: SESSION, NEH_STORE_DEMO: '1' }, stdio: ['ignore', 'pipe', 'inherit'] });
  godot.stdout.on('data', (d) => { for (const l of d.toString().split('\n')) if (/^(READY|BOX|TAKEN)/.test(l)) { lines.push(l); console.log('  game:', l); } });
  const exit = new Promise((r) => godot.on('exit', r));
  for (let i = 0; i < 600 && !(stack.story.game && lines.includes('READY')); i++) await sleep(100);
  assert.ok(stack.story.game, 'the game is linked');
  assert.equal(wallet((await ask('/')).text), '1.000$', 'demo wallet 1000$');

  // 1. One cart, everything at once: three skins and four kinds of items (1000$ exactly).
  const cart = [['skin-ong-gia-noel', 1], ['skin-bo-to', 1], ['skin-bac-bao-ve', 1], ['pin', 3], ['so-cuu', 2], ['phan', 3], ['den-pin', 1]];
  for (const [item, qty] of cart) await ask('/cart/add', { item, qty: String(qty), go: 'cart' });
  // Too many of a scarce item: flagged, left out of the payment.
  await ask('/cart/add', { item: 'tram-sac', qty: '7', go: 'cart' });
  let page = await ask('/cart');
  assert.ok(page.text.includes('<span class="count">19</span>'), 'the cart counts 19 things');
  assert.ok(page.text.includes('Chỉ còn 5'), 'more chargers than in stock: flagged');
  assert.ok(/Tạm tính \(7 món\)<\/span>1\.000\$/.test(page.text), 'subtotal: 7 lines payable, 1000$');
  step('giỏ: 3 trang phục (Noel 300 + Bơ Tồ 180 + Bác bảo vệ 260) + pin ×3, sơ cứu ×2, phấn ×3, đèn pin, trạm sạc ×7 (quá kho) → tạm tính 1000$');
  const checkout = await ask('/checkout');
  assert.ok(checkout.text.includes('Thanh toán 1.000$') && checkout.text.includes('bỏ qua'), 'checkout: 1000$, the chargers skipped');
  const paid = await ask('/checkout', {});
  const thanks = await ask(paid.location);
  assert.ok(thanks.text.includes('Đã mua 7/7 món'), 'all seven lines bought');
  assert.ok(!paid.location.includes('tram-sac'), 'the chargers were not sent to the game');
  assert.ok(jar.startsWith('gio=tram-sac*'), `what was not bought stays in the cart (${jar})`);
  step('thanh toán: mua đủ 7/7 dòng, trạm sạc quá kho không gửi đi, vẫn nằm lại trong giỏ');
  assert.equal(wallet(thanks.text), '0$', 'the wallet is empty');

  // 2. One courier, one box with all of it.
  for (let i = 0; i < 300 && !lines.some((l) => l.startsWith('TAKEN')); i++) await sleep(100);
  const box = lines.find((l) => l.startsWith('BOX '))?.slice(4).split(',') ?? [];
  assert.deepEqual([...box].sort(), ['den-pin*1', 'pin*3', 'phan*3', 'skin-bac-bao-ve*1', 'skin-bo-to*1', 'skin-ong-gia-noel*1', 'so-cuu*2'].sort(), `one box with everything (${box})`);
  step(`shipper mang 1 hộp đủ 7 dòng: ${box.join(', ')}`);

  // 3. Owned now: skins can be worn, items counted.
  const account = await ask('/tai-khoan');
  for (const text of ['Ông già Noel', 'Bơ Tồ', 'Bác bảo vệ', 'Pin ×3', 'Sơ cứu ×2', 'Phấn ×3', 'Đèn pin ×1']) assert.ok(account.text.includes(text), `account has ${text}`);
  const worn = await ask('/tai-khoan/mac', { item: 'skin-bo-to', back: '/tai-khoan' });
  assert.ok(worn.location.includes('kq=ok'), 'a skin from the box can be worn');
  step('tài khoản: đủ 3 trang phục và đồ dùng (pin ×3, sơ cứu ×2, phấn ×3, đèn pin), mặc được Bơ Tồ');

  // 4. Buying again with an empty wallet, and a skin already owned.
  await ask('/cart/remove', { item: 'tram-sac' });
  await ask('/cart/add', { item: 'skin-ong-gia-noel', qty: '1', go: 'cart' });
  await ask('/cart/add', { item: 'pin', qty: '1', go: 'cart' });
  page = await ask('/cart');
  assert.ok(page.text.includes('Bạn đã có') && page.text.includes('Ví còn thiếu 30$'), 'owned skin flagged, wallet short by 30$');
  const broke = await ask('/checkout', {});
  const sorry = await ask(broke.location);
  assert.ok(sorry.text.includes('Chưa mua được') && sorry.text.includes('Không mua được'), 'nothing bought with an empty wallet');
  step('mua tiếp khi ví 0$: trang phục đã có bị đánh dấu, pin báo thiếu 30$, không mua được gì');

  // 5. A full cart: 12 different things at most.
  jar = '';
  for (const item of ['pin', 'so-cuu', 'phan', 'den-pin', 'tram-sac', 'skin-hoc-tro', 'skin-lop-truong', 'skin-phong-vien', 'skin-giao-vien', 'skin-thay-giao', 'skin-tham-tu', 'skin-ong-gia-noel']) await ask('/cart/add', { item, qty: '1', go: 'cart' });
  const full = await ask('/cart/add', { item: 'skin-bo-to', qty: '1', go: 'cart' });
  assert.ok(new URLSearchParams(full.location.split('?')[1]).get('tb').includes('tối đa 12 món') && jar.split('.').length === 12, 'a 13th line is refused with a word why, the cart keeps 12');
  step('giỏ đầy 12 món khác nhau: món thứ 13 bị từ chối kèm lời nhắn');

  fs.writeFileSync(path.join(userDir, 'store_bulk_done'), '1');
  assert.equal(await exit, 0, 'game exits cleanly');
  stack.close();
  fs.rmSync(TEMP, { recursive: true, force: true });
  console.log('store bulk OK');
})().catch((e) => { console.error(e); process.exit(1); });
