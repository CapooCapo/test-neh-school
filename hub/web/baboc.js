// Baboc (baboc.com), the invented social network the player can write on, live over WebSocket.
//   /            feed with a composer        /ban-be     friends: the game's people, players followed
//   /tin-nhan    messages (?c=handle)        /tro-choi   minigames (?g=id, baboc_games.js)
//   /peter       Peter's profile             /bai/<id>   one post        /tim?q=  search
//   /reels       short vertical videos the player makes (baboc_reels.js): a minigame round
//                recorded from its canvas, or a video uploaded from this machine
// WebSocket: ws://127.0.0.1:<hub>/baboc?token=… from the page (Cú Đêm's fake-web handler cannot carry
// an upgrade); the hub accepts only Origin https://baboc.com with this run's token, which is written
// into pages served through Cú Đêm alone.
//   page → hub   post · react · comment · remove · friend {handle} · follow {name} · say {to, text}
//                · campus (open the players' room) · score {game, score} · share {game, score}
//                · react_reel {id} · comment_reel {id, text} · remove_reel {id}
//   hub → pages  hello · post · update · remove · live · notice · people · thread · campus · best
//                · reel · reel_update · reel_remove
// Two kinds of friends (the player's choice):
//   the game's people (data/baboc_people.json): the group are friends from the start; a request to
//     anyone else waits for the story ({type:"baboc_friend", handle, accept} from the game). What Peter
//     writes to them goes to the game ({type:"baboc_chat", to, text}); they answer only when the story
//     does ({type:"baboc_reply", from, text}, or "replies" in the data file). Nothing is invented here.
//   real players of NEH School Online: the cloud's campus chat, through the game (chat_load / chat_send
//     asked with askGame, chat_in forwarded); players met there can be followed (kept on this machine,
//     the cloud has no friends list).
// Kept on this machine (~/.config/neh-school/baboc.json, NEH_BABOC_FILE), shown back only to Peter:
// his posts, requests, players followed, his messages to the game's people, best scores.
const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const { escape, fold } = require('./text');
const { PROFILES, DEFAULT } = require('../profiles');
const { GAMES, SCRIPT: GAMES_SCRIPT } = require('./baboc_games');
const Reels = require('./baboc_reels');

const DOMAIN = 'baboc.com';
const HOME = `https://${DOMAIN}/`;
const ORIGIN = `https://${DOMAIN}`;
const CAMPUS = 'san-truong';
const MAX_POST = 500;
const MAX_COMMENT = 300;
const MAX_SAY = 280;
const MAX_POSTS = 200;
const DATA = path.join(__dirname, '..', '..', 'data');
const ART = (art) => `https://store-nehschool.com/hinh/${art}.png`;
// Fake or unreliable answers here could do real harm: writing like this gets a real helpline.
const CRISIS = /tu tu|tu sat|tu hai|tu ket lieu|muon chet|khong muon song|cach chet|suicide|kill myself|self harm/;
const HELP = 'Nếu bạn hoặc người bạn quen đang nghĩ tới việc tự làm hại mình, hãy nói với một người bạn tin tưởng ngay bây giờ. Tổng đài Quốc gia Bảo vệ Trẻ em: 111. Nguy hiểm trước mắt: gọi 115. (Đây là thông tin thật, không thuộc trò chơi.)';
const COLOURS = ['#6c4ee0', '#e0574e', '#2f9e7a', '#d08a1d', '#3a7bd5', '#b84fa0'];

const store = { file: '', posts: [], reels: [], people: [], replies: {}, requests: [], friends: [], following: [], threads: {}, best: {}, campus: [] };
const MAX_REELS = 60;
const validReel = (r) => r && typeof r.id === 'string' && typeof r.src === 'string' && r.author && typeof r.author.name === 'string';

function me() {
  const profile = PROFILES[DEFAULT];
  return { name: profile.name, handle: DEFAULT, color: profile.color };
}

const readJson = (file, fallback) => { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return fallback; } };
const valid = (post) => post && typeof post.id === 'string' && typeof post.text === 'string' && post.author && typeof post.author.name === 'string';

function load() {
  store.file = process.env.NEH_BABOC_FILE || path.join(os.homedir(), '.config', 'neh-school', 'baboc.json');
  const own = readJson(store.file, {});
  const seed = (readJson(path.join(DATA, 'baboc_posts.json'), {}).posts ?? []).map((p, i) => ({ id: `s${i}`, from: 'story', reacts: [], comments: [], at: Date.now(), ...p }));
  store.posts = [...(own.posts ?? []).filter(valid), ...seed.filter(valid)].sort((a, b) => b.at - a.at).slice(0, MAX_POSTS);
  const people = readJson(path.join(DATA, 'baboc_people.json'), {});
  store.people = (people.people ?? []).filter((p) => p && typeof p.handle === 'string' && typeof p.name === 'string');
  store.replies = people.replies ?? {};
  store.requests = Array.isArray(own.requests) ? own.requests : [];
  store.friends = Array.isArray(own.friends) ? own.friends : [];
  store.following = Array.isArray(own.following) ? own.following : [];
  store.threads = own.threads && typeof own.threads === 'object' ? own.threads : {};
  store.best = own.best && typeof own.best === 'object' ? own.best : {};
  store.campus = [];
  const storyReels = (readJson(path.join(DATA, 'baboc_reels.json'), {}).reels ?? []).map((r, i) => ({ id: `sr${i}`, from: 'story', reacts: [], comments: [], at: Date.now(), ...r }));
  store.reels = [...(own.reels ?? []).filter(validReel), ...storyReels.filter(validReel)].sort((a, b) => b.at - a.at).slice(0, MAX_REELS);
}

function save() {
  const own = store.posts.filter((p) => p.from === 'player' || p.from === 'game');
  fs.mkdirSync(path.dirname(store.file), { recursive: true });
  const reels = store.reels.filter((r) => r.from === 'player');
  fs.writeFileSync(store.file, JSON.stringify({ posts: own, reels, requests: store.requests, friends: store.friends, following: store.following, threads: store.threads, best: store.best }, null, 1), { mode: 0o600 });
}

const clean = (text, limit) => String(text ?? '').replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, '').trim().slice(0, limit);
const isCrisis = (text) => CRISIS.test(fold(text));
const find = (id) => store.posts.find((p) => p.id === id);
const person = (handle) => store.people.find((p) => p.handle === handle);
const isFriend = (p) => p.friend || store.friends.includes(p.handle);
// The people as a page sees them: friend, asked, or not yet.
const peopleView = () => store.people.map((p) => ({ handle: p.handle, name: p.name, role: p.role, art: p.art, state: isFriend(p) ? 'friend' : store.requests.includes(p.handle) ? 'asked' : 'none' }));

// --- The live channel ---------------------------------------------------------------------------

