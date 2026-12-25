// NEH School Store (store-nehschool.com): the game's shop, laid out like an online store.
//   /                      home: banner, collections, featured, on sale, the game in short
//   /collections/<handle>  tat-ca, trang-phuc, nhan-vat, do-dung, giam-gia (?sort=)
//   /products/<handle>     an item, a skin or a character (a character is sold as its skin)
//   /cart, /checkout       the cart (cookie "gio") and paying with the wallet; /thank-you
//   /tai-khoan             account: wallet, wardrobe (wear a skin), recent orders
//   /search?q=, /pages/ve-tro-choi (the game: chapters, online, pictures, keys)
// The hub holds no account: every live page asks the game (WebSocket /game, store_* messages),
// which talks to the cloud shop with the player's own guest account (scripts/online/store_link.gd).
// Without the game the shop can still be browsed: the cloud's public list (`feed`), or the skins
// known here. About the game: README.md and scripts/game_progress.gd only, nothing new.
// Pictures: hub/assets/store (skins rendered by tools/capture_store_art.gd, game screenshots).
const fs = require('fs');
const path = require('path');
const { escape, fold } = require('./text');

const DOMAIN = 'store-nehschool.com';
const HOME = `https://${DOMAIN}/`;
const ART = path.join(__dirname, '..', 'assets', 'store');
const FONT = path.join(__dirname, '..', '..', 'assets', 'fonts', 'Grenze-Variable.ttf');
const DEFAULT_SKIN = 'skin-mac-dinh';
const MAX_QTY = 9;
const MAX_LINES = 12;
const ID = /^[a-z0-9-]{1,40}$/;
// The skins as the game names them (scripts/online/skins.gd), for pages shown without the game.
const SKIN_NAMES = {
  'skin-mac-dinh': 'Học sinh NEH', 'skin-hoc-tro': 'Đồng phục nữ sinh', 'skin-lop-truong': 'Áo lớp trưởng', 'skin-phong-vien': 'Áo cô phóng viên',
  'skin-giao-vien': 'Áo giáo viên mới', 'skin-thay-giao': 'Áo thầy dự bị', 'skin-tham-tu': 'Áo nhà điều tra', 'skin-bo-to': 'Bơ Tồ', 'skin-bac-bao-ve': 'Bác bảo vệ', 'skin-ong-gia-noel': 'Ông già Noel',
};
// Character skins the cloud does not sell yet (seed: docs/store_character_skins.json): shown as coming soon.
const COMING = [
  { id: 'skin-bo-to', name: 'Bơ Tồ', kind: 'skin', price: 180, desc: 'Sơ mi xanh xắn tay áo của Bơ Tồ, chủ quán Cà Phê Bến Sông.' },
  { id: 'skin-bac-bao-ve', name: 'Bác bảo vệ', kind: 'skin', price: 260, desc: 'Đồng phục bảo vệ Trường NEH: mũ kê-pi, cà vạt, quần túi hộp.' },
  { id: 'skin-ong-gia-noel', name: 'Ông già Noel', kind: 'skin', price: 300, season: true, desc: 'Bộ đồ đỏ, thắt lưng đen, mũ đỏ viền trắng và bộ râu bạc. Trang phục mùa Giáng Sinh.' },
];
// The people of the game and the skin that has their look (the looks in day_crowd.gd, town_story.gd).
const CHARACTERS = [
  { handle: 'ba-ro', name: 'Ba Rô', role: 'Nhóm bạn', skin: DEFAULT_SKIN },
  { handle: 'huna', name: 'Huna', role: 'Nhóm bạn', skin: 'skin-hoc-tro' },
  { handle: 'bo-to', name: 'Bơ Tồ', role: 'Nhóm bạn · chủ quán Cà Phê Bến Sông', skin: 'skin-bo-to' },
  { handle: 'bac-bao-ve', name: 'Bác bảo vệ', role: 'Trường NEH ban đêm', skin: 'skin-bac-bao-ve' },
  { handle: 'co-hoa', name: 'Cô Hoa', role: 'Bưu điện Bến Trầu', skin: 'skin-tham-tu' },
  { handle: 'ba-sau', name: 'Bà Sáu', role: 'Tiệm của Bà Sáu', skin: 'skin-phong-vien' },
  { handle: 'anh-phuc', name: 'Anh Phúc', role: 'Quán phở', skin: 'skin-lop-truong' },
  { handle: 'chi-mai', name: 'Chị Mai', role: 'Sạp chuối ở chợ', skin: 'skin-giao-vien' },
];
const COLLECTIONS = {
  'tat-ca': { title: 'Tất cả sản phẩm', text: 'Trang phục và đồ dùng cho NEH School Online.' },
  'trang-phuc': { title: 'Trang phục', text: 'Hiện ở sảnh chờ và dưới tên bạn trong trận.', art: 'skin-tham-tu.png' },
  'nhan-vat': { title: 'Nhân vật', text: 'Mặc như những người bạn gặp trong game.', art: 'skin-bac-bao-ve.png' },
  'do-dung': { title: 'Đồ dùng trong trận', text: 'Mang theo khi trốn bác bảo vệ tới 06:00.', icon: 'torch' },
  'giam-gia': { title: 'Đang giảm giá', text: 'Giá đổi theo đợt của cửa hàng.', icon: 'tag' },
};
const SORTS = { 'noi-bat': 'Nổi bật', 'gia-tang': 'Giá: thấp → cao', 'gia-giam': 'Giá: cao → thấp', ten: 'Tên A–Z' };
const CHAPTERS = [
  { title: 'Trở về', line: 'Căn nhà số 14, Hẻm 31', text: 'Peter dọn vào căn nhà mới ở Bến Trầu, 19:40 lên lầu đi ngủ.' },
  { title: 'Giấc mơ', line: 'Lẻn vào Trường NEH', text: 'Một ngày đi học, rồi 22:30 lẻn vào trường, tìm bằng chứng và trốn bác bảo vệ.' },
  { title: 'Tỉnh giấc', line: 'Chỉ là một giấc mơ?', text: '05:52 tỉnh dậy. Ra phố tự do: chơi caro, làm thêm, mua đồ cho đêm.' },
  { title: 'Hành động', line: 'Tấm ảnh cũ', text: 'Đêm duy nhất ở trường thật: tấm ảnh cũ, ô cửa trát xi măng, cây rìu, chiếc két sắt.' },
  { title: 'Sự thật', line: 'Sắp ra mắt', text: 'Chương cuối đang được làm.', locked: true },
];
const SHOTS = [
  { file: 'shot-class.jpg', text: 'Trên lớp: giáo viên gọi lên trả lời, đúng sai đều được giảng lại' },
  { file: 'shot-town.jpg', text: 'Khu phố Bến Trầu ban ngày: xe buýt, làm thêm, mua đồ' },
  { file: 'shot-night.jpg', text: 'Ban đêm trong trường: đèn pin, bằng chứng và bác bảo vệ' },
  { file: 'shot-online.jpg', text: 'Chơi mạng: tạo phòng, rủ bạn, chọn trang phục' },
];
const KEYS = [['WASD', 'Di chuyển'], ['Shift', 'Chạy'], ['C', 'Cúi, đi êm'], ['E', 'Nhặt, mở, nấp'], ['F', 'Đèn pin'], ['Space', 'Nín thở khi nấp'], ['J', 'Sổ điều tra'], ['Tab', 'Điện thoại']];
// Line icons for the items of a match (kind from the cloud shop), drawn on a 48 grid.
const ICONS = {
  torch: '<path d="M10 20h18l8-6v20l-8-6H10z"/><path d="M40 18l5-3M41 24h5M40 30l5 3"/>',
  battery: '<rect x="8" y="15" width="30" height="18" rx="3"/><path d="M38 21h4v6h-4M15 24h10M20 19v10"/>',
  charger: '<rect x="12" y="8" width="24" height="32" rx="4"/><path d="M26 15l-6 10h8l-6 10"/>',
  medicine: '<rect x="8" y="12" width="32" height="26" rx="4"/><path d="M18 12V8h12v4M24 18v14M17 25h14"/>',
  chalk: '<path d="M10 34l20-20 6 6-20 20H10z"/><path d="M26 18l6 6"/><path d="M8 42h14" opacity=".6"/>',
  camera: '<rect x="6" y="15" width="36" height="24" rx="4"/><path d="M17 15l3-5h8l3 5"/><circle cx="24" cy="27" r="7"/>',
  tape: '<circle cx="22" cy="24" r="13"/><circle cx="22" cy="24" r="5"/><path d="M35 24h8v6H32"/>',
  lockpick: '<circle cx="14" cy="24" r="6"/><path d="M20 24h22M34 24v6M39 24v4"/>',
  rope: '<path d="M14 10c10 0 10 8 0 8s-10 8 0 8 10 8 0 8"/><path d="M14 34v6M30 10l8 8M38 10l-8 8"/>',
  gloves: '<path d="M16 40V22l-4-8M16 22V10M22 22V8M28 22V10M34 26V16"/><path d="M16 40h18l2-14"/>',
  lens: '<circle cx="20" cy="20" r="11"/><path d="M28 28l12 12"/>',
  notebook: '<rect x="12" y="8" width="26" height="32" rx="3"/><path d="M12 14H8M12 22H8M12 30H8M19 16h12M19 22h12"/>',
  tag: '<path d="M8 24L24 8h14v14L22 38z"/><circle cx="32" cy="14" r="3"/>',
  box: '<path d="M8 16l16-8 16 8v18l-16 8-16-8z"/><path d="M8 16l16 8 16-8M24 24v18"/>',
};
const TINTS = ['#2b4a56', '#3a3550', '#2f4a3c', '#4a3a2c', '#2c3c52', '#47323a'];

