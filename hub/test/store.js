// NEH School Store (store-nehschool.com) over real HTTP, with a stand-in game on /game that keeps a
// wallet, a wardrobe and orders like scripts/online/store_link.gd: node hub/test/store.js
process.env.NEH_PHONE_PORT ??= '0';
process.env.NEH_STORE_NO_NET = '1';
const http = require('http');
const assert = require('assert');
const WebSocket = require('ws');
const web = require('../web/server');
const sites = require('../web/sites');
const store = require('../web/store');

const STORE = 'store-nehschool.com';
let stack;
let jar = '';
function ask(host, path, { method = 'GET', form, keep = true } = {}) {
  const body = form ? new URLSearchParams(form).toString() : undefined;
  const headers = { host: `127.0.0.1:${stack.port}`, ...(host ? { 'x-fake-host': host } : {}), ...(jar ? { cookie: jar } : {}),
    ...(body ? { 'content-type': 'application/x-www-form-urlencoded', 'content-length': Buffer.byteLength(body) } : {}) };
  return new Promise((resolve, reject) => {
    const request = http.request({ host: '127.0.0.1', port: stack.port, path, method, headers }, (res) => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', (part) => { text += part; });
      res.on('end', () => {
        const set = res.headers['set-cookie']?.[0]?.split(';')[0];
        if (set && keep) jar = set;
        resolve({ status: res.statusCode, text, location: res.headers.location });
      });
    });
    request.on('error', reject);
    request.end(body);
  });
}

// The cloud as the game sees it: 300$, the default skin worn.
const wallet = { money: 300, counts: {}, equipped: 'skin-mac-dinh', orders: [], waiting: [] };
const ITEMS = [
  { id: 'skin-hoc-tro', name: 'Đồng phục nữ sinh', desc: 'Áo thun hồng.', kind: 'skin', price: 120, basePrice: 150, discountPct: 20, stock: -1 },
  { id: 'skin-tham-tu', name: 'Áo nhà điều tra', desc: 'Áo khoác dài.', kind: 'skin', price: 900, basePrice: 900, stock: -1, featured: true },
  { id: 'pin', name: 'Pin', desc: 'Thêm 50% pin.', kind: 'battery', price: 30, basePrice: 30, stock: -1 },
  { id: 'tram-sac', name: 'Trạm sạc dự phòng', desc: 'Hàng hiếm.', kind: 'charger', price: 44, basePrice: 55, stock: 2 },
];
const seen = [];
function buy(itemId, qty) {
  const item = ITEMS.find((entry) => entry.id === itemId);
  if (!item) return { itemId, qty, ok: false, message: 'Món này chưa bán.' };
  if (item.kind === 'skin' && wallet.counts[itemId]) return { itemId, qty: 1, ok: false, message: 'Đã có' };
  const total = item.price * qty;
  if (total > wallet.money) return { itemId, qty, ok: false, message: 'không đủ tiền' };
  wallet.money -= total;
  wallet.counts[itemId] = (wallet.counts[itemId] ?? 0) + qty;
  wallet.orders.unshift({ orderId: `o-${wallet.orders.length}`, itemId, itemName: item.name, qty, total, status: 'COMPLETED' });
  wallet.waiting.push(itemId);
  return { itemId, qty, ok: true, message: `${item.name} ×${qty}` };
}
function answer(message) {
  seen.push(message.type);
  switch (message.type) {
    case 'store_catalog':
      return { ok: true, items: [{ id: 'skin-mac-dinh', name: 'Học sinh NEH', kind: 'skin', price: 0 }, ...ITEMS], owned: Object.keys(wallet.counts), counts: wallet.counts, waiting: wallet.waiting,
        equipped: wallet.equipped, defaultSkin: 'skin-mac-dinh', money: wallet.money, name: 'hocsinh_test' };
    case 'store_checkout': {
      const lines = message.lines.map((line) => buy(line.itemId, line.qty));
      const bought = lines.filter((l) => l.ok).length;
      return { ok: bought === lines.length, message: `Đã mua ${bought}/${lines.length} món.`, lines, money: wallet.money };
    }
    case 'store_equip':
      if (wallet.waiting.includes(message.itemId)) return { ok: false, message: 'Đang được giao.' };
      if (message.itemId !== 'skin-mac-dinh' && !wallet.counts[message.itemId]) return { ok: false, message: 'Chưa có trang phục này.' };
      wallet.equipped = message.itemId;
      return { ok: true, message: 'Đã mặc.' };
    case 'store_orders':
      return { ok: true, orders: wallet.orders };
    default:
      return { ok: false };
  }
}

