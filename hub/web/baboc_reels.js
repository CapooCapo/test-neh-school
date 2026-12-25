// Baboc's Reels (baboc.js /reels): short vertical videos the player makes — a minigame round
// recorded from its canvas, or a video of their own uploaded from this machine. The story's reels
// would go in data/baboc_reels.json (empty: nothing is invented here).
// Files: <dir of baboc.json>/baboc_reels/<id>.webm|mp4, served at /reels/v/<file>. Upload: POST
// /reels/tai-len with the video as the body, header x-baboc-token (the page's live-channel token).
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const MAX_BYTES = 30 * 1024 * 1024;
const TYPES = { 'video/webm': 'webm', 'video/mp4': 'mp4', 'video/quicktime': 'mov' };
const FILE = /^[a-f0-9]{12}\.(webm|mp4|mov)$/;

const dirOf = (storeFile) => path.join(path.dirname(storeFile), 'baboc_reels');

// The request body as a Buffer, or null when it is too big.
function readBody(req, limit = MAX_BYTES) {
  return new Promise((resolve) => {
    const parts = [];
    let size = 0;
    req.on('data', (part) => {
      size += part.length;
      if (size > limit) { req.destroy(); resolve(null); return; }
      parts.push(part);
    });
    req.on('end', () => resolve(Buffer.concat(parts)));
    req.on('error', () => resolve(null));
  });
}

// Saves an uploaded video; returns {file} or {error}.
async function receive(req, storeFile) {
  const type = String(req.headers['content-type'] ?? '').split(';')[0].trim();
  const ext = TYPES[type];
  if (!ext) return { error: 'Chỉ nhận video (webm, mp4, mov).' };
  const body = await readBody(req);
  if (!body) return { error: 'Video quá lớn (tối đa 30 MB).' };
  // A short round of a simple game is only a few hundred bytes of webm.
  if (body.length < 100) return { error: 'Video trống.' };
  const file = `${crypto.randomBytes(6).toString('hex')}.${ext}`;
  fs.mkdirSync(dirOf(storeFile), { recursive: true });
  fs.writeFileSync(path.join(dirOf(storeFile), file), body, { mode: 0o600 });
  return { file };
}

function serve(pathname, storeFile) {
  const file = pathname.slice('/reels/v/'.length);
  if (!FILE.test(file)) return null;
  const where = path.join(dirOf(storeFile), file);
  if (!fs.existsSync(where)) return [404, 'Not found'];
  const type = Object.entries(TYPES).find(([, ext]) => file.endsWith(`.${ext}`))[0];
  return [200, fs.readFileSync(where), { 'content-type': type, 'cache-control': 'max-age=3600' }];
}

function remove(file, storeFile) {
  if (FILE.test(file)) fs.rmSync(path.join(dirOf(storeFile), file), { force: true });
}

const CSS = `
.reels{height:calc(100vh - 64px);overflow-y:auto;scroll-snap-type:y mandatory;display:flex;flex-direction:column;align-items:center;background:radial-gradient(ellipse at 50% 0%,#2a2650,#0f0e1a 70%)}
.reel{scroll-snap-align:start;height:calc(100vh - 64px);flex:none;display:flex;align-items:flex-end;justify-content:center;gap:16px;padding:18px 0}
.screen{position:relative;height:100%;aspect-ratio:9/16;background:#000;border-radius:22px;overflow:hidden;box-shadow:0 20px 50px #0009,0 0 0 1px #ffffff14}
.screen video{width:100%;height:100%;object-fit:contain;background:#000}.screen .cap{position:absolute;left:0;right:0;bottom:0;padding:60px 16px 16px;background:linear-gradient(transparent,#000d);color:#fff;font-size:14.5px}
.screen .cap b{display:flex;align-items:center;gap:9px;margin-bottom:5px;font-weight:600}.screen .sound{position:absolute;top:12px;right:12px;border:0;width:38px;height:38px;border-radius:50%;background:#0007;color:#fff;display:grid;place-items:center;cursor:pointer;backdrop-filter:blur(6px)}
.side{display:flex;flex-direction:column;gap:6px;align-items:center;color:#e9e6ff;font-size:12.5px;font-weight:600;padding-bottom:20px}.side button{width:52px;height:52px;border-radius:50%;border:0;background:#ffffff1c;color:#fff;display:grid;place-items:center;cursor:pointer;margin-top:8px;backdrop-filter:blur(6px)}
.side button:hover{background:#ffffff30}.side button.on{background:#ff6b5c33;color:#ff6b5c}.side button.on .i{fill:#ff6b5c}
.makebar{position:fixed;right:24px;bottom:24px;z-index:6;display:flex;gap:10px}.makebar .btn.soft{background:#ffffffe6}
.reelsay{position:fixed;inset:auto 0 0 auto;width:380px;max-height:62vh;background:#fff;border-radius:20px 0 0 0;box-shadow:0 0 30px #0006;display:none;flex-direction:column;z-index:7}
.reelsay .sayhead{display:flex;justify-content:space-between;align-items:center;padding:12px 16px;border-bottom:1px solid var(--line)}.reelsay .list{overflow:auto;padding:10px 16px;flex:1}
.reelsay form{display:flex;gap:8px;padding:12px;border-top:1px solid var(--line)}.reelsay input{flex:1;border:0;background:var(--fill);border-radius:18px;padding:9px 14px;font:inherit;outline:0}
.reels .none{color:#c9c5e6;text-align:center;margin:auto;max-width:420px;padding:20px}.reels .none .art{width:76px;height:76px;margin:0 auto 14px;border-radius:24px;display:grid;place-items:center;color:#fff}.reels .none b{display:block;font:700 24px Quicksand,sans-serif;color:#fff;margin-bottom:6px}
`;

module.exports = { receive, serve, remove, dirOf, CSS, MAX_BYTES };