const STYLE = `
@font-face{font-family:Grenze;src:url(/font/grenze.ttf) format("truetype");font-weight:100 900}
:root{--bg:#0c171c;--ink:#e9eef3;--dim:#9fb0c0;--panel:#14242c;--panel2:#1b313b;--line:#2b4652;--teal:#3fb6a8;--gold:#e8c36a;--bad:#e0705f;--sale:#e4685a}
*{box-sizing:border-box}body{margin:0;font:15px/1.55 "Segoe UI",Roboto,Arial,sans-serif;color:var(--ink);background:var(--bg)}
a{color:inherit;text-decoration:none}h1,h2,h3,.brand,.price{font-family:Grenze,Georgia,serif;font-weight:600;letter-spacing:.2px}
.bar{background:var(--teal);color:#06231f;text-align:center;font-size:13px;font-weight:600;padding:6px 12px}
header{position:sticky;top:0;z-index:5;background:#0c171cf2;backdrop-filter:blur(6px);border-bottom:1px solid var(--line)}
.wrap{max-width:1180px;margin:0 auto;padding:0 24px}
.top{display:flex;align-items:center;gap:20px;height:64px}
.brand{font-size:26px;white-space:nowrap}.brand span{color:var(--teal)}
form.find{flex:1;max-width:420px;margin-left:auto}form.find input{width:100%;font:inherit;color:var(--ink);background:var(--panel);border:1px solid var(--line);border-radius:22px;padding:9px 16px;outline:0}
form.find input:focus{border-color:var(--teal)}
.icons{display:flex;gap:6px;align-items:center}.icons a{display:flex;align-items:center;gap:6px;padding:7px 10px;border-radius:10px;color:var(--dim);font-size:14px;position:relative}.icons a:hover{background:var(--panel);color:var(--ink)}
.icons svg{width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.8}.count{position:absolute;top:1px;right:1px;background:var(--gold);color:#2a1e00;font-size:11px;font-weight:700;border-radius:9px;min-width:18px;height:18px;display:grid;place-items:center;padding:0 4px}
.wallet{color:var(--ink)!important}.wallet b{color:var(--gold)}
nav.cats{display:flex;gap:22px;height:40px;align-items:center;font-size:14px}nav.cats a{color:var(--dim);border-bottom:2px solid transparent;padding:9px 0}nav.cats a:hover,nav.cats a.on{color:var(--ink);border-color:var(--teal)}
nav.cats .hot{color:var(--sale)}
main{padding-bottom:60px}
.hero{position:relative;overflow:hidden;min-height:440px;display:flex;align-items:center;background:#000 center/cover}
.hero:after{content:"";position:absolute;inset:0;background:linear-gradient(90deg,#0c171cf0 0%,#0c171cb0 45%,#0c171c30 100%)}
.hero .wrap{position:relative;z-index:1;width:100%}.hero .in{max-width:560px}
.kicker{font-size:12px;letter-spacing:2px;text-transform:uppercase;color:var(--gold)}
.hero h1{font-size:58px;line-height:1;margin:8px 0 14px}.hero p{font-size:17px;color:#d5dee6;margin:0 0 24px}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;font:600 15px/1 "Segoe UI",Roboto,Arial,sans-serif;border:0;border-radius:10px;padding:13px 20px;cursor:pointer;background:var(--teal);color:#06231f}
.btn:hover{filter:brightness(1.08)}.btn.alt{background:#ffffff14;color:var(--ink);border:1px solid #ffffff30}.btn.dark{background:var(--panel2);color:var(--ink);border:1px solid var(--line)}
.btn.gold{background:var(--gold);color:#2a1e00}.btn:disabled{background:#26363d;color:#6f8290;cursor:default;border-color:transparent;filter:none}.btn.wide{width:100%}
.btn+.btn{margin-left:8px}
section{margin-top:52px}.head{display:flex;align-items:flex-end;justify-content:space-between;gap:16px;margin-bottom:16px}
.head h2{font-size:32px;margin:0;line-height:1}.head p{margin:6px 0 0;color:var(--dim)}.head a{color:var(--teal);font-size:14px;white-space:nowrap}
.trust{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-top:26px}
.trust div{background:var(--panel);border:1px solid var(--line);border-radius:12px;padding:12px 16px;font-size:14px;color:#c3cfd9}.trust b{display:block;color:var(--ink);font-size:15px}
.cols{display:grid;grid-template-columns:repeat(4,1fr);gap:14px}
.col{position:relative;border-radius:16px;overflow:hidden;height:220px;border:1px solid var(--line);background:radial-gradient(ellipse at 70% 90%,#2c4b57,#14242c 70%);display:flex;align-items:flex-end;padding:16px}
.col img{position:absolute;right:-6px;bottom:-30px;height:250px}.col svg{position:absolute;right:16px;top:20px;width:110px;height:110px;fill:none;stroke:#9ff0de;stroke-width:1.6;opacity:.8}
.col div{position:relative}.col h3{margin:0;font-size:26px;line-height:1}.col small{color:var(--dim)}
.col:hover{border-color:var(--teal)}
.grid{display:grid;grid-template-columns:repeat(4,1fr);gap:16px}
.card{display:flex;flex-direction:column;background:var(--panel);border:1px solid var(--line);border-radius:16px;overflow:hidden;transition:transform .15s,border-color .15s}
.card:hover{transform:translateY(-3px);border-color:#3e6878}
.pic{position:relative;height:240px;display:flex;align-items:flex-end;justify-content:center;background:radial-gradient(ellipse at 50% 88%,#2c4b57 0%,#16282f 62%)}
.pic img{height:232px}.pic svg{width:120px;height:120px;margin:auto;fill:none;stroke:#cfe9e4;stroke-width:1.6}
.badges{position:absolute;top:10px;left:10px;display:flex;gap:6px;flex-wrap:wrap}
.badge{font-size:11.5px;font-weight:600;border-radius:9px;padding:3px 8px;background:#0c171cd0;border:1px solid var(--line)}
.badge.sale{background:var(--sale);border-color:var(--sale);color:#fff}.badge.on{color:#9ff0de;border-color:var(--teal)}.badge.soon{color:var(--gold);border-color:#7a6430}.badge.hot{color:#2a1e00;background:var(--gold);border-color:var(--gold)}
.info{padding:12px 14px 14px;display:flex;flex-direction:column;gap:4px;flex:1}
.info small{color:var(--dim);font-size:12.5px}.info h3{margin:0;font-size:21px;line-height:1.15}
.prices{display:flex;align-items:baseline;gap:8px;margin-top:auto;padding-top:6px}.price{font-size:23px;color:var(--gold);line-height:1}
.was{color:var(--dim);text-decoration:line-through;font-size:14px}.free{color:#9ff0de}
.toolbar{display:flex;justify-content:space-between;align-items:center;gap:12px;margin:22px 0 16px;flex-wrap:wrap}
.chips{display:flex;gap:8px;flex-wrap:wrap}.chips a{border:1px solid var(--line);border-radius:18px;padding:6px 13px;font-size:13.5px;color:var(--dim)}.chips a.on,.chips a:hover{color:var(--ink);border-color:var(--teal);background:var(--panel)}
select{font:inherit;color:var(--ink);background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:8px 10px}
.crumbs{font-size:13px;color:var(--dim);margin:22px 0 10px}.crumbs a:hover{color:var(--ink)}
.title{font-size:46px;margin:0;line-height:1}.lead{color:var(--dim);margin:8px 0 0}
.product{display:grid;grid-template-columns:1.05fr 1fr;gap:36px;margin-top:8px}
.stage{border-radius:20px;border:1px solid var(--line);background:radial-gradient(ellipse at 50% 85%,#30525f 0%,#14242c 65%);height:560px;display:flex;align-items:flex-end;justify-content:center;position:relative}
.stage img{height:540px}.stage svg{width:220px;height:220px;margin:auto;fill:none;stroke:#cfe9e4;stroke-width:1.4}
.buy h1{font-size:48px;margin:6px 0 4px;line-height:1}.buy .role{color:var(--teal);font-size:14px}
.buy .prices{padding:10px 0 4px}.buy .price{font-size:36px}.save{background:var(--sale);color:#fff;font-size:12px;font-weight:700;border-radius:8px;padding:3px 8px}
.buy p.desc{color:#c3cfd9;font-size:15.5px}.facts{list-style:none;padding:0;margin:16px 0;border-top:1px solid var(--line)}
.facts li{display:flex;justify-content:space-between;padding:9px 0;border-bottom:1px solid var(--line);font-size:14px}.facts span{color:var(--dim)}
.qty{display:flex;align-items:center;gap:10px;margin:14px 0}.qty input{width:70px;font:inherit;color:var(--ink);background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:9px;text-align:center}
.actions{display:flex;gap:10px;flex-wrap:wrap}.actions form{flex:1;min-width:180px}
.note{border-radius:12px;padding:12px 16px;margin:18px 0;background:var(--panel);border:1px solid var(--line);border-left:5px solid var(--teal)}
.note.bad{border-left-color:var(--bad)}.note.soon{border-left-color:var(--gold)}.note p{margin:4px 0 0;color:var(--dim)}
.layout{display:grid;grid-template-columns:1fr 360px;gap:28px;align-items:start}
.lines{background:var(--panel);border:1px solid var(--line);border-radius:16px}
.line{display:grid;grid-template-columns:84px 1fr auto auto;gap:16px;align-items:center;padding:14px 16px;border-bottom:1px solid var(--line)}.line:last-child{border-bottom:0}
.thumb{width:84px;height:84px;border-radius:12px;background:radial-gradient(ellipse at 50% 90%,#2c4b57,#16282f 70%);display:flex;align-items:flex-end;justify-content:center;overflow:hidden}
.thumb img{height:80px}.thumb svg{width:44px;height:44px;margin:auto;fill:none;stroke:#cfe9e4;stroke-width:1.8}
.line h3{margin:0;font-size:20px}.line small{color:var(--dim)}.line form{display:flex;gap:6px;align-items:center}
.line input{width:54px;font:inherit;color:var(--ink);background:var(--bg);border:1px solid var(--line);border-radius:8px;padding:6px;text-align:center}
.link{background:none;border:0;color:var(--dim);font:inherit;font-size:13px;cursor:pointer;text-decoration:underline}
.summary{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:18px;position:sticky;top:120px}
.summary h3{margin:0 0 10px;font-size:24px}.row{display:flex;justify-content:space-between;padding:6px 0;font-size:14.5px}.row span{color:var(--dim)}
.row.total{border-top:1px solid var(--line);margin-top:6px;padding-top:12px;font-size:17px}.row.total b{font-family:Grenze,Georgia,serif;font-size:26px;color:var(--gold)}
.short{color:var(--bad)}
.empty{text-align:center;padding:60px 20px;background:var(--panel);border:1px solid var(--line);border-radius:16px}.empty h2{font-size:32px;margin:0 0 8px}
.steps{display:flex;gap:8px;font-size:13px;color:var(--dim);margin:20px 0 4px}.steps b{color:var(--ink)}
table.orders{width:100%;border-collapse:collapse;font-size:14px}.orders th,.orders td{text-align:left;padding:10px 12px;border-bottom:1px solid var(--line)}.orders th{color:var(--dim);font-weight:600}
.ok{color:#9ff0de}.fail{color:var(--bad)}
.tiles{display:grid;grid-template-columns:repeat(3,1fr);gap:14px}.tile{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:18px}.tile h3{margin:0 0 6px;font-size:22px;color:var(--teal)}.tile p{margin:0;color:#c3cfd9}
.chapters{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;counter-reset:ch}
.chapter{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:14px}.chapter:before{counter-increment:ch;content:"Chương " counter(ch);font-size:11.5px;color:var(--gold);text-transform:uppercase;letter-spacing:1px}
.chapter h3{margin:2px 0 0;font-size:22px}.chapter i{display:block;color:var(--dim);font-size:13px;margin-bottom:6px}.chapter p{margin:0;font-size:13.5px;color:#c3cfd9}.chapter.locked{opacity:.55;border-style:dashed}
.gallery{display:grid;grid-template-columns:repeat(2,1fr);gap:14px}.gallery figure{margin:0;background:var(--panel);border:1px solid var(--line);border-radius:14px;overflow:hidden}
.gallery img{display:block;width:100%;aspect-ratio:16/9;object-fit:cover}.gallery figcaption{padding:10px 14px;font-size:13.5px;color:#c3cfd9}
.keys{display:grid;grid-template-columns:repeat(4,1fr);gap:10px}.key{background:var(--panel);border:1px solid var(--line);border-radius:12px;padding:10px 12px;display:flex;gap:10px;align-items:center}
kbd{font:600 13px/1 ui-monospace,Menlo,Consolas,monospace;background:var(--bg);border:1px solid var(--line);border-bottom-width:3px;border-radius:7px;padding:6px 8px;min-width:46px;text-align:center}
.promo{display:grid;grid-template-columns:1.1fr 1fr;gap:24px;align-items:center;background:var(--panel);border:1px solid var(--line);border-radius:20px;overflow:hidden}
.promo img{width:100%;height:100%;object-fit:cover;display:block}.promo>div{padding:28px}.promo h2{font-size:36px;margin:0 0 10px;line-height:1}.promo p{color:#c3cfd9}
footer{margin-top:40px;border-top:1px solid var(--line);color:var(--dim);font-size:13px}footer .wrap{display:grid;grid-template-columns:2fr 1fr 1fr;gap:20px;padding:26px 24px}
footer b{display:block;color:var(--ink);font-size:14px;margin-bottom:6px}footer a{display:block;padding:2px 0}footer a:hover{color:var(--ink)}
@media (max-width:980px){.grid,.cols,.keys{grid-template-columns:repeat(2,1fr)}.product,.layout,.promo,.gallery{grid-template-columns:1fr}.chapters{grid-template-columns:repeat(2,1fr)}.tiles,.trust{grid-template-columns:1fr}.hero h1{font-size:42px}form.find{display:none}}
`;

