// Baboc (baboc.com) over real HTTP and its live WebSocket: node hub/test/baboc.js
process.env.NEH_PHONE_PORT ??= '0';
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const assert = require('assert');
const WebSocket = require('ws');

const TEMP = fs.mkdtempSync(path.join(os.tmpdir(), 'neh-baboc-'));
process.env.NEH_BABOC_FILE = path.join(TEMP, 'baboc.json');
const web = require('../web/server');
const sites = require('../web/sites');

let stack;
function get(pathname, host = 'baboc.com') {
  return new Promise((resolve, reject) => {
    http.get({ host: '127.0.0.1', port: stack.port, path: pathname, headers: { host: `127.0.0.1:${stack.port}`, ...(host ? { 'x-fake-host': host } : {}) } }, (res) => {
      let text = ''; res.setEncoding('utf8'); res.on('data', (p) => { text += p; }); res.on('end', () => resolve({ status: res.statusCode, text }));
    }).on('error', reject);
  });
}
// A tab: the socket a Baboc page opens, with what it has been sent.
function tab(url, headers = { origin: 'https://baboc.com' }) {
  return new Promise((resolve) => {
    const ws = new WebSocket(url, { headers });
    const got = [];
    ws.on('message', (d) => got.push(JSON.parse(d.toString())));
    ws.on('open', () => resolve({ ws, got, send: (m) => ws.send(JSON.stringify(m)) }));
    ws.on('error', () => resolve(null));
    ws.on('unexpected-response', () => resolve(null));
  });
}
const until = async (check, ms = 3000) => { for (let i = 0; i < ms / 20; i++) { if (check()) return true; await new Promise((r) => setTimeout(r, 20)); } return check(); };
const last = (t, type) => [...t.got].reverse().find((m) => m.type === type);