function start({ sendToGame = () => false, askGame = async () => null } = {}) {
  load();
  const token = crypto.randomBytes(18).toString('hex');
  const sockets = new Set();
  let gameOnline = false;
  const send = (ws, message) => { if (ws.readyState === 1) ws.send(JSON.stringify(message)); };
  const broadcast = (message) => { for (const ws of sockets) send(ws, message); };
  const live = () => broadcast({ type: 'live', tabs: sockets.size, game: gameOnline });
  const thread = (handle) => broadcast({ type: 'thread', handle, messages: store.threads[handle] ?? [] });

  function accept(req) {
    const url = new URL(req.url, 'http://local');
    return url.pathname === '/baboc' && url.searchParams.get('token') === token && req.headers.origin === ORIGIN;
  }

  function attach(ws) {
    sockets.add(ws);
    send(ws, { type: 'hello', me: me(), posts: store.posts, reels: store.reels, people: peopleView(), threads: store.threads, campus: store.campus, following: store.following, best: store.best, live: { tabs: sockets.size, game: gameOnline } });
    live();
    ws.on('message', (data, binary) => {
      if (binary || data.length > 4096) return;
      let message;
      try { message = JSON.parse(data.toString()); } catch { return; }
      handle(ws, message);
    });
    ws.on('close', () => { sockets.delete(ws); live(); });
  }

  function addPost(text, from, author) {
    const post = { id: crypto.randomBytes(6).toString('hex'), from, author, text, at: Date.now(), reacts: [], comments: [] };
    store.posts.unshift(post);
    store.posts.length = Math.min(store.posts.length, MAX_POSTS);
    save();
    broadcast({ type: 'post', post });
    return post;
  }

  async function handle(ws, message) {
    const who = me();
    switch (message?.type) {
      case 'post': {
        const text = clean(message.text, MAX_POST);
        if (!text) return;
        const post = addPost(text, 'player', who);
        sendToGame({ type: 'baboc_posted', id: post.id, text: post.text });
        if (isCrisis(text)) send(ws, { type: 'notice', kind: 'help', text: HELP });
        return;
      }
      case 'react': {
        const post = find(String(message.id));
        if (!post) return;
        post.reacts = post.reacts.includes(who.handle) ? post.reacts.filter((h) => h !== who.handle) : [...post.reacts, who.handle];
        save();
        broadcast({ type: 'update', post });
        return;
      }
      case 'comment': {
        const post = find(String(message.id));
        const text = clean(message.text, MAX_COMMENT);
        if (!post || !text) return;
        post.comments.push({ id: crypto.randomBytes(4).toString('hex'), author: who, text, at: Date.now() });
        post.comments = post.comments.slice(-50);
        save();
        broadcast({ type: 'update', post });
        if (isCrisis(text)) send(ws, { type: 'notice', kind: 'help', text: HELP });
        return;
      }
      case 'remove': {
        const post = find(String(message.id));
        if (!post || post.from !== 'player') return;
        store.posts = store.posts.filter((p) => p !== post);
        save();
        broadcast({ type: 'remove', id: post.id });
        return;
      }
      case 'friend': {
        const p = person(String(message.handle));
        if (!p || isFriend(p) || store.requests.includes(p.handle)) return;
        store.requests.push(p.handle);
        save();
        broadcast({ type: 'people', people: peopleView() });
        sendToGame({ type: 'baboc_friend_request', handle: p.handle });
        send(ws, { type: 'notice', kind: 'info', text: `Đã gửi lời mời kết bạn tới ${p.name}.` });
        return;
      }
      case 'follow': {
        const name = clean(message.name, 40);
        if (!name || !store.campus.some((m) => m.name === name)) return;
        store.following = store.following.includes(name) ? store.following.filter((n) => n !== name) : [...store.following, name].slice(-100);
        save();
        broadcast({ type: 'following', following: store.following });
        return;
      }
      case 'say': {
        const text = clean(message.text, MAX_SAY);
        const to = String(message.to);
        if (!text) return;
        if (to === CAMPUS) {
          const done = await askGame({ type: 'chat_send', text });
          if (!done?.ok) send(ws, { type: 'notice', kind: 'info', text: done ? String(done.message ?? 'Chưa gửi được.') : 'Phòng Sân trường cần NEH School đang chạy (vào một chương bất kỳ).' });
          if (isCrisis(text)) send(ws, { type: 'notice', kind: 'help', text: HELP });
          return;
        }
        const p = person(to);
        if (!p || !isFriend(p)) return;
        const said = [...(store.threads[p.handle] ?? []), { from: who.handle, text, at: Date.now() }].slice(-200);
        store.threads[p.handle] = said;
        // The story's written answers, one per message, if any are in the data file.
        const written = Array.isArray(store.replies[p.handle]) ? store.replies[p.handle] : [];
        const mine = said.filter((m) => m.from === who.handle).length;
        if (written[mine - 1]) said.push({ from: p.handle, text: clean(written[mine - 1], MAX_SAY), at: Date.now() + 1 });
        save();
        thread(p.handle);
        sendToGame({ type: 'baboc_chat', to: p.handle, text });
        if (isCrisis(text)) send(ws, { type: 'notice', kind: 'help', text: HELP });
        return;
      }
      case 'campus': {
        const history = await askGame({ type: 'chat_load' });
        if (!history?.ok) {
          send(ws, { type: 'campus', messages: store.campus, offline: true, why: history ? String(history.message ?? '') : 'Phòng Sân trường cần NEH School đang chạy (vào một chương bất kỳ).' });
          return;
        }
        const seen = new Set(store.campus.map((m) => m.id));
        for (const m of (history.messages ?? []).map(campusMessage).filter(Boolean)) if (!seen.has(m.id)) store.campus.push(m);
        store.campus.sort((a, b) => a.at - b.at);
        store.campus = store.campus.slice(-100);
        broadcast({ type: 'campus', messages: store.campus, mine: history.name });
        return;
      }
      case 'score': {
        const game = GAMES.find((g) => g.id === message.game);
        const score = Math.floor(Number(message.score));
        if (!game || !Number.isFinite(score) || score < 0 || score > 1e7) return;
        if (score > (store.best[game.id] ?? 0)) {
          store.best[game.id] = score;
          save();
          broadcast({ type: 'best', best: store.best });
        }
        return;
      }
      case 'react_reel': {
        const reel = store.reels.find((r) => r.id === String(message.id));
        if (!reel) return;
        reel.reacts = reel.reacts.includes(who.handle) ? reel.reacts.filter((h) => h !== who.handle) : [...reel.reacts, who.handle];
        save();
        broadcast({ type: 'reel_update', reel });
        return;
      }
      case 'comment_reel': {
        const reel = store.reels.find((r) => r.id === String(message.id));
        const text = clean(message.text, MAX_COMMENT);
        if (!reel || !text) return;
        reel.comments = [...reel.comments, { id: crypto.randomBytes(4).toString('hex'), author: who, text, at: Date.now() }].slice(-50);
        save();
        broadcast({ type: 'reel_update', reel });
        if (isCrisis(text)) send(ws, { type: 'notice', kind: 'help', text: HELP });
        return;
      }
      case 'remove_reel': {
        const reel = store.reels.find((r) => r.id === String(message.id));
        if (!reel || reel.from !== 'player') return;
        store.reels = store.reels.filter((r) => r !== reel);
        Reels.remove(reel.src.slice('/reels/v/'.length), store.file);
        save();
        broadcast({ type: 'reel_remove', id: reel.id });
        return;
      }
      case 'share': {
        const game = GAMES.find((g) => g.id === message.game);
        const score = Math.floor(Number(message.score));
        if (!game || !Number.isFinite(score) || score < 0 || score > 1e7) return;
        addPost(`${game.icon} Mình vừa đạt ${score.toLocaleString('vi-VN')} điểm trong ${game.name} trên Baboc. Ai phá được kỷ lục này không?`, 'player', who);
        send(ws, { type: 'notice', kind: 'info', text: 'Đã chia sẻ lên bảng tin.' });
        return;
      }
      default:
    }
  }

  const campusMessage = (m) => (m && m.text ? { id: String(m.id ?? `${m.ts}-${m.name}`), name: clean(m.name, 40) || 'Người chơi', text: clean(m.text, MAX_SAY), at: Date.parse(m.ts) || Number(m.at) || Date.now() } : null);

  // What the game sends: the story's posts, answers and accepted requests, and the campus chat.
  function fromGame(message) {
    switch (message?.type) {
      case 'baboc_post': {
        const name = clean(message.author, 60);
        const text = clean(message.text, MAX_POST);
        if (!name || !text) return;
        const p = store.people.find((x) => x.name === name);
        addPost(text, 'game', { name, handle: p?.handle ?? fold(name).replace(/[^a-z0-9]+/g, '-'), color: COLOURS[name.length % COLOURS.length], art: p?.art });
        broadcast({ type: 'notice', kind: 'new', text: `${name} vừa đăng bài mới.` });
        return;
      }
      case 'baboc_reply': {
        const p = person(String(message.from));
        const text = clean(message.text, MAX_SAY);
        if (!p || !text) return;
        store.threads[p.handle] = [...(store.threads[p.handle] ?? []), { from: p.handle, text, at: Date.now() }].slice(-200);
        save();
        thread(p.handle);
        broadcast({ type: 'notice', kind: 'new', text: `${p.name}: ${text}`, link: `/tin-nhan?c=${p.handle}` });
        return;
      }
      case 'baboc_friend': {
        const p = person(String(message.handle));
        if (!p) return;
        store.requests = store.requests.filter((h) => h !== p.handle);
        if (message.accept && !store.friends.includes(p.handle)) store.friends.push(p.handle);
        save();
        broadcast({ type: 'people', people: peopleView() });
        if (message.accept) broadcast({ type: 'notice', kind: 'new', text: `${p.name} đã chấp nhận lời mời kết bạn.` });
        return;
      }
      case 'chat_in': {
        const m = campusMessage(message);
        if (!m || store.campus.some((x) => x.id === m.id)) return;
        store.campus = [...store.campus, m].slice(-100);
        broadcast({ type: 'campus_in', message: m });
        return;
      }
      default:
    }
  }

  // A reel uploaded by the page (POST /reels/tai-len, the video as the body).
  async function upload(req, url) {
    if (url.pathname !== '/reels/tai-len' || req.headers['x-baboc-token'] !== token) return [403, 'Forbidden'];
    const got = await Reels.receive(req, store.file);
    if (got.error) return [400, JSON.stringify({ ok: false, message: got.error }), { 'content-type': 'application/json' }];
    const game = GAMES.find((g) => g.id === url.searchParams.get('g'));
    const caption = clean(url.searchParams.get('c'), 150) || (game ? `${game.icon} Một ván ${game.name}` : '');
    const reel = { id: got.file.split('.')[0], from: 'player', author: me(), src: `/reels/v/${got.file}`, caption, at: Date.now(), reacts: [], comments: [] };
    store.reels.unshift(reel);
    for (const old of store.reels.slice(MAX_REELS)) if (old.from === 'player') Reels.remove(old.src.slice('/reels/v/'.length), store.file);
    store.reels = store.reels.slice(0, MAX_REELS);
    save();
    broadcast({ type: 'reel', reel });
    return [200, JSON.stringify({ ok: true, id: reel.id }), { 'content-type': 'application/json' }];
  }

  return {
    token,
    accept,
    attach,
    fromGame,
    upload,
    file: (pathname) => {
      if (pathname === '/font/quicksand.ttf') return [200, fs.readFileSync(path.join(__dirname, '..', '..', 'assets', 'fonts', 'Quicksand-Variable.ttf')), { 'content-type': 'font/ttf', 'cache-control': 'max-age=86400' }];
      return pathname.startsWith('/reels/v/') ? Reels.serve(pathname, store.file) ?? [404, 'Not found'] : null;
    },
    storyPost: (m) => fromGame({ type: 'baboc_post', ...m }),
    setGame(on) { gameOnline = on; live(); },
    close() { for (const ws of sockets) ws.terminate(); },
  };
}

// --- Pages --------------------------------------------------------------------------------------
// Look: soft lavender page, white cards with a gentle shadow, violet as the brand colour and coral
// for what is new; Quicksand (assets/fonts, OFL) for the logo and headings, line icons drawn here.