const svg = (body, cls = '') => `<svg viewBox="0 0 48 48"${cls ? ` class="ico-${cls}"` : ''} aria-hidden="true">${body}</svg>`;
const UI = {
  cart: '<path d="M6 8h5l4 22h22l4-15H14"/><circle cx="18" cy="38" r="2.5"/><circle cx="34" cy="38" r="2.5"/>',
  user: '<circle cx="24" cy="17" r="8"/><path d="M8 42c2-9 9-13 16-13s14 4 16 13"/>',
};
const money = (value) => `${Number(value).toLocaleString('vi-VN')}$`;
const skinArt = (id) => `/hinh/${SKIN_NAMES[id] ? id : DEFAULT_SKIN}.png`;

// --- The catalog --------------------------------------------------------------------------------

// Every product of the shop: the cloud's items (live from the game, or its public list), the
// coming-soon skins, and the characters (each one sold as the skin with its look).
function catalog(source) {
  const live = source.live;
  const items = (source.items ?? []).filter((item) => item && ID.test(String(item.id)));
  if (!items.some((item) => item.id === DEFAULT_SKIN)) items.unshift({ id: DEFAULT_SKIN, name: SKIN_NAMES[DEFAULT_SKIN], kind: 'skin', price: 0, desc: 'Trang phục mặc định, ai cũng có.' });
  const counts = source.counts ?? Object.fromEntries((source.owned ?? []).map((id) => [id, 1]));
  // Bought but still in the courier's box (scripts/online/store_deliveries.gd): not worn yet.
  const waiting = new Set(Array.isArray(source.waiting) ? source.waiting : []);
  const products = items.map((item, index) => {
    const price = Math.max(0, Number(item.price ?? 0));
    const base = Math.max(price, Number(item.basePrice ?? price));
    const stock = Number(item.stock ?? -1);
    return {
      handle: String(item.id), itemId: String(item.id), name: String(item.name || SKIN_NAMES[item.id] || item.id), desc: String(item.desc ?? ''),
      kind: String(item.kind ?? ''), skin: item.kind === 'skin', price, base, priced: source.priced !== false,
      off: base > price ? Math.round((1 - price / base) * 100) : 0, featured: Boolean(item.featured), stock: stock < 0 ? -1 : stock,
      owned: item.id === DEFAULT_SKIN ? 1 : Number(counts[item.id] ?? 0), order: index, live, soon: false, waiting: waiting.has(item.id),
    };
  });
  for (const soon of COMING) {
    if (!products.some((p) => p.itemId === soon.id)) products.push({ ...soon, handle: soon.id, itemId: soon.id, skin: true, base: soon.price, off: 0, featured: false, stock: -1, owned: 0, order: products.length, live, soon: true, priced: true, waiting: false });
  }
  const bySkin = Object.fromEntries(products.map((p) => [p.itemId, p]));
  const people = CHARACTERS.filter((c) => bySkin[c.skin]).map((c) => ({ ...bySkin[c.skin], handle: c.handle, name: c.name, role: c.role, character: true, skinName: bySkin[c.skin].name }));
  return { products, people, bySkin, live, demo: Boolean(source.demo), equipped: source.equipped ?? '', money: Number(source.money ?? 0), name: String(source.name ?? '') };
}