(async () => {
  stack = await web.start();
  assert.ok(sites.DOMAINS.includes(STORE), 'the store is one of the fake domains');
  assert.ok((await ask('gaaglu.com', '/search?q=skin%20nh%C3%A2n%20v%E1%BA%ADt')).text.includes(STORE), 'Gaaglu finds the store');
  for (const file of ['/hinh/shot-hero.jpg', '/hinh/skin-bac-bao-ve.png', '/font/grenze.ttf']) assert.equal((await ask(STORE, file)).status, 200, file);
  assert.equal((await ask(STORE, '/hinh/../server.js')).status, 404, 'only the store pictures are served');

  // No game, no network: the skins known here, nothing to buy.
  const away = await ask(STORE, '/');
  assert.ok(away.status === 200 && away.text.includes('Không thấy game đang chạy') && away.text.includes('Bộ sưu tập'), 'no game: the shop can still be browsed');
  const awayProduct = await ask(STORE, '/products/skin-tham-tu');
  assert.ok(awayProduct.text.includes('Mở game để mua') && !awayProduct.text.includes('action="/cart/add"'), 'and nothing can be bought');
  // The cloud's public list is used when the game is closed.
  const [, fed] = await store.render('GET', new URL(`https://${STORE}/collections/do-dung`), null, async () => null, { feed: async () => ITEMS });
  assert.ok(fed.includes('Trạm sạc dự phòng') && fed.includes('44$') && fed.includes('55$'), 'without the game, the public list gives prices');

  const game = new WebSocket(`ws://127.0.0.1:${stack.port}/game?token=${stack.token}`);
  await new Promise((resolve) => game.on('open', resolve));
  game.on('message', (data) => {
    const message = JSON.parse(data.toString());
    if (String(message.type).startsWith('store_')) game.send(JSON.stringify({ type: 'store_reply', id: message.id, ...answer(message) }));
  });

  const home = await ask(STORE, '/');
  assert.ok(home.text.includes('hocsinh_test') && home.text.includes('300$') && home.text.includes('Nổi bật') && home.text.includes('Đang giảm giá'), 'home: account, featured, sale');
  assert.ok(home.text.includes('Về trò chơi') && (await ask(STORE, '/pages/ve-tro-choi')).text.includes('Hành động'), 'the game is told about');
  assert.equal((await ask(STORE, '/skins')).location, '/collections/trang-phuc', 'the old skins page leads to the collection');

  const santa = await ask(STORE, '/products/skin-ong-gia-noel');
  assert.ok(santa.text.includes('Ông già Noel') && santa.text.includes('Giáng Sinh') && santa.text.includes('Sắp mở bán') && home.text.includes('Ông già Noel sắp về'), 'Santa: a coming-soon Christmas skin on the home page');
  assert.ok((await ask('gaaglu.com', '/search?q=noel')).text.includes('skin-ong-gia-noel'), 'Gaaglu finds Santa');
  const characters = await ask(STORE, '/collections/nhan-vat');
  for (const name of ['Ba Rô', 'Huna', 'Bơ Tồ', 'Bác bảo vệ', 'Cô Hoa']) assert.ok(characters.text.includes(name), `character: ${name}`);
  assert.ok(characters.text.includes('Sắp mở bán'), 'characters not sold yet are coming soon');
  const huna = await ask(STORE, '/products/huna');
  assert.ok(huna.text.includes('Ngoại hình') && huna.text.includes('Đồng phục nữ sinh') && huna.text.includes('Thêm vào giỏ'), 'a character is sold as the skin with its look');
  const guard = await ask(STORE, '/products/bac-bao-ve');
  assert.ok(guard.text.includes('Sắp mở bán') && !guard.text.includes('action="/cart/add"'), 'a coming-soon skin cannot be bought');
  const sale = await ask(STORE, '/collections/giam-gia');
  assert.ok(sale.text.includes('−20%') && sale.text.includes('150$') && !sale.text.includes('Áo nhà điều tra'), 'the sale collection: price struck through');
  const cheap = await ask(STORE, '/collections/tat-ca?sort=gia-tang');
  assert.ok(cheap.text.indexOf('<h3>Pin</h3>') < cheap.text.indexOf('<h3>Đồng phục nữ sinh</h3>'), 'sorting by price');
  assert.ok((await ask(STORE, '/search?q=bao%20ve')).text.includes('Bác bảo vệ'), 'the store search finds characters');
  assert.ok((await ask(STORE, '/products/skin-tham-tu')).text.includes('Thiếu 600$'), 'a skin too dear says by how much');

  // The cart: add, add again, update, a skin twice is one.
  const added = await ask(STORE, '/cart/add', { method: 'POST', form: { item: 'pin', qty: '2', go: 'cart' } });
  assert.ok(added.location.startsWith('/cart') && jar === 'gio=pin*2', `added to the cart (${jar})`);
  await ask(STORE, '/cart/add', { method: 'POST', form: { item: 'pin', qty: '1', go: 'cart' } });
  await ask(STORE, '/cart/add', { method: 'POST', form: { item: 'skin-hoc-tro', qty: '1', go: 'cart' } });
  await ask(STORE, '/cart/add', { method: 'POST', form: { item: 'tram-sac', qty: '5', go: 'cart' } });
  assert.equal(jar, 'gio=pin*3.skin-hoc-tro*1.tram-sac*5', 'the cart sums the same item');
  let cart = await ask(STORE, '/cart');
  assert.ok(cart.text.includes('Chỉ còn 2') && cart.text.includes('<span class="count">9</span>'), 'too many of a scarce item is flagged');
  await ask(STORE, '/cart/update', { method: 'POST', form: { item: 'tram-sac', qty: '2' } });
  await ask(STORE, '/cart/remove', { method: 'POST', form: { item: 'pin' } });
  assert.equal(jar, 'gio=skin-hoc-tro*1.tram-sac*2', 'update and remove');
  cart = await ask(STORE, '/cart');
  assert.ok(cart.text.includes('208$'), 'the total: 120 + 2 × 44');
  const checkout = await ask(STORE, '/checkout');
  assert.ok(checkout.text.includes('Thanh toán 208$') && checkout.text.includes('92$'), 'checkout: total and what is left');

  const paid = await ask(STORE, '/checkout', { method: 'POST', form: {} });
  assert.ok(paid.location.startsWith('/thank-you') && jar === 'gio=', `paid, the cart emptied (${jar})`);
  assert.equal(wallet.money, 92, 'the wallet paid');
  const thanks = await ask(STORE, paid.location);
  assert.ok(thanks.text.includes('Cảm ơn bạn!') && thanks.text.includes('Shipper đang tới') && thanks.text.includes('Đã mua 2/2 món'), 'thank-you: what was bought, the courier is coming');
  assert.ok(!thanks.text.includes('Mặc ngay'), 'a skin still in the box cannot be worn yet');
  const coming = await ask(STORE, '/products/skin-hoc-tro');
  assert.ok(coming.text.includes('Đang giao') && !coming.text.includes('Mặc trang phục này'), 'the product page says it is on its way');
  // The courier's box is taken in the game.
  wallet.waiting = [];

  // Buy now skips the cart; a skin owned is worn, not bought again.
  const now = await ask(STORE, '/cart/add', { method: 'POST', form: { item: 'pin', qty: '1', go: 'now' } });
  assert.equal(now.location, '/checkout?ngay=pin&sl=1', 'buy now goes to checkout with that item');
  const nowPaid = await ask(STORE, '/checkout', { method: 'POST', form: { ngay: 'pin', sl: '1' } });
  assert.ok(nowPaid.location.startsWith('/thank-you') && wallet.money === 62 && wallet.counts.pin === 1, 'bought now');
  const owned = await ask(STORE, '/products/skin-hoc-tro');
  assert.ok(owned.text.includes('Mặc trang phục này') && !owned.text.includes('Mua ngay'), 'a skin owned can be worn');
  const worn = await ask(STORE, '/tai-khoan/mac', { method: 'POST', form: { item: 'skin-hoc-tro', back: '/products/huna' } });
  assert.ok(worn.location.startsWith('/products/huna?kq=ok') && wallet.equipped === 'skin-hoc-tro', 'worn, back to the page it came from');
  const account = await ask(STORE, '/tai-khoan');
  assert.ok(account.text.includes('Tủ đồ') && account.text.includes('Đang mặc') && account.text.includes('Pin ×1') && account.text.includes('Trạm sạc dự phòng'), 'account: wardrobe, items, orders');

  const count = seen.length;
  assert.equal((await ask(STORE, '/cart/add', { method: 'POST', form: { item: '"><script>' } })).status, 400, 'odd item ids are refused');
  assert.equal((await ask(STORE, '/tai-khoan/mac', { method: 'POST', form: { item: 'pin' } })).status, 400, 'only skins are worn');
  const odd = await ask(STORE, '/tai-khoan/mac', { method: 'POST', form: { item: 'skin-hoc-tro', back: 'https://evil.example/' } });
  assert.ok(odd.location.startsWith('/tai-khoan?'), 'a foreign "back" is ignored');
  assert.ok(seen.length === count + 1, 'and odd requests never reach the game');
  const before = wallet.money;
  const plain = await ask(null, '/checkout', { method: 'POST', form: { ngay: 'pin', sl: '1' }, keep: false });
  assert.ok(wallet.money === before && plain.status !== 303, 'a page outside Cú Đêm (no fake host) cannot buy');

  game.close();
  stack.close();
  console.log('store OK');
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