const ICON = {
  home: '<path d="M3 11.5 12 4l9 7.5"/><path d="M5.5 10v9.5h13V10"/><path d="M10 19.5v-5h4v5"/>',
  reels: '<rect x="3.5" y="3.5" width="17" height="17" rx="4"/><path d="M3.5 8.5h17M8 3.5l3 5M13.5 3.5l3 5"/><path d="m10.5 12 4 2.5-4 2.5z"/>',
  friends: '<circle cx="9" cy="8.5" r="3.5"/><path d="M2.5 19.5c.8-3.6 3.4-5.5 6.5-5.5s5.7 1.9 6.5 5.5"/><circle cx="17" cy="9" r="2.6"/><path d="M16.5 14c2.6 0 4.4 1.6 5 4.5"/>',
  chat: '<path d="M4 18.5 5.2 15A7.5 7 0 1 1 8.4 18z"/><path d="M8.5 11h7M8.5 14h4.5"/>',
  games: '<rect x="2.5" y="7" width="19" height="11" rx="5.5"/><path d="M7 10.5v4M5 12.5h4"/><circle cx="15.5" cy="11.5" r="1"/><circle cx="18" cy="13.5" r="1"/>',
  user: '<circle cx="12" cy="8.5" r="4"/><path d="M4.5 20c1-4 4-6 7.5-6s6.5 2 7.5 6"/>',
  search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>',
  heart: '<path d="M12 20s-7.5-4.6-7.5-10A4.3 4.3 0 0 1 12 7.4 4.3 4.3 0 0 1 19.5 10c0 5.4-7.5 10-7.5 10z"/>',
  comment: '<path d="M4 18.5 5.2 15A7.5 7 0 1 1 8.4 18z"/>',
  trash: '<path d="M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13"/>',
  send: '<path d="m4 12 16-7.5-5 15.5-3-6.5z"/><path d="m12 13.5 8-9"/>',
  upload: '<path d="M12 16V4M7 9l5-5 5 5"/><path d="M4.5 15v4.5h15V15"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  sound: '<path d="M4 9.5h3.5L12 6v12l-4.5-3.5H4z"/><path d="M16 9.5a4 4 0 0 1 0 5"/>',
  mute: '<path d="M4 9.5h3.5L12 6v12l-4.5-3.5H4z"/><path d="m16 10 4 4M20 10l-4 4"/>',
  trophy: '<path d="M8 4.5h8v4a4 4 0 0 1-8 0z"/><path d="M8 6H5v1.5A3 3 0 0 0 8 10.5M16 6h3v1.5a3 3 0 0 1-3 3M12 12.5V16M8.5 19.5h7M9.5 16h5v3.5h-5z"/>',
  bolt: '<path d="M13 3 5 13.5h6L10 21l8-10.5h-6z"/>',
};
const icon = (name, size = 22) => `<svg class="i" width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true">${ICON[name]}</svg>`;