function find(shop, handle) {
  return shop.products.find((p) => p.handle === handle) ?? shop.people.find((p) => p.handle === handle);
}

function inCollection(shop, handle) {
  switch (handle) {
    case 'trang-phuc': return shop.products.filter((p) => p.skin);
    case 'nhan-vat': return shop.people;
    case 'do-dung': return shop.products.filter((p) => !p.skin);
    case 'giam-gia': return shop.products.filter((p) => p.off > 0);
    default: return shop.products;
  }
}

function sorted(list, sort) {
  const copy = [...list];
  if (sort === 'gia-tang') copy.sort((a, b) => a.price - b.price);
  else if (sort === 'gia-giam') copy.sort((a, b) => b.price - a.price);
  else if (sort === 'ten') copy.sort((a, b) => a.name.localeCompare(b.name, 'vi'));
  else copy.sort((a, b) => (b.featured - a.featured) || (b.off - a.off) || (a.soon - b.soon) || (a.order - b.order));
  return copy;
}

// --- The cart (cookie "gio": "id*qty.id*qty") ---------------------------------------------------

function readCart(cookie = '') {
  const raw = String(cookie).split(/;\s*/).find((part) => part.startsWith('gio='))?.slice(4) ?? '';
  const lines = [];
  for (const part of raw.split('.')) {
    const [id, qty] = part.split('*');
    if (ID.test(id ?? '') && !lines.some((l) => l.itemId === id)) lines.push({ itemId: id, qty: Math.min(MAX_QTY, Math.max(1, Number.parseInt(qty, 10) || 1)) });
  }
  return lines.slice(0, MAX_LINES);
}
const cartCookie = (lines) => ({ 'set-cookie': `gio=${lines.map((l) => `${l.itemId}*${l.qty}`).join('.')}; Path=/; HttpOnly; SameSite=Lax` });

// The cart against the catalog: what can be bought now, its total.
function priced(shop, lines) {
  const rows = lines.map((line) => {
    const product = shop.bySkin[line.itemId] ?? shop.products.find((p) => p.itemId === line.itemId);
    if (!product) return null;
    const qty = product.skin ? 1 : line.qty;
    let problem = '';
    if (product.soon) problem = 'Sắp mở bán';
    else if (product.skin && product.owned) problem = 'Bạn đã có';
    else if (product.stock === 0) problem = 'Hết hàng';
    else if (product.stock > 0 && qty > product.stock) problem = `Chỉ còn ${product.stock}`;
    return { product, qty, total: product.price * qty, problem };
  }).filter(Boolean);
  const total = rows.filter((r) => !r.problem).reduce((sum, r) => sum + r.total, 0);
  return { rows, total, buyable: rows.filter((r) => !r.problem) };
}

// --- Pieces -------------------------------------------------------------------------------------

function visual(product, size = 'card') {
  if (product.skin) return `<img src="${skinArt(product.itemId)}" alt="">`;
  return svg(ICONS[product.kind] ?? ICONS.box, size);
}

function priceTag(product) {
  if (!product.priced) return '<div class="prices"><span class="was">Mở game để xem giá</span></div>';
  if (product.price === 0) return '<div class="prices"><span class="price free">Miễn phí</span></div>';
  return `<div class="prices"><span class="price">${money(product.price)}</span>${product.off ? `<span class="was">${money(product.base)}</span>` : ''}</div>`;
}

function badges(product, shop) {
  const out = [];
  if (product.season) out.push('<span class="badge sale">Giáng Sinh</span>');
  if (product.soon) out.push('<span class="badge soon">Sắp mở bán</span>');
  if (product.off) out.push(`<span class="badge sale">−${product.off}%</span>`);
  if (product.featured) out.push('<span class="badge hot">Nổi bật</span>');
  if (product.waiting && shop.live) out.push('<span class="badge soon">Đang giao</span>');
  else if (product.skin && product.itemId === shop.equipped) out.push('<span class="badge on">Đang mặc</span>');
  else if (product.owned && shop.live) out.push(`<span class="badge on">${product.skin ? 'Đã có' : `Đang có ${product.owned}`}</span>`);
  if (product.stock === 0) out.push('<span class="badge">Hết hàng</span>');
  return out.length ? `<div class="badges">${out.join('')}</div>` : '';
}

function card(product, shop) {
  const sub = product.character ? product.role : product.skin ? 'Trang phục' : 'Đồ dùng trong trận';
  return `<a class="card" href="/products/${product.handle}"><div class="pic">${badges(product, shop)}${visual(product)}</div>
<div class="info"><small>${escape(sub)}</small><h3>${escape(product.name)}</h3>${product.character && product.skinName !== product.name ? `<small>Ngoại hình: ${escape(product.skinName)}</small>` : ''}${priceTag(product)}</div></a>`;
}

const grid = (list, shop) => `<div class="grid">${list.map((p) => card(p, shop)).join('')}</div>`;