(async () => {
  stack = await web.start();
  assert.ok(sites.DOMAINS.includes('baboc.com'), 'Baboc is a fake domain');
  assert.ok((await get('/search?q=facebook', 'gaaglu.com')).text.includes('baboc.com'), 'Gaaglu finds Baboc');
  const home = await get('/');
  assert.ok(home.status === 200 && home.text.includes('Chưa có bài viết nào') && home.text.includes('bạn đang nghĩ gì'), 'an empty feed with a composer');
  const url = home.text.match(/new WebSocket\("([^"]+)"\)/)?.[1];
  assert.ok(url && url.startsWith(`ws://127.0.0.1:${stack.port}/baboc?token=`), `the page knows its socket (${url})`);
  const plain = await get('/', null);
  assert.ok(!plain.text.includes('token='), 'without Cú Đêm (no fake host) no page, no token');

  // Who may open the socket.
  assert.equal(await tab(url, {}), null, 'no Origin: refused');
  assert.equal(await tab(url, { origin: 'https://evil.example' }), null, 'another site: refused');
  assert.equal(await tab(url.replace(/token=\w+/, 'token=nope')), null, 'a wrong token: refused');

  // Two tabs, live.
  const a = await tab(url);
  const b = await tab(url);
  assert.ok(a && b, 'two Baboc tabs connect');
  await until(() => last(a, 'live')?.tabs === 2);
  assert.equal(last(a, 'hello').me.name, 'Peter Adam', 'signed in as Peter');
  assert.equal(last(a, 'live').tabs, 2, 'each tab knows how many are open');
  a.send({ type: 'post', text: 'Ngày đầu ở Bến Trầu. <b>Không</b> phải HTML.' });
  assert.ok(await until(() => last(b, 'post')), 'a post reaches the other tab at once');
  const post = last(b, 'post').post;
  assert.equal(post.author.handle, 'peter');
  a.send({ type: 'react', id: post.id });
  assert.ok(await until(() => last(b, 'update')?.post.reacts.length === 1), 'a like, live');
  b.send({ type: 'comment', id: post.id, text: 'Chào mừng!' });
  assert.ok(await until(() => last(a, 'update')?.post.comments.length === 1), 'a comment, live');
  a.send({ type: 'react', id: post.id });
  assert.ok(await until(() => last(b, 'update')?.post.reacts.length === 0), 'unlike');
  a.send({ type: 'post', text: '   ' });
  a.send({ type: 'post', text: 'x'.repeat(2000) });
  assert.ok(await until(() => a.got.filter((m) => m.type === 'post').length === 2));
  assert.equal(last(a, 'post').post.text.length, 500, 'empty posts dropped, long ones cut to 500');

  // The page drawn by the server escapes what was written.
  const page = await get('/');
  assert.ok(page.text.includes('&lt;b&gt;Không&lt;/b&gt;') && !page.text.includes('<b>Không</b>'), 'what Peter wrote is escaped');
  assert.ok((await get(`/bai/${post.id}`)).text.includes('Chào mừng!'), 'a post has its own page with its comments');
  assert.ok((await get('/peter')).text.includes('2 bài viết'), "Peter's profile counts his posts");
  assert.ok((await get('/tim?q=ben%20trau')).text.includes('Ngày đầu ở Bến Trầu'), 'search folds accents');

  // The game posts (the story, when written): live, with a notice.
  const game = new WebSocket(`ws://127.0.0.1:${stack.port}/game?token=${stack.token}`);
  await new Promise((r) => game.on('open', r));
  assert.ok(await until(() => last(a, 'live')?.game === true), 'the tabs see the game come online');
  game.send(JSON.stringify({ type: 'baboc_post', author: 'Ba Rô', text: 'Thử từ game.' }));
  assert.ok(await until(() => last(b, 'notice')?.text.includes('Ba Rô')), 'a post from the game, with a notice');
  assert.equal(last(b, 'post').post.from, 'game');

  // Friends: the group from the start; a request to someone else waits for the story.
  const hello = last(a, 'hello');
  assert.deepEqual(hello.people.filter((p) => p.state === 'friend').map((p) => p.name), ['Ba Rô', 'Huna', 'Bơ Tồ'], 'the group are friends');
  const friends = await get('/ban-be');
  assert.ok(friends.text.includes('Cô Hoa') && friends.text.includes('Kết bạn') && friends.text.includes('skin-tham-tu.png'), 'friends page: people of Bến Trầu with their pictures');
  const told = [];
  game.on('message', (d) => { const m = JSON.parse(d.toString()); told.push(m);
    if (m.type === 'chat_load') game.send(JSON.stringify({ type: 'store_reply', id: m.id, ok: true, name: 'hocsinh_test', messages: [{ id: 'k1', name: 'hocsinh_ab12', text: 'Có ai chơi Đêm 1 không?', ts: '2026-12-25T10:00:00Z' }] }));
    if (m.type === 'chat_send') { game.send(JSON.stringify({ type: 'store_reply', id: m.id, ok: true })); game.send(JSON.stringify({ type: 'chat_in', id: 'k2', name: 'hocsinh_test', text: m.text, ts: new Date().toISOString() })); } });
  a.send({ type: 'friend', handle: 'co-hoa' });
  assert.ok(await until(() => last(b, 'people')?.people.find((p) => p.handle === 'co-hoa').state === 'asked'), 'a request, live in every tab');
  assert.ok(await until(() => told.some((m) => m.type === 'baboc_friend_request' && m.handle === 'co-hoa')), 'the game is told of the request');
  game.send(JSON.stringify({ type: 'baboc_friend', handle: 'co-hoa', accept: true }));
  assert.ok(await until(() => last(b, 'people')?.people.find((p) => p.handle === 'co-hoa').state === 'friend'), 'the story accepts: friends');
  a.send({ type: 'friend', handle: 'khong-co' });

  // Messages to the game's people: sent to the game, no invented answer.
  a.send({ type: 'say', to: 'huna', text: 'Huna ơi, mai đi học chung không?' });
  assert.ok(await until(() => last(b, 'thread')?.handle === 'huna'), 'a message, live in every tab');
  assert.equal(last(b, 'thread').messages.length, 1, 'no answer is made up');
  assert.ok(await until(() => told.some((m) => m.type === 'baboc_chat' && m.to === 'huna')), 'the game gets the message');
  game.send(JSON.stringify({ type: 'baboc_reply', from: 'huna', text: 'Ừ, 6 giờ rưỡi nhé.' }));
  assert.ok(await until(() => last(a, 'thread')?.messages.length === 2 && last(a, 'notice')?.text.startsWith('Huna')), "the story's answer, with a notice");
  a.send({ type: 'say', to: 'ba-sau', text: 'không phải bạn' });
  assert.ok((await get('/tin-nhan?c=huna')).text.includes('Sân trường NEH'), 'messages page lists the campus room');

  // The players' campus room, through the game and the cloud.
  a.send({ type: 'campus' });
  assert.ok(await until(() => last(a, 'campus')?.messages.length === 1), 'campus history from the cloud');
  a.send({ type: 'say', to: 'san-truong', text: 'Chào mọi người!' });
  assert.ok(await until(() => last(b, 'campus_in')?.message.text === 'Chào mọi người!'), 'a campus message comes back live');
  a.send({ type: 'follow', name: 'hocsinh_ab12' });
  assert.ok(await until(() => last(b, 'following')?.following.includes('hocsinh_ab12')), 'a player met there is followed');
  a.send({ type: 'follow', name: 'nobody_seen' });

  // Minigames: best scores and sharing.
  const games = await get('/tro-choi?g=ran-san-moi');
  assert.ok(games.text.includes('BabocGames') && games.text.includes('Rắn Săn Mồi') && games.text.includes('Xếp Gạch') && games.text.includes('Cú Vượt Cột'), 'the games page carries the three games');
  a.send({ type: 'score', game: 'ran-san-moi', score: 120 });
  assert.ok(await until(() => last(b, 'best')?.best['ran-san-moi'] === 120), 'a best score, live');
  a.send({ type: 'score', game: 'ran-san-moi', score: 50 });
  a.send({ type: 'score', game: 'khong-co', score: 9 });
  a.send({ type: 'share', game: 'ran-san-moi', score: 120 });
  assert.ok(await until(() => last(b, 'post')?.post.text.includes('120 điểm trong Rắn Săn Mồi')), 'a score shared to the feed');
  const shared = last(b, 'post').post.id;

  // Reels: a video uploaded by the page (the token from its socket URL), live in every tab.
  const token = new URL(url).searchParams.get('token');
  const video = Buffer.concat([Buffer.from([0x1a, 0x45, 0xdf, 0xa3]), Buffer.alloc(4096, 7)]);
  const postRaw = (pathname, body, headers) => new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port: stack.port, path: pathname, method: 'POST', headers: { host: `127.0.0.1:${stack.port}`, 'content-length': body.length, ...headers } }, (res) => {
      let text = ''; res.setEncoding('utf8'); res.on('data', (p) => { text += p; }); res.on('end', () => resolve({ status: res.statusCode, text }));
    });
    req.on('error', reject); req.end(body);
  });
  assert.equal((await postRaw('/reels/tai-len?c=x', video, { 'x-fake-host': 'baboc.com', 'x-baboc-token': 'sai', 'content-type': 'video/webm' })).status, 403, 'a wrong token cannot upload');
  assert.equal((await postRaw('/reels/tai-len', video, { 'x-fake-host': 'baboc.com', 'x-baboc-token': token, 'content-type': 'text/html' })).status, 400, 'only videos');
  const outside = await postRaw('/reels/tai-len', video, { 'x-baboc-token': token, 'content-type': 'video/webm' }).catch(() => ({ status: 0 }));
  assert.ok(outside.status !== 200 && !fs.existsSync(path.join(TEMP, 'baboc_reels')), 'outside Cú Đêm (no fake host) nothing is uploaded');
  const up = await postRaw('/reels/tai-len?g=ran-san-moi&c=' + encodeURIComponent('Ván rắn đầu tiên'), video, { 'x-fake-host': 'baboc.com', 'x-baboc-token': token, 'content-type': 'video/webm' });
  assert.ok(up.status === 200 && JSON.parse(up.text).ok, `uploaded (${up.text})`);
  assert.ok(await until(() => last(b, 'reel')?.reel.caption === 'Ván rắn đầu tiên'), 'a new reel reaches every tab');
  const reel = last(b, 'reel').reel;
  const served = await get(reel.src);
  assert.ok(served.status === 200 && served.text.length >= 4096, 'the video is served from this machine');
  assert.ok((await get('/reels')).text.includes('Ván rắn đầu tiên'), 'the reels page shows it');
  a.send({ type: 'react_reel', id: reel.id });
  b.send({ type: 'comment_reel', id: reel.id, text: 'Hay quá!' });
  assert.ok(await until(() => last(a, 'reel_update')?.reel.comments.length === 1 && last(a, 'reel_update').reel.reacts.length === 1), 'likes and comments on a reel, live');
  const reelFile = path.join(TEMP, 'baboc_reels', reel.src.split('/').pop());
  assert.ok(fs.existsSync(reelFile), 'kept next to baboc.json');
  const second = await postRaw('/reels/tai-len', video, { 'x-fake-host': 'baboc.com', 'x-baboc-token': token, 'content-type': 'video/mp4' });
  const secondId = JSON.parse(second.text).id;
  a.send({ type: 'remove_reel', id: secondId });
  assert.ok(await until(() => last(b, 'reel_remove')?.id === secondId), 'a reel removed, live');
  assert.ok(!fs.existsSync(path.join(TEMP, 'baboc_reels', `${secondId}.mp4`)), 'and its file is gone');

  // Only Peter's own posts can be removed.
  b.send({ type: 'remove', id: b.got.find((m) => m.type === 'post' && m.post.from === 'game').post.id });
  a.send({ type: 'remove', id: post.id });
  assert.ok(await until(() => last(b, 'remove')?.id === post.id), 'removing a post of his, live');
  assert.equal(b.got.filter((m) => m.type === 'remove').length, 1, "the game's post cannot be removed");

  // A post that sounds like self-harm: a real helpline, to the one who wrote it.
  a.send({ type: 'post', text: 'Dạo này mình không muốn sống nữa' });
  assert.ok(await until(() => last(a, 'notice')?.kind === 'help'), 'a real helpline for a worrying post');
  assert.ok(!b.got.some((m) => m.kind === 'help'), 'only to the tab that wrote it');

  // Kept on this machine: a new hub has them back.
  const file = JSON.parse(fs.readFileSync(process.env.NEH_BABOC_FILE, 'utf8'));
  const kept = file.posts;
  assert.equal(kept.length, 4, `posts kept (${kept.length})`);
  assert.ok(kept.some((p) => p.id === shared) && file.friends.includes('co-hoa') && file.threads.huna.length === 2 && file.best['ran-san-moi'] === 120 && file.following.includes('hocsinh_ab12'), 'friends, messages, scores, players followed: kept');
  assert.ok(!file.threads['ba-sau'] && !file.following.includes('nobody_seen') && file.requests.length === 0, 'odd requests are ignored');
  assert.ok(file.reels.length === 1 && file.reels[0].comments.length === 1, 'reels kept');
  a.ws.close(); b.ws.close(); game.close();
  stack.close();
  stack = await web.start();
  assert.ok((await get('/')).text.includes('Thử từ game.'), 'after a restart the posts are back');
  assert.ok((await get('/reels')).text.includes('Ván rắn đầu tiên'), 'and the reels');
  stack.close();
  fs.rmSync(TEMP, { recursive: true, force: true });
  console.log('baboc OK');
})().catch((e) => { console.error(e); process.exit(1); });