const CSS = `
@font-face{font-family:Quicksand;src:url(/font/quicksand.ttf) format("truetype");font-weight:300 700}
:root{--bg:#f4f3fb;--card:#fff;--ink:#1d1b2f;--dim:#6b6880;--soft:#9a97ad;--line:#ece9f6;--fill:#f1eff9;--pri:#6d4aff;--pri2:#a26bff;--pri-soft:#efeaff;--acc:#ff6b5c;--ok:#22b07d;
--r:18px;--shadow:0 1px 2px #1d1b2f0d,0 6px 22px #1d1b2f0d}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.55 "Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}
a{color:inherit;text-decoration:none}h1,h2,h3,.title,.logo{font-family:Quicksand,"Segoe UI",sans-serif;font-weight:700;letter-spacing:-.2px}
.i{fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round;flex:none}
header{position:sticky;top:0;z-index:5;height:64px;background:#ffffffd9;backdrop-filter:saturate(1.4) blur(14px);border-bottom:1px solid var(--line);display:grid;grid-template-columns:1fr auto 1fr;align-items:center;padding:0 20px;gap:16px}
.brand{display:flex;align-items:center;gap:14px;min-width:0}.logo{font-size:30px;line-height:1;letter-spacing:-1px;background:linear-gradient(100deg,var(--pri),var(--pri2) 60%,var(--acc));-webkit-background-clip:text;background-clip:text;color:transparent}
.find{display:flex;align-items:center;gap:8px;height:40px;width:100%;max-width:270px;background:var(--fill);border-radius:20px;padding:0 14px;color:var(--soft)}.find input{border:0;background:none;outline:0;font:inherit;color:var(--ink);width:100%}
.tabs{display:flex;gap:6px}.tabs a{position:relative;display:flex;flex-direction:column;align-items:center;gap:1px;min-width:74px;padding:6px 10px 5px;border-radius:14px;color:var(--soft);font-size:11.5px;font-weight:600}
.tabs a:hover{background:var(--fill);color:var(--ink)}.tabs a.on{color:var(--pri);background:var(--pri-soft)}
.badge{position:absolute;top:3px;right:16px;background:var(--acc);color:#fff;border-radius:9px;font-size:10.5px;font-weight:700;min-width:17px;height:17px;display:none;place-items:center;padding:0 4px;box-shadow:0 0 0 2px #fff}
.right{display:flex;justify-content:flex-end;align-items:center;gap:12px}.live{display:flex;align-items:center;gap:7px;font-size:12.5px;color:var(--dim);background:var(--fill);border-radius:16px;padding:5px 11px;white-space:nowrap}
.dot{width:8px;height:8px;border-radius:50%;background:#c4c1d4}.dot.on{background:var(--ok);box-shadow:0 0 0 3px #22b07d2e;animation:beat 2.4s infinite}@keyframes beat{50%{box-shadow:0 0 0 6px #22b07d10}}
.me{display:flex;align-items:center;gap:9px;font-weight:600;padding:3px 12px 3px 3px;border-radius:22px}.me:hover{background:var(--fill)}
.face{width:40px;height:40px;border-radius:50%;display:grid;place-items:center;color:#fff;font:700 16px Quicksand,sans-serif;flex:none;overflow:hidden;position:relative;background:linear-gradient(135deg,var(--pri),var(--pri2))}
.face img{position:absolute;width:190%;left:-45%;top:-4%}.face.s{width:32px;height:32px;font-size:13px}.face.lg{width:76px;height:76px;font-size:30px}.face.xl{width:156px;height:156px;font-size:58px;border:5px solid #fff;box-shadow:var(--shadow)}
.card{background:var(--card);border-radius:var(--r);box-shadow:var(--shadow);padding:16px 18px;margin-bottom:16px}.muted{color:var(--dim)}
.page{display:grid;grid-template-columns:290px minmax(0,620px) 300px;gap:24px;justify-content:center;padding:22px 20px 40px}.one{max-width:1080px;margin:0 auto;padding:22px 20px 40px}
aside{position:sticky;top:86px;align-self:start;display:flex;flex-direction:column;gap:16px}
.mini{padding:0;overflow:hidden}.mini .band{height:62px;background:linear-gradient(110deg,var(--pri),var(--pri2) 55%,var(--acc))}.mini .who{display:flex;gap:12px;align-items:flex-end;padding:0 16px;margin-top:-26px}
.mini .face{border:3px solid #fff;width:58px;height:58px;font-size:22px}.mini .who>div{padding-top:30px}.mini b{font-size:16px}.mini .stats{display:grid;grid-template-columns:repeat(3,1fr);text-align:center;padding:12px 6px 14px;font-size:12px;color:var(--dim)}.mini .stats b{display:block;font-size:17px;color:var(--ink)}
.nav a{display:flex;align-items:center;gap:12px;padding:8px 10px;border-radius:12px;font-weight:600}.nav a:hover{background:var(--fill)}.nav .ico{width:36px;height:36px;border-radius:11px;display:grid;place-items:center;color:#fff}
.nav h4{margin:12px 10px 6px;font-size:12px;letter-spacing:.6px;text-transform:uppercase;color:var(--soft)}
.c1{background:linear-gradient(135deg,#6d4aff,#9b7bff)}.c2{background:linear-gradient(135deg,#ff6b5c,#ff9f7a)}.c3{background:linear-gradient(135deg,#22b07d,#5ad3a0)}.c4{background:linear-gradient(135deg,#f0a531,#f7c96b)}.c5{background:linear-gradient(135deg,#3a7bd5,#6aa6f2)}.c6{background:linear-gradient(135deg,#b84fa0,#e07fc5)}
.box h3{margin:0 0 10px;font-size:16px;display:flex;align-items:center;justify-content:space-between}.box h3 a{font:600 13px "Segoe UI",sans-serif;color:var(--pri)}
.row{display:flex;align-items:center;gap:11px;padding:7px 6px;border-radius:12px}.row:hover{background:var(--fill)}.row small{display:block;color:var(--dim);font-size:12.5px}.row b{font-weight:600}
.online{position:relative}.online:after{content:"";position:absolute;right:0;bottom:1px;width:11px;height:11px;border-radius:50%;background:var(--ok);border:2px solid #fff}
.gtile{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}.gtile a{border-radius:14px;padding:10px 6px;text-align:center;color:#fff;font-size:12px;font-weight:600}.gtile a span{display:block;font-size:22px}.gtile a small{display:block;opacity:.85;font-weight:500}
.stories{display:grid;grid-auto-flow:column;grid-auto-columns:118px;gap:10px;overflow-x:auto;padding-bottom:4px;margin-bottom:16px;scrollbar-width:none}
.story{position:relative;height:196px;border-radius:16px;overflow:hidden;background:linear-gradient(180deg,#ece7ff,#d8cfff);box-shadow:var(--shadow)}.story img{position:absolute;left:50%;transform:translateX(-50%);height:290px;bottom:-110px}
.story:after{content:"";position:absolute;inset:0;background:linear-gradient(180deg,transparent 45%,#1d1b2fb3)}.story b{position:absolute;left:10px;right:10px;bottom:9px;color:#fff;z-index:1;font-size:13.5px;line-height:1.2}
.story.make{display:flex;flex-direction:column;justify-content:flex-end;align-items:center;background:linear-gradient(160deg,var(--pri),var(--pri2));color:#fff;padding:12px;text-align:center}.story.make:after{display:none}.story.make .plus{width:44px;height:44px;border-radius:50%;background:#ffffff33;display:grid;place-items:center;margin-bottom:auto;margin-top:38px}.story.make b{position:static;font-size:13.5px}
.compose .top{display:flex;gap:12px;align-items:flex-start}.compose textarea{flex:1;border:0;background:var(--fill);border-radius:22px;padding:11px 16px;font:inherit;font-size:15.5px;resize:none;min-height:46px;outline:0}.compose textarea:focus{background:#ebe7fb}
.compose .bar{display:flex;align-items:center;gap:6px;border-top:1px solid var(--line);margin-top:12px;padding-top:10px}.chip{display:inline-flex;align-items:center;gap:7px;border-radius:12px;padding:7px 12px;font-size:13.5px;font-weight:600;color:var(--dim)}.chip:hover{background:var(--fill)}
.compose .count{margin-left:auto;margin-right:6px;font-size:12px;color:var(--soft)}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:7px;border:0;border-radius:12px;padding:9px 18px;font:600 14.5px "Segoe UI",Roboto,sans-serif;background:linear-gradient(135deg,var(--pri),#8a62ff);color:#fff;cursor:pointer;box-shadow:0 3px 10px #6d4aff40}
.btn:hover{filter:brightness(1.06)}.btn:disabled{background:#d6cff5;box-shadow:none;cursor:default}.btn.soft{background:var(--pri-soft);color:var(--pri);box-shadow:none}.btn.grey{background:var(--fill);color:var(--dim);box-shadow:none}.btn.wide{width:100%}
.post{padding:16px 18px 10px}.post .head{display:flex;gap:11px;align-items:center}.post .head b{display:block;font-weight:600}.post .head small{color:var(--soft);font-size:12.5px}
.more{margin-left:auto;border:0;background:none;color:var(--soft);cursor:pointer;width:34px;height:34px;border-radius:50%;display:grid;place-items:center}.more:hover{background:var(--fill);color:var(--acc)}
.post p{margin:12px 2px 12px;font-size:15.5px;white-space:pre-wrap;word-wrap:break-word}.tally{display:flex;justify-content:space-between;color:var(--dim);font-size:13.5px;padding:2px 2px 8px}.tally .hearts{display:inline-flex;align-items:center;gap:5px}.tally .hearts i{width:20px;height:20px;border-radius:50%;background:linear-gradient(135deg,var(--acc),#ff9a8d);display:inline-grid;place-items:center;color:#fff;font-style:normal;font-size:11px}
.acts{display:grid;grid-template-columns:1fr 1fr;gap:6px;border-top:1px solid var(--line);padding-top:6px}.acts button{display:flex;align-items:center;justify-content:center;gap:7px;border:0;background:none;padding:8px;font:600 14px "Segoe UI",sans-serif;color:var(--dim);border-radius:12px;cursor:pointer}.acts button:hover{background:var(--fill)}
.acts button.on{color:var(--acc)}.acts button.on .i{fill:var(--acc);stroke:var(--acc)}
.says{margin-top:6px}.say{display:flex;gap:8px;margin:8px 0}.say div{background:var(--fill);border-radius:4px 16px 16px 16px;padding:7px 12px}.say b{display:block;font-size:12.5px;font-weight:600}
.reply{display:flex;gap:8px;align-items:center;margin:8px 0 6px}.reply input{flex:1;border:0;background:var(--fill);border-radius:18px;padding:9px 14px;font:inherit;outline:0}
.empty{text-align:center;color:var(--dim);padding:40px 18px}.empty .art{width:72px;height:72px;margin:0 auto 12px;border-radius:22px;display:grid;place-items:center;color:#fff}.empty b{display:block;color:var(--ink);font:700 19px Quicksand,sans-serif;margin-bottom:4px}
.profile{max-width:980px;margin:0 auto}.cover{height:300px;border-radius:0 0 26px 26px;background:radial-gradient(circle at 20% 20%,#ffffff2e 0 12%,transparent 13%),radial-gradient(circle at 80% 70%,#ffffff22 0 18%,transparent 19%),linear-gradient(120deg,var(--pri),var(--pri2) 55%,var(--acc))}
.phead{display:flex;align-items:flex-end;gap:22px;padding:0 34px;margin-top:-64px}.phead h1{margin:0;font-size:34px}.phead .muted{font-size:14px}.ptabs{display:flex;gap:6px;border-top:1px solid var(--line);margin:18px 30px 0;padding-top:6px}.ptabs span{padding:9px 14px;border-radius:12px;font-weight:600;color:var(--dim)}.ptabs span.on{color:var(--pri);background:var(--pri-soft)}
.phead + .ptabs{margin-top:22px}
.ph{display:flex;align-items:center;justify-content:space-between;margin:6px 4px 14px}.ph h1{margin:0;font-size:28px}.ph h2{margin:26px 0 12px;font-size:19px}
.people{display:grid;grid-template-columns:repeat(4,1fr);gap:14px}.person{background:var(--card);border-radius:var(--r);box-shadow:var(--shadow);overflow:hidden;display:flex;flex-direction:column;transition:transform .15s}.person:hover{transform:translateY(-2px)}
.person .pic{height:200px;background:radial-gradient(ellipse at 50% 100%,#d9cfff,#f1edff 70%);display:flex;align-items:flex-end;justify-content:center;overflow:hidden;position:relative}.person .pic img{height:270px;margin-bottom:-78px}
.person .tag{position:absolute;top:10px;left:10px;background:#ffffffd9;border-radius:10px;padding:2px 9px;font-size:11.5px;font-weight:600;color:var(--pri)}
.person .body{padding:12px 14px 14px;display:flex;flex-direction:column;gap:4px;flex:1}.person b{font:700 17px Quicksand,sans-serif}.person small{color:var(--dim);flex:1;margin-bottom:8px}
.pills{display:flex;flex-wrap:wrap;gap:8px}.pill{display:inline-flex;align-items:center;gap:6px;background:var(--pri-soft);color:var(--pri);border-radius:16px;padding:6px 12px;font-weight:600;font-size:13.5px}
.chat{display:grid;grid-template-columns:330px 1fr;height:calc(100vh - 108px);background:var(--card);border-radius:22px;box-shadow:var(--shadow);overflow:hidden}
.threads{border-right:1px solid var(--line);overflow:auto;padding-bottom:10px}.threads h2{margin:18px 18px 10px;font-size:22px}.threads a{display:flex;gap:11px;align-items:center;padding:9px 12px;margin:2px 8px;border-radius:14px}.threads a:hover{background:var(--fill)}.threads a.on{background:var(--pri-soft)}
.threads a b{font-weight:600}.threads a small{display:block;color:var(--dim);font-size:12.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:210px}.campus-ico{width:40px;height:40px;border-radius:50%;display:grid;place-items:center;color:#fff;flex:none}
.room{display:flex;flex-direction:column;min-width:0;background:linear-gradient(180deg,#fff,#faf9ff)}.room .top{display:flex;gap:11px;align-items:center;padding:12px 18px;border-bottom:1px solid var(--line);background:#fff}.room .top b{font-weight:700}.room .top small{display:block;color:var(--dim);font-size:12.5px}
.msgs{flex:1;overflow:auto;padding:18px 22px;display:flex;flex-direction:column;gap:4px}.line{display:flex;gap:8px;align-items:flex-end;max-width:72%}.line.mine{align-self:flex-end;flex-direction:row-reverse}
.msg{padding:9px 14px;border-radius:20px 20px 20px 6px;background:var(--fill);word-wrap:break-word;min-width:0}.line.mine .msg{background:linear-gradient(135deg,var(--pri),#8a62ff);color:#fff;border-radius:20px 20px 6px 20px}
.from{display:flex;gap:8px;align-items:center;font-size:12px;color:var(--dim);margin:8px 0 2px 2px}.from button{border:0;background:var(--pri-soft);color:var(--pri);border-radius:10px;padding:1px 8px;font-size:11.5px;font-weight:600;cursor:pointer}
.meta{font-size:12px;color:var(--soft);text-align:center;margin:8px 0}.send{display:flex;gap:8px;padding:12px 16px;border-top:1px solid var(--line);background:#fff}.send input{flex:1;border:0;background:var(--fill);border-radius:22px;padding:11px 16px;font:inherit;outline:0}
.send .btn{border-radius:50%;width:44px;height:44px;padding:0}
.games{display:grid;grid-template-columns:270px 1fr;gap:20px}.pick{display:flex;flex-direction:column;gap:10px}.pick a{display:flex;gap:12px;align-items:center;padding:12px;border-radius:var(--r);background:var(--card);box-shadow:var(--shadow);border:2px solid transparent}.pick a.on{border-color:var(--pri)}
.pick .gi{width:50px;height:50px;border-radius:15px;display:grid;place-items:center;font-size:26px}.pick b{font:700 16px Quicksand,sans-serif}.pick small{display:flex;align-items:center;gap:4px;color:var(--dim);font-size:12.5px}
.arena{background:radial-gradient(ellipse at 50% 0%,#2e2a52,#17162a 70%);color:#fff;border-radius:24px;box-shadow:var(--shadow);padding:22px;display:flex;flex-direction:column;align-items:center;gap:14px}
.arena h2{margin:0;font-size:26px}.arena p{margin:0;color:#c9c5e6;text-align:center;max-width:540px;font-size:14px}.arena canvas{border-radius:14px;max-width:100%;box-shadow:0 10px 30px #0006}
.scores{display:flex;gap:10px;flex-wrap:wrap;justify-content:center}.scores span{background:#ffffff14;border-radius:12px;padding:7px 12px;font-size:13.5px}.scores b{font-size:16px}
.arena .btn.soft{background:#ffffff1f;color:#fff}.arena .btn.soft:disabled{background:#ffffff0f;color:#ffffff66}.arena .note{font-size:12.5px;color:#a9a4cf}
.toast{position:fixed;left:22px;bottom:22px;z-index:9;max-width:390px;background:#1d1b2f;color:#fff;border-radius:16px;padding:13px 16px;box-shadow:0 10px 30px #1d1b2f55;display:none}.toast.help{background:#fff;color:var(--ink);border-left:5px solid var(--acc)}
${Reels.CSS}
@media (max-width:1180px){.page{grid-template-columns:minmax(0,640px)}aside{display:none}.people{grid-template-columns:repeat(2,1fr)}header{grid-template-columns:auto 1fr auto}.find{display:none}.tabs a{min-width:56px}.live span:last-child{display:none}}
`;