function layout(shop, cart, title, body, active = '') {
  const nav = [['/', 'Trang chủ', 'home'], ['/collections/trang-phuc', 'Trang phục', 'trang-phuc'], ['/collections/nhan-vat', 'Nhân vật', 'nhan-vat'],
    ['/collections/do-dung', 'Đồ dùng', 'do-dung'], ['/collections/giam-gia', 'Giảm giá', 'giam-gia'], ['/pages/ve-tro-choi', 'Về trò chơi', 'about']]
    .map(([href, label, id]) => `<a href="${href}" class="${active === id ? 'on' : ''}${id === 'giam-gia' ? ' hot' : ''}">${label}</a>`).join('');
  const count = cart.reduce((sum, l) => sum + l.qty, 0);
  const account = shop.live ? `<a class="wallet" href="/tai-khoan">${svg(UI.user)}${escape(shop.name)} · <b>${money(shop.money)}</b></a>` : `<a href="/tai-khoan">${svg(UI.user)}Tài khoản</a>`;
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><title>${escape(title)}</title><style>${STYLE}</style></head><body>
${shop.demo ? '<div class="bar" style="background:var(--gold);color:#2a1e00">Chế độ thử (NEH_STORE_DEMO): ví giả 1000$, đủ mọi trang phục. Không đụng tới tài khoản thật.</div>' : '<div class="bar">Mua bằng ví NEH School Online · Shipper Siêu Siêu Tốc giao tận nơi trong game · Không dùng tiền thật</div>'}
<header><div class="wrap"><div class="top"><a class="brand" href="/">NEH <span>Store</span></a>
<form class="find" action="/search"><input name="q" placeholder="Tìm trang phục, nhân vật, đồ dùng…"></form>
<div class="icons">${account}<a href="/cart" aria-label="Giỏ hàng">${svg(UI.cart)}Giỏ hàng${count ? `<span class="count">${count}</span>` : ''}</a></div></div>
<nav class="cats">${nav}</nav></div></header>
<main>${body}</main>
<footer><div class="wrap"><div><b>NEH School Store</b>Cửa hàng của NEH School, trò chơi giải đố, điều tra góc nhìn thứ nhất. Mọi người, địa danh và trang web trong game đều hư cấu. Tiền trong ví là tiền của NEH School Online.</div>
<div><b>Cửa hàng</b><a href="/collections/tat-ca">Tất cả sản phẩm</a><a href="/collections/trang-phuc">Trang phục</a><a href="/collections/nhan-vat">Nhân vật</a><a href="/collections/do-dung">Đồ dùng</a></div>
<div><b>Trò chơi</b><a href="/pages/ve-tro-choi">Về NEH School</a><a href="/pages/ve-tro-choi#chuong">Các chương</a><a href="/pages/ve-tro-choi#choi-mang">Chơi mạng</a><a href="/tai-khoan">Tài khoản</a></div></div></footer></body></html>`;
}

function offlineNote(shop, why) {
  if (shop.live) return '';
  return `<div class="note bad"><b>${escape(why || 'Không thấy game đang chạy.')}</b><p>Bạn vẫn xem được hàng. Muốn mua, mặc trang phục hay xem ví: mở NEH School, vào một chương bất kỳ, rồi tải lại trang.</p></div>`;
}

function notice(url) {
  const result = url.searchParams.get('kq');
  if (!result) return '';
  return `<div class="note${result === 'ok' ? '' : ' bad'}"><b>${escape(String(url.searchParams.get('tb') ?? '').slice(0, 200))}</b></div>`;
}

// --- Pages --------------------------------------------------------------------------------------

function homePage(shop, cart, why) {
  const featured = sorted(shop.products.filter((p) => !p.soon), 'noi-bat').slice(0, 8);
  const sale = shop.products.filter((p) => p.off > 0).slice(0, 4);
  const tiles = ['trang-phuc', 'nhan-vat', 'do-dung', 'giam-gia'].map((h) => {
    const c = COLLECTIONS[h];
    const art = c.art ? `<img src="/hinh/${c.art}" alt="">` : svg(ICONS[c.icon]);
    return `<a class="col" href="/collections/${h}">${art}<div><h3>${c.title}</h3><small>${inCollection(shop, h).length} sản phẩm</small></div></a>`;
  }).join('');
  return layout(shop, cart, 'NEH School Store', `
<div class="hero" style="background-image:url(/hinh/shot-hero.jpg)"><div class="wrap"><div class="in"><div class="kicker">NEH School Online</div><h1>Mặc gì đêm nay?</h1>
<p>Trang phục cho nhân vật của bạn và đồ dùng để trốn bác bảo vệ tới 06:00. Thanh toán bằng ví trong game, mặc ngay ở trận sau.</p>
<a class="btn" href="/collections/trang-phuc">Xem trang phục</a><a class="btn alt" href="/collections/nhan-vat">Bộ sưu tập Nhân vật</a></div></div></div>
<div class="wrap">${offlineNote(shop, why)}
<div class="trust"><div><b>Giao tận nơi trong game</b>Vài giây sau khi thanh toán, shipper mang hộp tới chỗ Peter. Nhận hộp là có.</div><div><b>Ví trong game</b>Trả bằng tiền của NEH School Online, không phải tiền thật.</div><div><b>Đổi trang phục bất cứ lúc nào</b>Ở đây, ở tủ đồ trong nhà Peter, hoặc trong Cửa hàng của game.</div></div>
<section><div class="promo" style="grid-template-columns:1fr 280px"><div><div class="kicker">Mùa Giáng Sinh</div><h2>Ông già Noel sắp về NEH</h2>
<p>Bộ đồ đỏ, mũ viền trắng và bộ râu bạc cho nhân vật của bạn. Xem trước ngay trong tủ đồ ở nhà Peter.</p><a class="btn gold" href="/products/skin-ong-gia-noel">Xem trang phục</a></div>
<div class="pic" style="height:300px"><img src="/hinh/skin-ong-gia-noel.png" alt="" style="height:290px"></div></div></section>
<section><div class="head"><div><h2>Bộ sưu tập</h2></div><a href="/collections/tat-ca">Tất cả sản phẩm →</a></div><div class="cols">${tiles}</div></section>
<section><div class="head"><div><h2>Nổi bật</h2><p>Những món được chọn nhiều ở sảnh chờ.</p></div><a href="/collections/tat-ca">Xem tất cả →</a></div>${grid(featured, shop)}</section>
<section><div class="head"><div><h2>Nhân vật</h2><p>Mặc như những người bạn gặp trong game: nhóm bạn, người ở Bến Trầu, và cả bác bảo vệ.</p></div><a href="/collections/nhan-vat">Cả bộ sưu tập →</a></div>${grid(shop.people.slice(0, 4), shop)}</section>
${sale.length ? `<section><div class="head"><div><h2>Đang giảm giá</h2><p>Giá đổi theo đợt của cửa hàng.</p></div><a href="/collections/giam-gia">Xem thêm →</a></div>${grid(sale, shop)}</section>` : ''}
<section><div class="promo"><img src="/hinh/shot-night.jpg" alt=""><div><div class="kicker">Về trò chơi</div><h2>NEH School</h2>
<p>Trò chơi giải đố, điều tra góc nhìn thứ nhất. Một nhóm bạn lần theo những chuyện Trường THPT NEH chôn giấu: ban đêm lẻn vào trường, ban ngày tra cứu trên web. Không ma, không máu me.</p>
<a class="btn dark" href="/pages/ve-tro-choi">Các chương và chơi mạng</a></div></div></section></div>`, 'home');
}

function collectionPage(shop, cart, handle, url, why) {
  const c = COLLECTIONS[handle];
  const sort = SORTS[url.searchParams.get('sort')] ? url.searchParams.get('sort') : 'noi-bat';
  const list = sorted(inCollection(shop, handle), sort);
  const chips = Object.entries(COLLECTIONS).map(([h, v]) => `<a href="/collections/${h}" class="${h === handle ? 'on' : ''}">${v.title} (${inCollection(shop, h).length})</a>`).join('');
  const options = Object.entries(SORTS).map(([k, v]) => `<option value="${k}"${k === sort ? ' selected' : ''}>${v}</option>`).join('');
  return layout(shop, cart, `${c.title} · NEH School Store`, `<div class="wrap">
<div class="crumbs"><a href="/">Trang chủ</a> / ${c.title}</div><h1 class="title">${c.title}</h1><p class="lead">${c.text}</p>${offlineNote(shop, why)}
<div class="toolbar"><div class="chips">${chips}</div><form><select name="sort" onchange="this.form.submit()">${options}</select><noscript><button class="btn dark">Sắp xếp</button></noscript></form></div>
${list.length ? grid(list, shop) : '<div class="empty"><h2>Chưa có sản phẩm</h2><p>Quay lại sau nhé.</p></div>'}</div>`, handle);
}

function productActions(product, shop, back) {
  const hidden = `<input type="hidden" name="item" value="${escape(product.itemId)}"><input type="hidden" name="back" value="${escape(back)}">`;
  if (product.soon) return `<div class="note soon"><b>Sắp mở bán</b><p>Trang phục này sẽ có ở cửa hàng NEH School Online trong đợt tới, giá dự kiến ${money(product.price)}. Bạn đã có thể xem trước trong tủ đồ ở nhà Peter.</p></div><button class="btn wide" disabled>Sắp mở bán</button>`;
  if (!shop.live) return '<button class="btn wide" disabled>Mở game để mua</button>';
  if (product.skin && product.waiting) return '<div class="note soon"><b>Đang giao</b><p>Shipper Siêu Siêu Tốc đang mang hộp tới chỗ bạn trong game. Nhận hàng rồi mới mặc được.</p></div><button class="btn wide" disabled>Đang giao</button>';
  if (product.skin && product.itemId === shop.equipped) return '<button class="btn wide" disabled>Đang mặc</button>';
  if (product.skin && product.owned) return `<form method="post" action="/tai-khoan/mac">${hidden}<button class="btn wide">Mặc trang phục này</button></form>`;
  if (product.stock === 0) return '<button class="btn wide" disabled>Hết hàng</button>';
  const qty = product.skin ? '<input type="hidden" name="qty" value="1">' : `<div class="qty"><span>Số lượng</span><input type="number" name="qty" min="1" max="${product.stock > 0 ? Math.min(MAX_QTY, product.stock) : MAX_QTY}" value="1"></div>`;
  const short = shop.money < product.price;
  return `<form method="post" action="/cart/add">${hidden}${qty}<div class="actions"><button class="btn dark wide" name="go" value="cart">Thêm vào giỏ</button>
<button class="btn gold wide" name="go" value="now"${short ? ' disabled' : ''}>${short ? `Thiếu ${money(product.price - shop.money)}` : 'Mua ngay'}</button></div></form>`;
}

function productPage(shop, cart, product, url, why) {
  const where = product.character ? ['nhan-vat', 'Nhân vật'] : product.skin ? ['trang-phuc', 'Trang phục'] : ['do-dung', 'Đồ dùng'];
  const facts = [];
  if (product.character) facts.push(['Nhân vật', escape(product.role)], ['Ngoại hình', `<a href="/products/${product.itemId}">${escape(product.skinName)}</a>`]);
  facts.push(['Loại', product.skin ? 'Trang phục · mặc ở sảnh chờ và trong trận' : 'Đồ dùng trong trận']);
  if (product.stock > 0) facts.push(['Kho', `Còn ${product.stock}`]);
  if (shop.live && !product.skin) facts.push(['Bạn đang có', String(product.owned)]);
  const wearers = !product.character && product.skin ? shop.people.filter((p) => p.itemId === product.itemId) : [];
  if (wearers.length) facts.push(['Giống nhân vật', wearers.map((p) => `<a href="/products/${p.handle}">${escape(p.name)}</a>`).join(', ')]);
  const related = (product.character ? shop.people : inCollection(shop, where[0])).filter((p) => p.handle !== product.handle).slice(0, 4);
  const desc = product.desc || (product.character ? `Trang phục mang ngoại hình của ${product.name}.` : '');
  return layout(shop, cart, `${product.name} · NEH School Store`, `<div class="wrap">
<div class="crumbs"><a href="/">Trang chủ</a> / <a href="/collections/${where[0]}">${where[1]}</a> / ${escape(product.name)}</div>${notice(url)}${offlineNote(shop, why)}
<div class="product"><div class="stage">${badges(product, shop)}${visual(product, 'big')}</div>
<div class="buy"><div class="role">${escape(product.character ? product.role : where[1])}</div><h1>${escape(product.name)}</h1>
${product.priced ? `<div class="prices"><span class="price${product.price ? '' : ' free'}">${product.price ? money(product.price) : 'Miễn phí'}</span>${product.off ? `<span class="was">${money(product.base)}</span><span class="save">Tiết kiệm ${money(product.base - product.price)}</span>` : ''}</div>` : ''}
<p class="desc">${escape(desc)}</p>${productActions(product, shop, `/products/${product.handle}`)}
<ul class="facts">${facts.map(([k, v]) => `<li><span>${k}</span><b>${v}</b></li>`).join('')}</ul></div></div>
${related.length ? `<section><div class="head"><div><h2>Có thể bạn thích</h2></div></div>${grid(related, shop)}</section>` : ''}</div>`, product.character ? 'nhan-vat' : where[0]);
}

function cartPage(shop, cart, url, why) {
  const bill = priced(shop, cart);
  if (!bill.rows.length) {
    return layout(shop, cart, 'Giỏ hàng · NEH School Store', `<div class="wrap"><div class="crumbs"><a href="/">Trang chủ</a> / Giỏ hàng</div>${notice(url)}
<div class="empty"><h2>Giỏ hàng trống</h2><p>Chọn vài món cho đêm nay nhé.</p><a class="btn" href="/collections/tat-ca">Tiếp tục mua sắm</a></div></div>`);
  }
  const rows = bill.rows.map((r) => `<div class="line"><a class="thumb" href="/products/${r.product.handle}">${visual(r.product, 'thumb')}</a>
<div><h3>${escape(r.product.name)}</h3><small>${r.product.skin ? 'Trang phục' : 'Đồ dùng'} · ${money(r.product.price)}${r.problem ? ` · <span class="short">${escape(r.problem)}</span>` : ''}</small>
<form method="post" action="/cart/remove"><input type="hidden" name="item" value="${escape(r.product.itemId)}"><button class="link">Xóa</button></form></div>
${r.product.skin ? '<span class="price" style="font-size:15px;color:var(--dim)">×1</span>' : `<form method="post" action="/cart/update"><input type="hidden" name="item" value="${escape(r.product.itemId)}"><input type="number" name="qty" min="1" max="${MAX_QTY}" value="${r.qty}"><button class="link">Cập nhật</button></form>`}
<span class="price">${money(r.total)}</span></div>`).join('');
  const short = shop.live && shop.money < bill.total;
  return layout(shop, cart, 'Giỏ hàng · NEH School Store', `<div class="wrap"><div class="crumbs"><a href="/">Trang chủ</a> / Giỏ hàng</div><h1 class="title">Giỏ hàng</h1>${notice(url)}${offlineNote(shop, why)}
<div class="layout" style="margin-top:20px"><div class="lines">${rows}</div>
<div class="summary"><h3>Tóm tắt</h3><div class="row"><span>Tạm tính (${bill.buyable.length} món)</span>${money(bill.total)}</div>
${shop.live ? `<div class="row"><span>Ví của bạn</span>${money(shop.money)}</div>` : ''}<div class="row total"><span>Tổng</span><b>${money(bill.total)}</b></div>
${short ? `<p class="short">Ví còn thiếu ${money(bill.total - shop.money)}.</p>` : ''}
<a class="btn gold wide" href="/checkout"${!shop.live || short || !bill.buyable.length ? ' style="pointer-events:none;opacity:.5"' : ''}>Thanh toán</a>
<p style="text-align:center;margin:10px 0 0"><a href="/collections/tat-ca" style="color:var(--teal);font-size:14px">Tiếp tục mua sắm</a></p></div></div></div>`);
}

function checkoutPage(shop, cart, lines, now, why) {
  const bill = priced(shop, lines);
  const rows = bill.rows.map((r) => `<div class="line" style="grid-template-columns:64px 1fr auto"><span class="thumb" style="width:64px;height:64px">${visual(r.product, 'thumb')}</span>
<div><h3 style="font-size:18px">${escape(r.product.name)} ×${r.qty}</h3>${r.problem ? `<small class="short">${escape(r.problem)} · bỏ qua</small>` : ''}</div><span class="price" style="font-size:20px">${money(r.total)}</span></div>`).join('');
  const after = shop.money - bill.total;
  const can = shop.live && bill.buyable.length && after >= 0;
  return layout(shop, cart, 'Thanh toán · NEH School Store', `<div class="wrap"><div class="steps"><a href="/cart">Giỏ hàng</a> › <b>Thanh toán</b> › Hoàn tất</div><h1 class="title">Thanh toán</h1>${offlineNote(shop, why)}
<div class="layout" style="margin-top:20px"><div><div class="lines">${rows || '<div class="line">Không có gì để thanh toán.</div>'}</div>
<div class="note"><b>Phương thức: Ví NEH School Online</b><p>Tài khoản ${escape(shop.name || '—')}. Mỗi món là một đơn trong cửa hàng của game; trang phục vào tủ đồ ngay khi đơn xong.</p></div></div>
<div class="summary"><h3>Đơn hàng</h3><div class="row"><span>Tạm tính</span>${money(bill.total)}</div><div class="row"><span>Ví hiện có</span>${money(shop.money)}</div>
<div class="row"><span>Còn lại sau khi trả</span><span class="${after < 0 ? 'short' : ''}">${money(after)}</span></div><div class="row total"><span>Tổng</span><b>${money(bill.total)}</b></div>
<form method="post" action="/checkout">${now ? `<input type="hidden" name="ngay" value="${escape(now.itemId)}"><input type="hidden" name="sl" value="${now.qty}">` : ''}
<button class="btn gold wide"${can ? '' : ' disabled'}>Thanh toán ${money(bill.total)}</button></form>
<p style="text-align:center;margin:10px 0 0"><a href="/cart" style="color:var(--teal);font-size:14px">Quay lại giỏ hàng</a></p></div></div></div>`);
}

function thanksPage(shop, cart, url) {
  const lines = String(url.searchParams.get('d') ?? '').split('.').map((part) => part.split('*')).filter(([id]) => ID.test(id ?? ''))
    .map(([id, qty, ok]) => ({ product: shop.bySkin[id] ?? shop.products.find((p) => p.itemId === id), qty: Number(qty) || 1, ok: ok === '1' })).filter((l) => l.product);
  const bought = lines.filter((l) => l.ok);
  const rows = lines.map((l) => `<div class="line" style="grid-template-columns:64px 1fr auto"><span class="thumb" style="width:64px;height:64px">${visual(l.product, 'thumb')}</span>
<div><h3 style="font-size:18px">${escape(l.product.name)} ×${l.qty}</h3><small class="${l.ok ? 'ok' : 'fail'}">${l.ok ? 'Đã mua' : 'Không mua được'}</small></div>
${!l.ok ? '<span></span>' : l.product.waiting ? '<span class="badge soon">Đang giao</span>' : l.product.skin && l.product.itemId !== shop.equipped && shop.live ? `<form method="post" action="/tai-khoan/mac"><input type="hidden" name="item" value="${escape(l.product.itemId)}"><input type="hidden" name="back" value="/tai-khoan"><button class="btn dark">Mặc ngay</button></form>` : '<span></span>'}</div>`).join('');
  return layout(shop, cart, 'Cảm ơn · NEH School Store', `<div class="wrap"><div class="steps"><a href="/cart">Giỏ hàng</a> › Thanh toán › <b>Hoàn tất</b></div>
<h1 class="title">${bought.length ? 'Cảm ơn bạn!' : 'Chưa mua được'}</h1><p class="lead">${escape(String(url.searchParams.get('tb') ?? '').slice(0, 200))}${shop.live ? ` · Ví còn ${money(shop.money)}` : ''}</p>
<div class="layout" style="margin-top:20px"><div class="lines">${rows || '<div class="line">Không có món nào.</div>'}</div>
<div class="summary"><h3>Tiếp theo</h3>${bought.length ? '<div class="note soon" style="margin-top:0"><b>Shipper đang tới</b><p>Vài giây nữa shipper Siêu Siêu Tốc mang hộp hàng tới chỗ Peter (ở nhà hoặc ngoài phố). Bấm E để nhận; nhận rồi mới mặc được.</p></div>' : ''}<p style="color:var(--dim)">Nhận hàng xong, mở tủ đồ trong phòng ngủ Peter hoặc trang Tài khoản để mặc. Vào sảnh chơi mạng là thấy trên nhân vật của bạn.</p>
<a class="btn wide" href="/tai-khoan">Xem tài khoản</a><p style="text-align:center;margin:10px 0 0"><a href="/collections/tat-ca" style="color:var(--teal);font-size:14px">Tiếp tục mua sắm</a></p></div></div></div>`);
}

function accountPage(shop, cart, url, orders, why) {
  if (!shop.live) {
    return layout(shop, cart, 'Tài khoản · NEH School Store', `<div class="wrap"><div class="crumbs"><a href="/">Trang chủ</a> / Tài khoản</div><h1 class="title">Tài khoản</h1>${offlineNote(shop, why)}</div>`);
  }
  const skins = shop.products.filter((p) => p.skin && p.owned && !p.soon);
  const items = shop.products.filter((p) => !p.skin && p.owned);
  const wardrobe = skins.map((p) => `<div class="card"><div class="pic">${badges(p, shop)}${visual(p)}</div><div class="info"><h3>${escape(p.name)}</h3>
${p.waiting ? '<button class="btn wide" disabled>Đang giao</button>' : p.itemId === shop.equipped ? '<button class="btn wide" disabled>Đang mặc</button>' : `<form method="post" action="/tai-khoan/mac"><input type="hidden" name="item" value="${escape(p.itemId)}"><input type="hidden" name="back" value="/tai-khoan"><button class="btn dark wide">Mặc</button></form>`}</div></div>`).join('');
  const bag = items.length ? `<div class="chips">${items.map((p) => `<a href="/products/${p.handle}">${escape(p.name)} ×${p.owned}</a>`).join('')}</div>` : '<p class="lead">Chưa có đồ dùng nào.</p>';
  const status = { COMPLETED: ['Hoàn tất', 'ok'], FAILED: ['Bị trả lại', 'fail'], PENDING: ['Đang xử lý', ''] };
  const table = orders.length ? `<table class="orders"><tr><th>Đơn</th><th>Món</th><th>SL</th><th>Tổng</th><th>Trạng thái</th></tr>${orders.map((o) => {
    const [label, cls] = status[o.status] ?? [o.status, ''];
    return `<tr><td>${escape(String(o.orderId).slice(0, 8))}</td><td>${escape(o.itemName)}</td><td>${Number(o.qty)}</td><td>${money(o.total)}</td><td class="${cls}">${escape(label)}</td></tr>`;
  }).join('')}</table>` : '<p class="lead">Chưa có đơn nào.</p>';
  const worn = shop.bySkin[shop.equipped];
  return layout(shop, cart, 'Tài khoản · NEH School Store', `<div class="wrap"><div class="crumbs"><a href="/">Trang chủ</a> / Tài khoản</div>${notice(url)}
<div class="promo" style="margin-top:6px;grid-template-columns:200px 1fr"><div class="pic" style="height:220px;padding:0">${worn ? visual(worn) : ''}</div><div><div class="kicker">Tài khoản NEH School Online</div><h2>${escape(shop.name)}</h2>
<p>Ví: <b class="price" style="font-size:26px">${money(shop.money)}</b> · Đang mặc: <b>${escape(worn?.name ?? shop.equipped)}</b> · ${skins.length} trang phục</p></div></div>
<section><div class="head"><div><h2>Tủ đồ</h2><p>Chọn trang phục để mặc ở trận sau.</p></div><a href="/collections/trang-phuc">Mua thêm →</a></div><div class="grid">${wardrobe}</div></section>
<section><div class="head"><div><h2>Đồ dùng</h2></div></div>${bag}</section>
<section id="don-hang"><div class="head"><div><h2>Đơn hàng gần đây</h2></div></div><div class="lines" style="padding:6px">${table}</div></section></div>`);
}

function searchPage(shop, cart, url) {
  const query = String(url.searchParams.get('q') ?? '').trim().slice(0, 80);
  const words = fold(query).split(/\s+/).filter(Boolean);
  const hay = (p) => fold(`${p.name} ${p.desc} ${p.role ?? ''} ${p.skinName ?? ''} ${p.skin ? 'trang phuc skin' : 'do dung'}`);
  const found = words.length ? [...shop.products, ...shop.people].filter((p) => words.every((w) => hay(p).includes(w))) : [];
  return layout(shop, cart, `Tìm “${query}” · NEH School Store`, `<div class="wrap"><div class="crumbs"><a href="/">Trang chủ</a> / Tìm kiếm</div>
<h1 class="title">${query ? `Kết quả cho “${escape(query)}”` : 'Tìm kiếm'}</h1><p class="lead">${found.length} sản phẩm</p>
<form class="find" action="/search" style="display:block;max-width:520px;margin:16px 0 22px"><input name="q" value="${escape(query)}" placeholder="Tìm trang phục, nhân vật, đồ dùng…"></form>
${found.length ? grid(found, shop) : '<div class="empty"><h2>Không thấy gì</h2><p>Thử “áo”, “bảo vệ”, “pin”…</p><a class="btn" href="/collections/tat-ca">Xem tất cả</a></div>'}</div>`);
}

function aboutPage(shop, cart) {
  const tiles = [
    ['Đêm ở trường', 'Lẻn vào Trường THPT NEH đã đóng cửa, thu thập bằng chứng, nấp trong tủ và trốn bác bảo vệ tới sáng.'],
    ['Ngày ở thị trấn', 'Đi học, làm thêm ở Bến Trầu, và tra cứu trên web giả chạy ngay trên máy bạn: Gaaglu, trình duyệt Cú Đêm.'],
    ['Không siêu nhiên', 'Không ma, không linh hồn, không máu me. Chỉ có những chuyện người ta muốn chôn giấu.'],
  ].map(([t, p]) => `<div class="tile"><h3>${t}</h3><p>${p}</p></div>`).join('');
  const chapters = CHAPTERS.map((c) => `<div class="chapter${c.locked ? ' locked' : ''}"><h3>${escape(c.title)}</h3><i>${escape(c.line)}</i><p>${escape(c.text)}</p></div>`).join('');
  const gallery = SHOTS.map((s) => `<figure><img src="/hinh/${s.file}" alt=""><figcaption>${escape(s.text)}</figcaption></figure>`).join('');
  const keys = KEYS.map(([k, t]) => `<div class="key"><kbd>${k}</kbd>${t}</div>`).join('');
  return layout(shop, cart, 'Về NEH School · NEH School Store', `
<div class="hero" style="background-image:url(/hinh/shot-hero.jpg);min-height:380px"><div class="wrap"><div class="in"><div class="kicker">Trò chơi</div><h1>NEH School</h1>
<p>Trò chơi giải đố, điều tra góc nhìn thứ nhất. Một nhóm bạn lần theo những chuyện Trường THPT NEH chôn giấu: ban đêm lẻn vào trường, ban ngày tra cứu trên web.</p>
<a class="btn" href="#chuong">Các chương</a><a class="btn alt" href="#choi-mang">Chơi mạng</a></div></div></div>
<div class="wrap"><section><div class="head"><div><h2>Về trò chơi</h2><p>Làm bằng Godot. Chơi một mình theo cốt truyện, hoặc rủ bạn vào chế độ chơi mạng.</p></div></div><div class="tiles">${tiles}</div></section>
<section id="chuong"><div class="head"><div><h2>Các chương</h2><p>Mỗi chương mở ra khi bạn chơi tới, và mở lại được từ menu.</p></div></div><div class="chapters">${chapters}</div></section>
<section><div class="head"><div><h2>Trong game</h2></div></div><div class="gallery">${gallery}</div></section>
<section id="choi-mang"><div class="promo"><div><div class="kicker">Chế độ riêng</div><h2>Chơi mạng</h2><ul style="color:#c3cfd9;padding-left:18px"><li>Nhóm tối đa bốn người trốn bác bảo vệ tới 06:00.</li><li>Bị bắt thì chờ đồng đội tới cứu.</li><li>Tạo phòng, gửi mã cho bạn, cùng bấm sẵn sàng.</li><li>Trang phục bạn mặc hiện ở sảnh chờ và dưới tên bạn trong trận.</li></ul>
<a class="btn" href="/collections/trang-phuc">Chọn trang phục</a></div><img src="/hinh/shot-online.jpg" alt=""></div></section>
<section><div class="head"><div><h2>Phím cơ bản</h2><p>Đầy đủ trong game: Esc để xem hướng dẫn.</p></div></div><div class="keys">${keys}</div></section></div>`, 'about');
}

const notFound = (shop, cart) => [404, layout(shop, cart, '404 · NEH School Store', '<div class="wrap"><div class="empty" style="margin-top:30px"><h2>Không tìm thấy trang</h2><p>Có thể sản phẩm đã ngừng bán.</p><a class="btn" href="/">Về trang chủ</a></div></div>')];

// --- Files, the public list and requests --------------------------------------------------------

function file(pathname) {
  const font = pathname === '/font/grenze.ttf';
  const name = pathname.slice('/hinh/'.length);
  if (!font && !(pathname.startsWith('/hinh/') && /^[a-z0-9-]+\.(png|jpg)$/.test(name))) return null;
  const where = font ? FONT : path.join(ART, name);
  if (!fs.existsSync(where)) return [404, 'Not found'];
  return [200, fs.readFileSync(where), { 'content-type': font ? 'font/ttf' : name.endsWith('.png') ? 'image/png' : 'image/jpeg', 'cache-control': 'max-age=3600' }];
}

// The cloud's public list (GET /api/shop, no account), for browsing while the game is closed.
let feedCache = { at: 0, items: null };
async function publicFeed() {
  if (process.env.NEH_STORE_NO_NET) return null;
  if (feedCache.items && Date.now() - feedCache.at < 60000) return feedCache.items;
  try {
    const base = (process.env.NEH_CLOUD_API || 'https://neh.astrialtech.com').replace(/\/$/, '');
    const response = await fetch(`${base}/api/shop`, { signal: AbortSignal.timeout(5000) });
    const data = await response.json();
    if (Array.isArray(data.items)) feedCache = { at: Date.now(), items: data.items };
  } catch {
    // Offline: the skins known here are shown instead.
  }
  return feedCache.items;
}

const back = (form, fallback) => {
  const where = String(form?.get('back') ?? '');
  return /^\/[a-z0-9/-]*$/.test(where) ? where : fallback;
};
const go = (location, headers = {}) => [303, '', { location, ...headers }];

// `ask(message)` resolves with the game's store_reply, or null if the game is not there.
async function render(method, url, form, ask, { cookie = '', feed = publicFeed } = {}) {
  const asset = file(url.pathname);
  if (asset) return asset;
  let cart = readCart(cookie);
  const route = url.pathname.replace(/\/+$/, '') || '/';

  if (method === 'POST') {
    const item = String(form?.get('item') ?? '');
    const qty = Math.min(MAX_QTY, Math.max(1, Number.parseInt(form?.get('qty'), 10) || 1));
    if (route === '/cart/add' || route === '/cart/update' || route === '/cart/remove') {
      if (!ID.test(item)) return [400, 'Bad request'];
      if (route === '/cart/add' && form.get('go') !== 'now' && cart.length >= MAX_LINES && !cart.some((l) => l.itemId === item)) {
        return go(`/cart?${new URLSearchParams({ kq: 'loi', tb: `Giỏ hàng tối đa ${MAX_LINES} món khác nhau. Thanh toán bớt rồi thêm tiếp nhé.` })}`);
      }
      cart = cart.filter((l) => l.itemId !== item);
      if (route === '/cart/add' && form.get('go') === 'now') return go(`/checkout?ngay=${item}&sl=${qty}`);
      if (route !== '/cart/remove') cart.push({ itemId: item, qty: route === '/cart/add' ? Math.min(MAX_QTY, qty + (readCart(cookie).find((l) => l.itemId === item)?.qty ?? 0)) : qty });
      const text = route === '/cart/add' ? 'Đã thêm vào giỏ hàng.' : route === '/cart/remove' ? 'Đã xóa khỏi giỏ.' : 'Đã cập nhật giỏ hàng.';
      return go(`/cart?${new URLSearchParams({ kq: 'ok', tb: text })}`, cartCookie(cart.slice(0, MAX_LINES)));
    }
    if (route === '/tai-khoan/mac') {
      if (!/^skin-[a-z0-9-]{1,40}$/.test(item)) return [400, 'Bad request'];
      const done = await ask({ type: 'store_equip', itemId: item });
      const text = !done ? 'Không thấy game đang chạy.' : String(done.message ?? '').slice(0, 160);
      return go(`${back(form, '/tai-khoan')}?${new URLSearchParams({ kq: done?.ok ? 'ok' : 'loi', tb: text })}`);
    }
    if (route === '/checkout') {
      const now = ID.test(String(form?.get('ngay') ?? '')) ? [{ itemId: String(form.get('ngay')), qty: Math.min(MAX_QTY, Math.max(1, Number.parseInt(form.get('sl'), 10) || 1)) }] : null;
      const wanted = now ?? cart;
      if (!wanted.length) return go('/cart');
      // Only what the checkout page showed as payable: owned skins, coming-soon ones and more than
      // the stock are left out, as the page said.
      const catalogue = await ask({ type: 'store_catalog' });
      if (!catalogue?.ok) return go(`/cart?${new URLSearchParams({ kq: 'loi', tb: 'Không thấy game đang chạy. Mở NEH School rồi thử lại.' })}`);
      const lines = priced(catalog({ ...catalogue, live: true }), wanted).buyable.map((r) => ({ itemId: r.product.itemId, qty: r.qty }));
      if (!lines.length) return go(`/cart?${new URLSearchParams({ kq: 'loi', tb: 'Không có món nào trong giỏ mua được lúc này.' })}`);
      const done = await ask({ type: 'store_checkout', lines });
      if (!done) return go(`/cart?${new URLSearchParams({ kq: 'loi', tb: 'Không thấy game đang chạy. Mở NEH School rồi thử lại.' })}`);
      const results = Array.isArray(done.lines) ? done.lines.filter((l) => ID.test(String(l.itemId))) : [];
      const left = now ? cart : cart.filter((l) => !results.some((r) => r.ok && r.itemId === l.itemId));
      const d = results.map((l) => `${l.itemId}*${Number(l.qty) || 1}*${l.ok ? 1 : 0}`).join('.');
      return go(`/thank-you?${new URLSearchParams({ tb: String(done.message ?? '').slice(0, 160), d })}`, cartCookie(left));
    }
    return [404, 'Not found'];
  }

  const state = await ask({ type: 'store_catalog' });
  let why = '';
  let source;
  if (state?.ok) source = { ...state, live: true };
  else {
    why = state ? String(state.message ?? 'Chưa đăng nhập được NEH School Online.') : '';
    const items = await feed();
    source = items ? { live: false, items } : { live: false, priced: false, items: Object.entries(SKIN_NAMES).filter(([id]) => !COMING.some((c) => c.id === id)).map(([id, name]) => ({ id, name, kind: 'skin', price: 0 })) };
  }
  const shop = catalog(source);

  if (route === '/') return [200, homePage(shop, cart, why)];
  if (route === '/skins') return go('/collections/trang-phuc');
  if (route.startsWith('/collections/')) {
    const handle = route.slice('/collections/'.length);
    return COLLECTIONS[handle] ? [200, collectionPage(shop, cart, handle, url, why)] : notFound(shop, cart);
  }
  if (route.startsWith('/products/')) {
    const product = find(shop, route.slice('/products/'.length));
    return product ? [200, productPage(shop, cart, product, url, why)] : notFound(shop, cart);
  }
  if (route === '/cart') return [200, cartPage(shop, cart, url, why)];
  if (route === '/checkout') {
    const now = ID.test(String(url.searchParams.get('ngay') ?? '')) ? { itemId: url.searchParams.get('ngay'), qty: Math.min(MAX_QTY, Math.max(1, Number.parseInt(url.searchParams.get('sl'), 10) || 1)) } : null;
    const lines = now ? [now] : cart;
    return lines.length ? [200, checkoutPage(shop, cart, lines, now, why)] : go('/cart');
  }
  if (route === '/thank-you') return [200, thanksPage(shop, cart, url)];
  if (route === '/tai-khoan') {
    const orders = shop.live ? (await ask({ type: 'store_orders' }))?.orders ?? [] : [];
    return [200, accountPage(shop, cart, url, Array.isArray(orders) ? orders : [], why)];
  }
  if (route === '/search') return [200, searchPage(shop, cart, url)];
  if (route === '/pages/ve-tro-choi') return [200, aboutPage(shop, cart)];
  return notFound(shop, cart);
}

const RESULTS = [
  { words: ['neh school', 'tro choi', 'game'], title: 'NEH School Store · Trang phục và đồ dùng', url: HOME, snippet: 'Cửa hàng của NEH School: trang phục nhân vật, bộ sưu tập Nhân vật, đồ dùng trong trận, giảm giá. Thanh toán bằng ví trong game.' },
  { words: ['skin', 'trang phuc', 'cua hang', 'store', 'shop'], title: 'Trang phục · NEH School Store', url: `${HOME}collections/trang-phuc`, snippet: 'Mua và thay trang phục cho nhân vật NEH School Online: đồng phục, áo lớp trưởng, áo nhà điều tra…' },
  { words: ['noel', 'giang sinh', 'santa'], title: 'Ông già Noel · NEH School Store', url: `${HOME}products/skin-ong-gia-noel`, snippet: 'Trang phục mùa Giáng Sinh cho nhân vật NEH School Online: bộ đồ đỏ, mũ viền trắng, râu bạc.' },
  { words: ['nhan vat', 'ba ro', 'huna', 'bo to', 'bao ve'], title: 'Bộ sưu tập Nhân vật · NEH School Store', url: `${HOME}collections/nhan-vat`, snippet: 'Mặc như những người bạn gặp trong game: Ba Rô, Huna, Bơ Tồ, bác bảo vệ…' },
];
function search(query) {
  const folded = fold(query);
  return RESULTS.filter((r) => r.words.some((word) => folded.includes(word))).map(({ title, url, snippet }) => ({ title, url, snippet }));
}

module.exports = { DOMAIN, HOME, render, search, readCart, catalog };