const colourOf = (author) => author.color || COLOURS[[...author.name].reduce((s, c) => s + c.charCodeAt(0), 0) % COLOURS.length];
const face = (author, size = '') => `<span class="face${size ? ` ${size}` : ''}"${author.art ? '' : ` style="background:linear-gradient(135deg,${escape(colourOf(author))},${escape(colourOf(author))}aa)"`}>${author.art ? `<img src="${escape(ART(author.art))}" alt="">` : escape(author.name[0] ?? '?')}</span>`;
const ago = (at) => {
  const s = Math.max(0, Math.round((Date.now() - at) / 1000));
  if (s < 60) return 'Vừa xong';
  if (s < 3600) return `${Math.floor(s / 60)} phút`;
  if (s < 86400) return `${Math.floor(s / 3600)} giờ`;
  return `${Math.floor(s / 86400)} ngày`;
};

function postHtml(post, self) {
  const liked = post.reacts.includes(self.handle);
  const says = post.comments.map((c) => `<div class="say">${face(c.author, 's')}<div><b>${escape(c.author.name)}</b>${escape(c.text)}</div></div>`).join('');
  return `<article class="card post" data-id="${escape(post.id)}"><div class="head">${face(post.author)}<div><b>${escape(post.author.name)}</b><small>${ago(post.at)} · Công khai</small></div>${post.from === 'player' ? `<button class="more" data-act="remove" title="Xóa">${icon('trash', 18)}</button>` : ''}</div>
<p>${escape(post.text)}</p><div class="tally"><span>${post.reacts.length ? `<span class="hearts"><i>♥</i>${post.reacts.length}</span>` : ''}</span><span>${post.comments.length ? `${post.comments.length} bình luận` : ''}</span></div>
<div class="acts"><button data-act="react" class="${liked ? 'on' : ''}">${icon('heart', 19)}${liked ? 'Đã thích' : 'Thích'}</button><button data-act="focus">${icon('comment', 19)}Bình luận</button></div>
<div class="says">${says}</div><form class="reply" data-act="comment">${face(self, 's')}<input name="text" maxlength="${MAX_COMMENT}" placeholder="Viết bình luận…" autocomplete="off"></form></article>`;
}

const EMPTY = `<div class="card empty" id="empty"><div class="art c1">${icon('bolt', 34)}</div><b>Chưa có bài viết nào</b>Hãy là người đầu tiên đăng lên Baboc.</div>`;

function page(title, active, main, ws, data = {}) {
  const self = me();
  const tabs = [['/', 'Trang chủ', 'home', 'home'], ['/reels', 'Reels', 'reels', 'reels'], ['/ban-be', 'Bạn bè', 'friends', 'friends'], ['/tin-nhan', 'Tin nhắn', 'chat', 'chat'], ['/tro-choi', 'Trò chơi', 'games', 'games']]
    .map(([href, label, id, ico]) => `<a href="${href}" class="${active === id ? 'on' : ''}">${icon(ico, 23)}<span>${label}</span>${id === 'chat' ? '<span class="badge" id="unread"></span>' : ''}</a>`).join('');
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><title>${escape(title)} | Baboc</title><style>${CSS}</style></head><body data-page="${active}">
<header><div class="brand"><a class="logo" href="/">baboc</a><form class="find" action="/tim">${icon('search', 18)}<input name="q" placeholder="Tìm kiếm trên Baboc"></form></div><nav class="tabs">${tabs}</nav>
<div class="right"><span class="live"><span class="dot" id="dot"></span><span id="livetext">Đang kết nối…</span></span><a class="me" href="/${self.handle}">${face(self, 's')}${escape(self.name.split(' ')[0])}</a></div></header>
${main}<div class="toast" id="toast"></div>
${active === 'games' ? `<script>${GAMES_SCRIPT}</script>` : ''}<script>window.BABOC = ${JSON.stringify(data).replace(/</g, '\\u003c')};</script><script>${client(ws, self)}</script></body></html>`;
}

const feed = (posts, self) => (posts.length ? posts.map((p) => postHtml(p, self)).join('') : EMPTY);
const TINT = { 'xep-gach': 'c4', 'cu-vuot-cot': 'c5', 'ran-san-moi': 'c3' };

function sides(self) {
  const friends = store.people.filter(isFriend);
  const mine = store.posts.filter((p) => p.author.handle === self.handle).length;
  const left = `<aside><a class="card mini" href="/${self.handle}"><div class="band"></div><div class="who">${face(self)}<div><b>${escape(self.name)}</b><div class="muted" style="font-size:12.5px">@${escape(self.handle)} · Bến Trầu</div></div></div>
<div class="stats"><span><b>${mine}</b>bài viết</span><span><b>${friends.length}</b>bạn bè</span><span><b>${store.reels.filter((r) => r.from === 'player').length}</b>reels</span></div></a>
<nav class="card nav"><a href="/"><span class="ico c1">${icon('home', 19)}</span>Bảng tin</a><a href="/reels"><span class="ico c2">${icon('reels', 19)}</span>Reels</a><a href="/ban-be"><span class="ico c3">${icon('friends', 19)}</span>Bạn bè</a><a href="/tin-nhan"><span class="ico c5">${icon('chat', 19)}</span>Tin nhắn</a><a href="/tro-choi"><span class="ico c4">${icon('games', 19)}</span>Trò chơi</a>
<h4>Lối tắt</h4><a href="https://langta.vn/"><span class="ico c3">🌾</span>Làng Ta</a><a href="https://soichi.vn/"><span class="ico c6">🧵</span>Sợi Chỉ</a><a href="https://store-nehschool.com/"><span class="ico c2">🛍️</span>NEH School Store</a></nav></aside>`;
  const games = GAMES.map((g) => `<a class="${TINT[g.id]}" href="/tro-choi?g=${g.id}"><span>${g.icon}</span>${escape(g.name)}<small>${icon('trophy', 12)} <b data-best="${g.id}">${(store.best[g.id] ?? 0).toLocaleString('vi-VN')}</b></small></a>`).join('');
  const right = `<aside><div class="card box"><h3>Trực tiếp</h3><div class="row"><span class="campus-ico c1">${icon('bolt', 19)}</span><span><b id="tabs">—</b><small id="gamestate">NEH School: chưa mở</small></span></div></div>
<div class="card box"><h3>Người liên hệ <a href="/tin-nhan">Xem tất cả</a></h3>${friends.map((p) => `<a class="row" href="/tin-nhan?c=${escape(p.handle)}">${face(p)}<span><b>${escape(p.name)}</b><small>${escape(p.role)}</small></span></a>`).join('')}
<a class="row" href="/tin-nhan?c=${CAMPUS}"><span class="campus-ico c2">🏫</span><span><b>Sân trường NEH</b><small>Người chơi NEH School Online</small></span></a></div>
<div class="card box"><h3>Trò chơi <a href="/tro-choi">Chơi ngay</a></h3><div class="gtile">${games}</div></div></aside>`;
  return [left, right];
}

function stories(self) {
  const friends = store.people.filter(isFriend);
  return `<div class="stories"><a class="story make" href="/reels"><span class="plus">${icon('plus', 22)}</span><b>Tạo reel</b></a>${friends.map((p) => `<a class="story" href="/tin-nhan?c=${escape(p.handle)}"><img src="${escape(ART(p.art))}" alt=""><b>${escape(p.name)}</b></a>`).join('')}
<a class="story" href="/ban-be" style="background:linear-gradient(180deg,#fff1ee,#ffd9d3)"><b style="color:#fff">+ Tìm bạn ở Bến Trầu</b></a></div>`;
}

function personCard(p) {
  return `<div class="person" data-handle="${escape(p.handle)}"><div class="pic">${p.state === 'friend' ? '<span class="tag">Bạn bè</span>' : ''}<img src="${escape(ART(p.art))}" alt=""></div><div class="body"><b>${escape(p.name)}</b><small>${escape(p.role)}</small>
${p.state === 'friend' ? `<a class="btn soft wide" href="/tin-nhan?c=${escape(p.handle)}">${icon('chat', 17)}Nhắn tin</a>` : p.state === 'asked' ? '<button class="btn grey wide" disabled>Đã gửi lời mời</button>' : `<button class="btn wide" data-act="friend">${icon('plus', 17)}Kết bạn</button>`}</div></div>`;
}

function friendsPage(self, ws) {
  const view = peopleView();
  return page('Bạn bè', 'friends', `<div class="one"><div class="ph"><h1>Bạn bè</h1><span class="pill">${icon('friends', 17)}<span id="friendcount">${view.filter((p) => p.state === 'friend').length}</span> người bạn</span></div>
<div class="people" id="friends">${view.filter((p) => p.state === 'friend').map(personCard).join('')}</div>
<div class="ph"><h2>Những người bạn có thể biết · Bến Trầu</h2></div><div class="people" id="others">${view.filter((p) => p.state !== 'friend').map(personCard).join('')}</div>
<div class="ph"><h2>Người chơi NEH School Online bạn theo dõi</h2></div><div class="card" id="following">${store.following.length ? `<div class="pills">${store.following.map((n) => `<span class="pill">${icon('user', 15)}${escape(n)}</span>`).join('')}</div>` : '<span class="muted">Chưa theo dõi ai. Vào <a href="/tin-nhan?c=san-truong" style="color:var(--pri);font-weight:600">Sân trường NEH</a> để gặp người chơi khác.</span>'}</div></div>`, ws);
}

function chatPage(self, ws, url) {
  const friends = store.people.filter(isFriend);
  const open = url.searchParams.get('c') || friends[0]?.handle || CAMPUS;
  const list = [{ handle: CAMPUS, name: 'Sân trường NEH', role: 'Người chơi NEH School Online · trực tuyến' }, ...friends];
  const avatar = (p) => (p.handle === CAMPUS ? '<span class="campus-ico c2">🏫</span>' : face(p));
  const rows = list.map((p) => `<a href="/tin-nhan?c=${escape(p.handle)}" class="${p.handle === open ? 'on' : ''}" data-thread="${escape(p.handle)}">${avatar(p)}<span><b>${escape(p.name)}</b><small>${escape(p.role)}</small></span></a>`).join('');
  const who = list.find((p) => p.handle === open) ?? list[0];
  return page('Tin nhắn', 'chat', `<div class="one" style="max-width:1160px"><div class="chat"><div class="threads"><h2>Đoạn chat</h2>${rows}</div>
<div class="room"><div class="top">${avatar(who)}<div><b>${escape(who.name)}</b><small id="roomstate">${who.handle === CAMPUS ? 'Phòng chat chung của người chơi NEH School Online' : escape(who.role)}</small></div></div>
<div class="msgs" id="msgs"><div class="meta">Đang tải…</div></div><form class="send" id="sendform"><input name="text" maxlength="${MAX_SAY}" placeholder="Nhắn tin…" autocomplete="off"><button class="btn" title="Gửi">${icon('send', 19)}</button></form></div></div></div>`, ws, { open: who.handle, campus: CAMPUS, people: store.people.map(({ handle, name, art }) => ({ handle, name, art })) });
}

function gamesPage(self, ws, url) {
  const id = GAMES.some((g) => g.id === url.searchParams.get('g')) ? url.searchParams.get('g') : GAMES[0].id;
  const game = GAMES.find((g) => g.id === id);
  const pick = GAMES.map((g) => `<a href="/tro-choi?g=${g.id}" class="${g.id === id ? 'on' : ''}"><span class="gi ${TINT[g.id]}">${g.icon}</span><div><b>${escape(g.name)}</b><small>${icon('trophy', 13)}Kỷ lục: <b data-best="${g.id}">${(store.best[g.id] ?? 0).toLocaleString('vi-VN')}</b></small></div></a>`).join('');
  return page(game.name, 'games', `<div class="one"><div class="ph"><h1>Trò chơi</h1><span class="muted">Chơi, lập kỷ lục, chia sẻ hoặc lưu ván chơi thành reel.</span></div><div class="games"><div class="pick">${pick}</div>
<div class="arena"><h2>${game.icon} ${escape(game.name)}</h2><p>${escape(game.text)}</p><canvas id="board" tabindex="0"></canvas>
<div class="scores"><span>Điểm: <b id="score">0</b></span><span>${icon('trophy', 14)} Kỷ lục của bạn: <b data-best="${game.id}">${(store.best[game.id] ?? 0).toLocaleString('vi-VN')}</b></span></div>
<div class="scores"><button class="btn" id="play">Chơi lại</button><button class="btn soft" id="share" disabled>Chia sẻ lên bảng tin</button><button class="btn soft" id="reel" disabled>${icon('reels', 17)}Lưu thành reel</button></div>
<p class="note" id="reelnote">Ván chơi được quay lại (tối đa 60 giây) để bạn lưu thành reel.</p></div></div></div>`, ws, { game: id });
}

function reelHtml(reel, self) {
  const liked = reel.reacts.includes(self.handle);
  return `<section class="reel" data-reel="${escape(reel.id)}"><div class="screen"><video src="${escape(reel.src)}" loop muted playsinline preload="metadata"></video><button class="sound" data-act="sound" title="Âm thanh">${icon('mute', 18)}</button>
<div class="cap"><b>${face(reel.author, 's')}${escape(reel.author.name)}</b>${escape(reel.caption ?? '')}</div></div>
<div class="side"><button data-act="react_reel" class="${liked ? 'on' : ''}" title="Thích">${icon('heart', 22)}</button><span data-count="reacts">${reel.reacts.length}</span><button data-act="talk_reel" title="Bình luận">${icon('comment', 22)}</button><span data-count="comments">${reel.comments.length}</span>${reel.from === 'player' ? `<button data-act="remove_reel" title="Xóa">${icon('trash', 20)}</button>` : ''}</div></section>`;
}

function reelsPage(self, ws) {
  const list = store.reels.length ? store.reels.map((r) => reelHtml(r, self)).join('') : `<div class="none" id="noreels"><div class="art c2">${icon('reels', 34)}</div><b>Chưa có reel nào</b>Chơi một ván ở <a href="/tro-choi" style="color:#c7b8ff;font-weight:600">Trò chơi</a> rồi bấm «Lưu thành reel», hoặc tải video của bạn lên.</div>`;
  return page('Reels', 'reels', `<div class="reels" id="reels">${list}</div>
<div class="makebar"><label class="btn" style="cursor:pointer">${icon('upload', 18)}Tải video lên<input type="file" id="upload" accept="video/webm,video/mp4,video/quicktime" hidden></label><a class="btn soft" href="/tro-choi">${icon('games', 18)}Quay từ trò chơi</a></div>
<div class="reelsay" id="reelsay"><div class="sayhead"><b>Bình luận</b><button class="more" data-act="close_talk" title="Đóng">✕</button></div><div class="list" id="reelsaylist"></div><form id="reelsayform"><input name="text" maxlength="${MAX_COMMENT}" placeholder="Viết bình luận…" autocomplete="off"><button class="btn">Gửi</button></form></div>`, ws);
}

function render(url, { ws }) {
  const self = me();
  const route = url.pathname.replace(/\/+$/, '') || '/';
  if (route === '/') {
    const [left, right] = sides(self);
    const compose = `<div class="card compose"><form id="compose"><div class="top">${face(self)}<textarea name="text" maxlength="${MAX_POST}" placeholder="${escape(self.name.split(' ')[0])} ơi, bạn đang nghĩ gì thế?"></textarea></div>
<div class="bar"><a class="chip" href="/reels" style="color:var(--acc)">${icon('reels', 18)}Reel</a><a class="chip" href="/tro-choi" style="color:#d08a1d">${icon('games', 18)}Trò chơi</a><a class="chip" href="/ban-be" style="color:var(--ok)">${icon('friends', 18)}Bạn bè</a><span class="count" id="count">0/${MAX_POST}</span><button class="btn" id="send" disabled>Đăng</button></div></form></div>`;
    return [200, page('Bảng tin', 'home', `<div class="page">${left}<main>${stories(self)}${compose}<div id="feed">${feed(store.posts, self)}</div></main>${right}</div>`, ws)];
  }
  if (route === '/reels') return [200, reelsPage(self, ws)];
  if (route === '/ban-be') return [200, friendsPage(self, ws)];
  if (route === '/tin-nhan') return [200, chatPage(self, ws, url)];
  if (route === '/tro-choi') return [200, gamesPage(self, ws, url)];
  if (route === `/${self.handle}`) {
    const mine = store.posts.filter((p) => p.author.handle === self.handle);
    const friends = store.people.filter(isFriend);
    return [200, page(self.name, 'profile', `<div class="profile"><div class="cover"></div><div class="phead">${face(self, 'xl')}<div style="padding-bottom:12px"><h1>${escape(self.name)}</h1><div class="muted">${mine.length} bài viết · ${friends.length} bạn bè · Bến Trầu</div></div></div>
<div class="ptabs"><span class="on">Bài viết</span><a href="/reels"><span>Reels</span></a><a href="/ban-be"><span>Bạn bè</span></a></div>
<div class="page" style="grid-template-columns:300px minmax(0,620px)"><aside><div class="card box"><h3>Bạn bè <a href="/ban-be">Xem tất cả</a></h3>${friends.map((p) => `<a class="row" href="/tin-nhan?c=${escape(p.handle)}">${face(p)}<span><b>${escape(p.name)}</b><small>${escape(p.role)}</small></span></a>`).join('')}</div></aside>
<main><div id="feed" data-only="${escape(self.handle)}">${feed(mine, self)}</div></main></div></div>`, ws)];
  }
  if (route.startsWith('/bai/')) {
    const post = find(route.slice(5));
    if (!post) return [404, page('Không tìm thấy', '', '<div class="one" style="max-width:660px"><div class="card empty"><b>Bài viết không còn</b>Có thể nó đã bị xóa.</div></div>', ws)];
    return [200, page(post.author.name, '', `<div class="one" style="max-width:660px"><div id="feed" data-post="${escape(post.id)}">${postHtml(post, self)}</div></div>`, ws)];
  }
  if (route === '/tim') {
    const query = clean(url.searchParams.get('q'), 80);
    const found = query ? store.posts.filter((p) => fold(`${p.text} ${p.author.name}`).includes(fold(query))) : [];
    const people = query ? store.people.filter((p) => fold(`${p.name} ${p.role}`).includes(fold(query))) : [];
    const peopleHtml = people.length ? `<div class="card box"><h3>Mọi người</h3>${people.map((p) => `<a class="row" href="/ban-be">${face(p)}<span><b>${escape(p.name)}</b><small>${escape(p.role)}</small></span></a>`).join('')}</div>` : '';
    return [200, page(query || 'Tìm kiếm', '', `<div class="one" style="max-width:660px"><div class="ph"><h1>${query ? `Kết quả cho “${escape(query)}”` : 'Tìm trên Baboc'}</h1><span class="muted">${people.length} người · ${found.length} bài viết</span></div>${peopleHtml}<div id="feed" data-static="1">${found.length ? feed(found, self) : (people.length ? '' : '<div class="card empty"><b>Không có kết quả</b>Thử từ khác nhé.</div>')}</div></div>`, ws)];
  }
  return [404, page('Không tìm thấy', '', '<div class="one" style="max-width:660px"><div class="card empty"><b>Trang này không tồn tại</b><a href="/" style="color:var(--pri);font-weight:600">Về bảng tin</a></div></div>', ws)];
}

// The page's side of the live channel. Every open Baboc tab redraws from what comes back; the
// templates mirror postHtml / personCard / reelHtml above.
function client(ws, self) {
  return `(() => {
const ME = ${JSON.stringify(self)}, MAX = ${MAX_POST}, PAGE = document.body.dataset.page, DATA = window.BABOC || {};
const ICON = ${JSON.stringify(ICON)};
const icon = (n, s) => '<svg class="i" width="' + (s || 22) + '" height="' + (s || 22) + '" viewBox="0 0 24 24" aria-hidden="true">' + ICON[n] + '</svg>';
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const COLOURS = ${JSON.stringify(COLOURS)};
const colour = (a) => a.color || COLOURS[[...a.name].reduce((s, c) => s + c.charCodeAt(0), 0) % COLOURS.length];
const face = (a, size) => '<span class="face' + (size ? ' ' + size : '') + '"' + (a.art ? '' : ' style="background:linear-gradient(135deg,' + esc(colour(a)) + ',' + esc(colour(a)) + 'aa)"') + '>' + (a.art ? '<img src="https://store-nehschool.com/hinh/' + esc(a.art) + '.png" alt="">' : esc(a.name[0] || '?')) + '</span>';
const ago = (at) => { const s = Math.max(0, Math.round((Date.now() - at) / 1000)); return s < 60 ? 'Vừa xong' : s < 3600 ? Math.floor(s / 60) + ' phút' : s < 86400 ? Math.floor(s / 3600) + ' giờ' : Math.floor(s / 86400) + ' ngày'; };
const clock = (at) => new Date(at).toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' });
const html = (p) => { const liked = p.reacts.includes(ME.handle);
  return '<article class="card post" data-id="' + esc(p.id) + '"><div class="head">' + face(p.author) + '<div><b>' + esc(p.author.name) + '</b><small>' + ago(p.at) + ' · Công khai</small></div>' + (p.from === 'player' ? '<button class="more" data-act="remove" title="Xóa">' + icon('trash', 18) + '</button>' : '') + '</div>'
  + '<p>' + esc(p.text) + '</p><div class="tally"><span>' + (p.reacts.length ? '<span class="hearts"><i>♥</i>' + p.reacts.length + '</span>' : '') + '</span><span>' + (p.comments.length ? p.comments.length + ' bình luận' : '') + '</span></div>'
  + '<div class="acts"><button data-act="react" class="' + (liked ? 'on' : '') + '">' + icon('heart', 19) + (liked ? 'Đã thích' : 'Thích') + '</button><button data-act="focus">' + icon('comment', 19) + 'Bình luận</button></div>'
  + '<div class="says">' + p.comments.map((c) => '<div class="say">' + face(c.author, 's') + '<div><b>' + esc(c.author.name) + '</b>' + esc(c.text) + '</div></div>').join('') + '</div>'
  + '<form class="reply" data-act="comment">' + face(ME, 's') + '<input name="text" maxlength="${MAX_COMMENT}" placeholder="Viết bình luận…" autocomplete="off"></form></article>'; };
const EMPTY = ${JSON.stringify(EMPTY)};
const feed = document.getElementById('feed');
const wanted = (p) => feed && !feed.dataset.static && (!feed.dataset.only || p.author.handle === feed.dataset.only) && (!feed.dataset.post || p.id === feed.dataset.post);
const toast = (text, kind, link) => { const t = document.getElementById('toast'); t.innerHTML = esc(text) + (link ? ' <a href="' + esc(link) + '" style="color:#c7b8ff;font-weight:600">Xem</a>' : ''); t.className = 'toast' + (kind === 'help' ? ' help' : ''); t.style.display = 'block'; clearTimeout(t.timer); t.timer = setTimeout(() => { t.style.display = 'none'; }, kind === 'help' ? 15000 : 4500); };
const status = (on, text) => { document.getElementById('dot').className = 'dot' + (on ? ' on' : ''); document.getElementById('livetext').textContent = text; };
let socket, wait = 500, state = { threads: {}, campus: [], following: [], people: [], best: {}, reels: [] };
const send = (m) => { if (socket && socket.readyState === 1) { socket.send(JSON.stringify(m)); return true; } toast('Chưa kết nối được, thử lại sau giây lát.'); return false; };

// --- Messages ---
const msgs = document.getElementById('msgs');
const nameOf = (h) => (DATA.people || []).find((p) => p.handle === h) || { name: h, handle: h };
const bubble = (text, mine, who) => '<div class="line' + (mine ? ' mine' : '') + '">' + (mine || !who ? '' : face(who, 's')) + '<div class="msg">' + esc(text) + '</div></div>';
const drawRoom = () => { if (!msgs) return; let list;
  if (DATA.open === DATA.campus) {
    list = state.campus.map((m) => { const mine = m.name === state.mine; const follow = state.following.includes(m.name);
      return (mine ? '' : '<div class="from">' + esc(m.name) + ' · ' + clock(m.at) + ' <button data-follow="' + esc(m.name) + '">' + (follow ? '✓ Đang theo dõi' : '+ Theo dõi') + '</button></div>') + bubble(m.text, mine, null); }).join('');
    msgs.innerHTML = (state.campusWhy ? '<div class="meta">' + esc(state.campusWhy) + '</div>' : '') + (list || '<div class="meta">Chưa có tin nhắn nào ở Sân trường.</div>');
  } else {
    const thread = state.threads[DATA.open] || []; const them = nameOf(DATA.open);
    list = thread.map((m) => bubble(m.text, m.from === ME.handle, them)).join('');
    const waiting = thread.length && thread[thread.length - 1].from === ME.handle ? '<div class="meta">Đã gửi · ' + esc(them.name) + ' chưa trả lời</div>' : '';
    msgs.innerHTML = (list || '<div class="meta">Bắt đầu trò chuyện với ' + esc(them.name) + '.</div>') + waiting;
  }
  msgs.scrollTop = msgs.scrollHeight; };
const sendform = document.getElementById('sendform');
if (sendform) sendform.addEventListener('submit', (e) => { e.preventDefault(); const input = sendform.elements.text; if (input.value.trim() && send({ type: 'say', to: DATA.open, text: input.value })) input.value = ''; });

// --- Friends ---
const personCard = (p) => '<div class="person" data-handle="' + esc(p.handle) + '"><div class="pic">' + (p.state === 'friend' ? '<span class="tag">Bạn bè</span>' : '') + '<img src="https://store-nehschool.com/hinh/' + esc(p.art) + '.png" alt=""></div><div class="body"><b>' + esc(p.name) + '</b><small>' + esc(p.role) + '</small>'
  + (p.state === 'friend' ? '<a class="btn soft wide" href="/tin-nhan?c=' + esc(p.handle) + '">' + icon('chat', 17) + 'Nhắn tin</a>' : p.state === 'asked' ? '<button class="btn grey wide" disabled>Đã gửi lời mời</button>' : '<button class="btn wide" data-act="friend">' + icon('plus', 17) + 'Kết bạn</button>') + '</div></div>';
const drawPeople = () => { const f = document.getElementById('friends'), o = document.getElementById('others'); if (!f) return;
  f.innerHTML = state.people.filter((p) => p.state === 'friend').map(personCard).join(''); o.innerHTML = state.people.filter((p) => p.state !== 'friend').map(personCard).join('');
  document.getElementById('friendcount').textContent = state.people.filter((p) => p.state === 'friend').length; };

// --- Reels: uploads go to the hub with this page's token ---
const TOKEN = new URL(${JSON.stringify(ws)}).searchParams.get('token');
const upload = async (blob, query) => { const type = (blob.type || 'video/webm').split(';')[0];
  try { const r = await fetch('/reels/tai-len?' + new URLSearchParams(query), { method: 'POST', headers: { 'content-type': type, 'x-baboc-token': TOKEN }, body: blob });
    const out = await r.json(); toast(out.ok ? 'Đã đăng reel.' : out.message, 'info', out.ok ? '/reels' : null); return out.ok; } catch (e) { toast('Chưa đăng được reel.'); return false; } };

// --- Games ---
let score = 0, recorder = null, chunks = [], clip = null;
if (PAGE === 'games' && window.BabocGames) { const board = document.getElementById('board'), shown = document.getElementById('score'), share = document.getElementById('share'), reel = document.getElementById('reel');
  const record = () => { clip = null; chunks = []; reel.disabled = true;
    if (!board.captureStream || !window.MediaRecorder) { document.getElementById('reelnote').textContent = 'Trình duyệt này không quay được ván chơi.'; return; }
    try { recorder = new MediaRecorder(board.captureStream(30), { mimeType: 'video/webm' }); } catch (e) { recorder = null; return; }
    recorder.ondataavailable = (e) => { if (e.data.size) chunks.push(e.data); };
    recorder.onstop = () => { clip = new Blob(chunks, { type: 'video/webm' }); reel.disabled = clip.size < 100; };
    recorder.start(500); setTimeout(() => { if (recorder && recorder.state === 'recording') recorder.stop(); }, 60000); };
  const play = () => { score = 0; shown.textContent = '0'; share.disabled = true; record();
    window.BabocGames.start(DATA.game, board, (s) => { score = s; shown.textContent = s.toLocaleString('vi-VN'); },
      (s) => { score = s; send({ type: 'score', game: DATA.game, score: s }); share.disabled = s <= 0; setTimeout(() => { if (recorder && recorder.state === 'recording') recorder.stop(); }, 800); }); board.focus(); };
  // What the recorder holds, for tools/tests looking at the page (read only).
  window.babocRecording = () => ({ state: recorder ? recorder.state : 'none', parts: chunks.length, bytes: clip ? clip.size : 0 });
  document.getElementById('play').addEventListener('click', play);
  share.addEventListener('click', () => { if (send({ type: 'share', game: DATA.game, score })) share.disabled = true; });
  reel.addEventListener('click', async () => { if (!clip) return; reel.disabled = true; if (!(await upload(clip, { g: DATA.game, c: document.querySelector('.arena h2').textContent + ' · ' + score.toLocaleString('vi-VN') + ' điểm' }))) reel.disabled = false; });
  play(); }

// --- Reels page ---
const reelsBox = document.getElementById('reels');
const reelHtml = (r) => { const liked = r.reacts.includes(ME.handle);
  return '<section class="reel" data-reel="' + esc(r.id) + '"><div class="screen"><video src="' + esc(r.src) + '" loop muted playsinline preload="metadata"></video><button class="sound" data-act="sound" title="Âm thanh">' + icon('mute', 18) + '</button><div class="cap"><b>' + face(r.author, 's') + esc(r.author.name) + '</b>' + esc(r.caption || '') + '</div></div>'
  + '<div class="side"><button data-act="react_reel" class="' + (liked ? 'on' : '') + '" title="Thích">' + icon('heart', 22) + '</button><span data-count="reacts">' + r.reacts.length + '</span><button data-act="talk_reel" title="Bình luận">' + icon('comment', 22) + '</button><span data-count="comments">' + r.comments.length + '</span>' + (r.from === 'player' ? '<button data-act="remove_reel" title="Xóa">' + icon('trash', 20) + '</button>' : '') + '</div></section>'; };
const watch = new IntersectionObserver((entries) => entries.forEach((e) => { const v = e.target.querySelector('video'); if (e.isIntersecting) v.play().catch(() => {}); else v.pause(); }), { threshold: 0.6 });
const observe = () => document.querySelectorAll('.reel').forEach((el) => watch.observe(el));
let talking = null;
const drawTalk = () => { const r = (state.reels || []).find((x) => x.id === talking); if (!r) return; document.getElementById('reelsaylist').innerHTML = r.comments.map((c) => '<div class="say">' + face(c.author, 's') + '<div><b>' + esc(c.author.name) + '</b>' + esc(c.text) + '</div></div>').join('') || '<p class="muted">Chưa có bình luận.</p>'; };
if (reelsBox) { observe();
  document.getElementById('upload').addEventListener('change', async (e) => { const f = e.target.files[0]; if (!f) return; if (f.size > ${Reels.MAX_BYTES}) { toast('Video quá lớn (tối đa 30 MB).'); return; }
    const caption = prompt('Chú thích cho reel:', '') ?? ''; await upload(f, { c: caption }); e.target.value = ''; });
  document.getElementById('reelsayform').addEventListener('submit', (e) => { e.preventDefault(); const input = e.target.elements.text; if (talking && input.value.trim() && send({ type: 'comment_reel', id: talking, text: input.value })) input.value = ''; }); }

const connect = () => {
  socket = new WebSocket(${JSON.stringify(ws)});
  socket.onopen = () => { wait = 500; status(true, 'Trực tiếp'); if (DATA.open === DATA.campus) send({ type: 'campus' }); };
  socket.onclose = () => { status(false, 'Mất kết nối, đang thử lại…'); setTimeout(connect, wait = Math.min(wait * 2, 8000)); };
  socket.onmessage = (event) => { const m = JSON.parse(event.data);
    if (m.type === 'hello') { Object.assign(state, { threads: m.threads, campus: m.campus, following: m.following, people: m.people, best: m.best, reels: m.reels });
      if (reelsBox) { reelsBox.innerHTML = m.reels.length ? m.reels.map(reelHtml).join('') : reelsBox.innerHTML; observe(); }
      if (feed && !feed.dataset.static) { const list = m.posts.filter(wanted); feed.innerHTML = list.length ? list.map(html).join('') : (feed.dataset.post ? '' : EMPTY); }
      drawRoom(); }
    if (m.type === 'hello' || m.type === 'live') { const l = m.live || m; const tabs = document.getElementById('tabs'); if (tabs) { tabs.textContent = l.tabs + ' tab Baboc đang mở'; document.getElementById('gamestate').textContent = 'NEH School: ' + (l.game ? 'đang chạy' : 'chưa mở'); } }
    if (m.type === 'post' && wanted(m.post)) { document.getElementById('empty')?.remove(); feed.insertAdjacentHTML('afterbegin', html(m.post)); }
    if (m.type === 'update') { const old = document.querySelector('.post[data-id="' + CSS.escape(m.post.id) + '"]'); if (old) { const open = old.querySelector('.reply input') === document.activeElement; old.outerHTML = html(m.post); if (open) document.querySelector('.post[data-id="' + CSS.escape(m.post.id) + '"] .reply input').focus(); } }
    if (m.type === 'remove') document.querySelector('.post[data-id="' + CSS.escape(m.id) + '"]')?.remove();
    if (m.type === 'people') { state.people = m.people; drawPeople(); }
    if (m.type === 'thread') { state.threads[m.handle] = m.messages; if (m.handle === DATA.open) drawRoom(); else if (m.messages.length && m.messages[m.messages.length - 1].from !== ME.handle) { const b = document.getElementById('unread'); b.textContent = (Number(b.textContent) || 0) + 1; b.style.display = 'grid'; } }
    if (m.type === 'campus') { state.campus = m.messages; state.mine = m.mine || state.mine; state.campusWhy = m.offline ? m.why : ''; if (DATA.open === DATA.campus) { document.getElementById('roomstate').textContent = m.offline ? 'Ngoại tuyến · cần NEH School đang chạy' : 'Trực tuyến · người chơi NEH School Online'; drawRoom(); } }
    if (m.type === 'campus_in') { state.campus.push(m.message); state.campus = state.campus.slice(-100); if (DATA.open === DATA.campus) drawRoom(); }
    if (m.type === 'following') { state.following = m.following; drawRoom(); }
    if (m.type === 'best') { state.best = m.best; document.querySelectorAll('[data-best]').forEach((el) => { el.textContent = (m.best[el.dataset.best] || 0).toLocaleString('vi-VN'); }); }
    if (m.type === 'reel') { state.reels = [m.reel, ...(state.reels || [])]; if (reelsBox) { document.getElementById('noreels')?.remove(); reelsBox.insertAdjacentHTML('afterbegin', reelHtml(m.reel)); observe(); } }
    if (m.type === 'reel_update') { state.reels = (state.reels || []).map((r) => (r.id === m.reel.id ? m.reel : r)); const el = document.querySelector('.reel[data-reel="' + CSS.escape(m.reel.id) + '"]');
      if (el) { const liked = m.reel.reacts.includes(ME.handle); el.querySelector('[data-act=react_reel]').className = liked ? 'on' : ''; el.querySelector('[data-count=reacts]').textContent = m.reel.reacts.length; el.querySelector('[data-count=comments]').textContent = m.reel.comments.length; }
      if (talking === m.reel.id) drawTalk(); }
    if (m.type === 'reel_remove') { state.reels = (state.reels || []).filter((r) => r.id !== m.id); document.querySelector('.reel[data-reel="' + CSS.escape(m.id) + '"]')?.remove(); }
    if (m.type === 'notice') toast(m.text, m.kind, m.link);
  };
};
connect();
const compose = document.getElementById('compose');
if (compose) { const box = compose.elements.text, button = document.getElementById('send');
  box.addEventListener('input', () => { button.disabled = !box.value.trim(); document.getElementById('count').textContent = box.value.length + '/' + MAX; box.style.height = 'auto'; box.style.height = box.scrollHeight + 'px'; });
  compose.addEventListener('submit', (e) => { e.preventDefault(); if (box.value.trim() && send({ type: 'post', text: box.value })) { box.value = ''; box.dispatchEvent(new Event('input')); } }); }
document.addEventListener('click', (e) => {
  const follow = e.target.closest('button[data-follow]'); if (follow) { send({ type: 'follow', name: follow.dataset.follow }); return; }
  const b = e.target.closest('button[data-act]'); if (!b) return;
  if (b.dataset.act === 'close_talk') { document.getElementById('reelsay').style.display = 'none'; talking = null; return; }
  if (b.dataset.act === 'friend') { send({ type: 'friend', handle: b.closest('.person').dataset.handle }); return; }
  const reel = b.closest('.reel');
  if (reel) { const id = reel.dataset.reel;
    if (b.dataset.act === 'sound') { const v = reel.querySelector('video'); v.muted = !v.muted; b.innerHTML = icon(v.muted ? 'mute' : 'sound', 18); }
    if (b.dataset.act === 'react_reel') send({ type: 'react_reel', id });
    if (b.dataset.act === 'talk_reel') { talking = id; document.getElementById('reelsay').style.display = 'flex'; drawTalk(); }
    if (b.dataset.act === 'remove_reel' && confirm('Xóa reel này?')) send({ type: 'remove_reel', id });
    return; }
  const post = b.closest('.post'); if (!post) return;
  if (b.dataset.act === 'react') send({ type: 'react', id: post.dataset.id });
  if (b.dataset.act === 'focus') post.querySelector('.reply input').focus();
  if (b.dataset.act === 'remove' && confirm('Xóa bài viết này?')) send({ type: 'remove', id: post.dataset.id }); });
document.addEventListener('submit', (e) => { const f = e.target.closest('form[data-act="comment"]'); if (!f) return; e.preventDefault(); const input = f.elements.text;
  if (input.value.trim() && send({ type: 'comment', id: f.closest('.post').dataset.id, text: input.value })) input.value = ''; });
})();`;
}

const PAGE = { title: 'Baboc · Kết nối với mọi người', url: HOME, snippet: 'Mạng xã hội Baboc: đăng bài, bạn bè, tin nhắn, reels, trò chơi nhỏ (Xếp Gạch, Cú Vượt Cột, Rắn Săn Mồi), cập nhật trực tiếp.' };
const search = (query) => (/baboc|mang xa hoi|facebook|social|xep gach|ran san moi|tro choi|reels/.test(fold(query)) ? [PAGE] : []);

module.exports = { DOMAIN, HOME, render, search, start };
