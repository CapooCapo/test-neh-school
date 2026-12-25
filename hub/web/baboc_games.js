// Baboc's minigames, drawn on a canvas in the page (baboc.js /tro-choi). Each is an original take on
// an old genre, with its own name and look:
//   xep-gach   · falling blocks: fill a row to clear it
//   cu-vuot-cot · the night owl (Cú Đêm's) flaps between the school's columns
//   ran-san-moi · the snake that grows with what it eats
// The page calls BabocGames.start(id, canvas, onScore, onOver); keys: arrows / WASD / Space.
const GAMES = [
  { id: 'xep-gach', name: 'Xếp Gạch', text: 'Xếp các khối rơi cho kín hàng để xóa. ← → di chuyển, ↑ xoay, ↓ rơi nhanh, Space thả.', icon: '🧱' },
  { id: 'cu-vuot-cot', name: 'Cú Vượt Cột', text: 'Con cú bay đêm qua những hàng cột của trường. Space hoặc bấm chuột để vỗ cánh.', icon: '🦉' },
  { id: 'ran-san-moi', name: 'Rắn Săn Mồi', text: 'Ăn mồi cho rắn dài ra, đừng cắn vào mình hay đâm vào tường. Phím mũi tên hoặc WASD.', icon: '🐍' },
];

const SCRIPT = String.raw`
window.BabocGames = (() => {
  let stop = () => {};
  const keys = (handler) => { const on = (e) => { if (handler(e)) e.preventDefault(); }; window.addEventListener('keydown', on); return () => window.removeEventListener('keydown', on); };

  // --- Xếp Gạch: a 10 × 20 well, seven shapes in soft colours ---
  function blocks(canvas, onScore, onOver) {
    const W = 10, H = 20, S = 26, g = canvas.getContext('2d');
    canvas.width = W * S + 150; canvas.height = H * S;
    const SHAPES = [[[1,1,1,1]], [[1,1],[1,1]], [[0,1,0],[1,1,1]], [[1,0,0],[1,1,1]], [[0,0,1],[1,1,1]], [[0,1,1],[1,1,0]], [[1,1,0],[0,1,1]]];
    const TINTS = ['#7fd1c7', '#f2c86b', '#b39ddb', '#f19a7b', '#8fb8ef', '#9ad48a', '#ef8fa8'];
    const well = Array.from({ length: H }, () => Array(W).fill(0));
    let piece, next = Math.floor(Math.random() * 7), score = 0, lines = 0, over = false, clock = 0, last = 0, raf;
    const fits = (cells, x, y) => cells.every((row, j) => row.every((c, i) => !c || (x + i >= 0 && x + i < W && y + j < H && (y + j < 0 || !well[y + j][x + i]))));
    const spawn = () => { const k = next; next = Math.floor(Math.random() * 7); piece = { k, cells: SHAPES[k].map((r) => r.slice()), x: 3, y: -1 };
      if (!fits(piece.cells, piece.x, piece.y)) { over = true; onOver(score); } };
    const rotate = (cells) => cells[0].map((_, i) => cells.map((r) => r[i]).reverse());
    const land = () => { piece.cells.forEach((row, j) => row.forEach((c, i) => { if (c && piece.y + j >= 0) well[piece.y + j][piece.x + i] = piece.k + 1; }));
      let cleared = 0; for (let y = H - 1; y >= 0; y--) if (well[y].every(Boolean)) { well.splice(y, 1); well.unshift(Array(W).fill(0)); cleared++; y++; }
      if (cleared) { lines += cleared; score += [0, 100, 300, 500, 800][cleared] * (1 + Math.floor(lines / 10)); onScore(score); }
      spawn(); };
    const fall = () => { if (fits(piece.cells, piece.x, piece.y + 1)) piece.y++; else land(); };
    const cell = (x, y, k) => { g.fillStyle = TINTS[k]; g.fillRect(x * S + 1, y * S + 1, S - 2, S - 2); g.fillStyle = '#ffffff40'; g.fillRect(x * S + 1, y * S + 1, S - 2, 5); };
    const draw = () => { g.fillStyle = '#1d2033'; g.fillRect(0, 0, canvas.width, canvas.height); g.fillStyle = '#262a42'; g.fillRect(0, 0, W * S, H * S);
      g.strokeStyle = '#ffffff0a'; for (let x = 0; x <= W; x++) { g.beginPath(); g.moveTo(x * S, 0); g.lineTo(x * S, H * S); g.stroke(); }
      well.forEach((row, y) => row.forEach((k, x) => k && cell(x, y, k - 1)));
      if (piece) { let gy = piece.y; while (fits(piece.cells, piece.x, gy + 1)) gy++; g.globalAlpha = 0.25; piece.cells.forEach((r, j) => r.forEach((c, i) => c && gy + j >= 0 && cell(piece.x + i, gy + j, piece.k))); g.globalAlpha = 1;
        piece.cells.forEach((r, j) => r.forEach((c, i) => c && piece.y + j >= 0 && cell(piece.x + i, piece.y + j, piece.k))); }
      g.fillStyle = '#e9e7ff'; g.font = '600 15px Segoe UI, sans-serif'; g.fillText('Tiếp theo', W * S + 20, 30);
      SHAPES[next].forEach((r, j) => r.forEach((c, i) => { if (c) { g.fillStyle = TINTS[next]; g.fillRect(W * S + 22 + i * 20, 44 + j * 20, 18, 18); } }));
      g.fillStyle = '#e9e7ff'; g.fillText('Điểm', W * S + 20, 140); g.font = '700 24px Segoe UI, sans-serif'; g.fillText(score, W * S + 20, 168);
      g.font = '600 15px Segoe UI, sans-serif'; g.fillText('Hàng: ' + lines, W * S + 20, 200); g.fillText('Cấp: ' + (1 + Math.floor(lines / 10)), W * S + 20, 224);
      if (over) { g.fillStyle = '#000a'; g.fillRect(0, H * S / 2 - 40, W * S, 80); g.fillStyle = '#fff'; g.font = '700 22px Segoe UI, sans-serif'; g.fillText('Hết chỗ!', W * S / 2 - 45, H * S / 2 + 8); } };
    const loop = (t) => { if (over) { draw(); return; } clock += t - (last || t); last = t; const speed = Math.max(90, 650 - Math.floor(lines / 10) * 60);
      if (clock > speed) { clock = 0; fall(); } draw(); raf = requestAnimationFrame(loop); };
    const unkey = keys((e) => { if (over) return false; const k = e.key;
      if (k === 'ArrowLeft' || k === 'a') { if (fits(piece.cells, piece.x - 1, piece.y)) piece.x--; return true; }
      if (k === 'ArrowRight' || k === 'd') { if (fits(piece.cells, piece.x + 1, piece.y)) piece.x++; return true; }
      if (k === 'ArrowDown' || k === 's') { fall(); score += 1; onScore(score); return true; }
      if (k === 'ArrowUp' || k === 'w' || k === 'x') { const r = rotate(piece.cells); for (const dx of [0, -1, 1, -2, 2]) if (fits(r, piece.x + dx, piece.y)) { piece.cells = r; piece.x += dx; break; } return true; }
      if (k === ' ') { while (fits(piece.cells, piece.x, piece.y + 1)) { piece.y++; score += 2; } land(); onScore(score); return true; }
      return false; });
    spawn(); raf = requestAnimationFrame(loop);
    return () => { over = true; cancelAnimationFrame(raf); unkey(); };
  }

  // --- Cú Vượt Cột: the owl, the school's columns, the moon ---
  function owl(canvas, onScore, onOver) {
    const g = canvas.getContext('2d'); canvas.width = 420; canvas.height = 560;
    const GAP = 150, SPEED = 2.4, WIDTH = 64;
    let y = 260, vy = 0, cols = [], score = 0, over = false, started = false, t = 0, raf;
    const stars = Array.from({ length: 50 }, () => [Math.random() * 420, Math.random() * 380, Math.random() * 1.6 + 0.4]);
    const flap = () => { if (over) return; started = true; vy = -6.4; };
    const draw = () => { const sky = g.createLinearGradient(0, 0, 0, 560); sky.addColorStop(0, '#141833'); sky.addColorStop(1, '#2c2f5a'); g.fillStyle = sky; g.fillRect(0, 0, 420, 560);
      stars.forEach(([x, sy, r]) => { g.fillStyle = '#ffffffaa'; g.beginPath(); g.arc((x - t * 0.2 + 420) % 420, sy, r, 0, 7); g.fill(); });
      g.fillStyle = '#f6e7b4'; g.beginPath(); g.arc(330, 90, 34, 0, 7); g.fill(); g.fillStyle = '#141833'; g.beginPath(); g.arc(345, 80, 30, 0, 7); g.fill();
      cols.forEach((c) => { for (const [top, h] of [[0, c.gap - GAP / 2], [c.gap + GAP / 2, 560 - c.gap - GAP / 2]]) {
        g.fillStyle = '#d8d2c2'; g.fillRect(c.x, top, WIDTH, h); g.fillStyle = '#b9b19c'; for (let i = 8; i < WIDTH; i += 14) g.fillRect(c.x + i, top, 4, h);
        g.fillStyle = '#efe9da'; const cap = top === 0 ? top + h - 16 : top; g.fillRect(c.x - 6, cap, WIDTH + 12, 16); } });
      g.fillStyle = '#1a1c30'; g.fillRect(0, 530, 420, 30);
      g.save(); g.translate(110, y); g.rotate(Math.max(-0.5, Math.min(0.9, vy / 10)));
      g.fillStyle = '#8a6a48'; g.beginPath(); g.ellipse(0, 0, 20, 17, 0, 0, 7); g.fill();
      g.fillStyle = '#6f5338'; g.beginPath(); g.moveTo(-12, -12); g.lineTo(-7, -24); g.lineTo(-2, -13); g.moveTo(12, -12); g.lineTo(7, -24); g.lineTo(2, -13); g.fill();
      g.fillStyle = '#f7e9c8'; g.beginPath(); g.ellipse(0, 6, 11, 9, 0, 0, 7); g.fill();
      for (const ex of [-7, 7]) { g.fillStyle = '#fff6d6'; g.beginPath(); g.arc(ex, -4, 6.5, 0, 7); g.fill(); g.fillStyle = '#1b1b1b'; g.beginPath(); g.arc(ex + 1, -4, 3, 0, 7); g.fill(); }
      g.fillStyle = '#e8a23b'; g.beginPath(); g.moveTo(-3, 1); g.lineTo(3, 1); g.lineTo(0, 7); g.fill();
      g.fillStyle = '#6f5338'; g.beginPath(); g.ellipse(-17, 3, 6, 11, Math.sin(t / 3) * 0.6, 0, 7); g.fill(); g.restore();
      g.fillStyle = '#fff'; g.font = '800 40px Segoe UI, sans-serif'; g.textAlign = 'center'; g.fillText(score, 210, 70);
      if (!started) { g.font = '600 18px Segoe UI, sans-serif'; g.fillText('Space hoặc bấm chuột để bay', 210, 330); }
      if (over) { g.fillStyle = '#000a'; g.fillRect(60, 230, 300, 90); g.fillStyle = '#fff'; g.font = '700 24px Segoe UI, sans-serif'; g.fillText('Cú va vào cột!', 210, 285); }
      g.textAlign = 'left'; };
    const loop = () => { t++; if (started && !over) { vy += 0.36; y += vy;
        if (t % 95 === 0 || !cols.length) cols.push({ x: 440, gap: 140 + Math.random() * 260, passed: false });
        cols.forEach((c) => { c.x -= SPEED; if (!c.passed && c.x + WIDTH < 110) { c.passed = true; score++; onScore(score); }
          if (110 + 16 > c.x && 110 - 16 < c.x + WIDTH && (y - 14 < c.gap - GAP / 2 || y + 14 > c.gap + GAP / 2)) over = true; });
        cols = cols.filter((c) => c.x > -80); if (y > 516 || y < 0) over = true; if (over) onOver(score); }
      draw(); if (!over) raf = requestAnimationFrame(loop); };
    const unkey = keys((e) => { if (e.key === ' ' || e.key === 'ArrowUp' || e.key === 'w') { flap(); return true; } return false; });
    canvas.addEventListener('mousedown', flap); raf = requestAnimationFrame(loop);
    return () => { over = true; cancelAnimationFrame(raf); unkey(); canvas.removeEventListener('mousedown', flap); };
  }

  // --- Rắn Săn Mồi: a 22 × 22 field ---
  function snake(canvas, onScore, onOver) {
    const N = 22, S = 22, g = canvas.getContext('2d'); canvas.width = N * S; canvas.height = N * S;
    let body = [[10, 11], [9, 11], [8, 11]], dir = [1, 0], want = [1, 0], food, score = 0, over = false, clock = 0, last = 0, raf;
    const place = () => { do { food = [Math.floor(Math.random() * N), Math.floor(Math.random() * N)]; } while (body.some(([x, y]) => x === food[0] && y === food[1])); };
    const step = () => { dir = want; const head = [body[0][0] + dir[0], body[0][1] + dir[1]];
      if (head[0] < 0 || head[1] < 0 || head[0] >= N || head[1] >= N || body.some(([x, y]) => x === head[0] && y === head[1])) { over = true; onOver(score); return; }
      body.unshift(head); if (head[0] === food[0] && head[1] === food[1]) { score += 10; onScore(score); place(); } else body.pop(); };
    const draw = () => { g.fillStyle = '#1f3326'; g.fillRect(0, 0, N * S, N * S);
      for (let x = 0; x < N; x++) for (let y = 0; y < N; y++) if ((x + y) % 2) { g.fillStyle = '#233a2b'; g.fillRect(x * S, y * S, S, S); }
      g.fillStyle = '#f0675a'; g.beginPath(); g.arc(food[0] * S + S / 2, food[1] * S + S / 2, S / 2 - 3, 0, 7); g.fill(); g.fillStyle = '#7bc47f'; g.fillRect(food[0] * S + S / 2, food[1] * S + 2, 3, 5);
      body.forEach(([x, y], i) => { g.fillStyle = i ? (i % 2 ? '#9be07a' : '#8ad46a') : '#c8f29f'; g.beginPath(); g.roundRect(x * S + 2, y * S + 2, S - 4, S - 4, 6); g.fill(); });
      const [hx, hy] = body[0]; g.fillStyle = '#1b1b1b'; for (const s of [-1, 1]) g.fillRect(hx * S + S / 2 + (dir[1] ? s * 5 : dir[0] * 4) - 2, hy * S + S / 2 + (dir[0] ? s * 5 : dir[1] * 4) - 2, 4, 4);
      g.fillStyle = '#ffffffcc'; g.font = '700 18px Segoe UI, sans-serif'; g.fillText('Điểm: ' + score, 10, 24);
      if (over) { g.fillStyle = '#000a'; g.fillRect(0, N * S / 2 - 40, N * S, 80); g.fillStyle = '#fff'; g.font = '700 24px Segoe UI, sans-serif'; g.textAlign = 'center'; g.fillText('Rắn đã cắn phải mình!', N * S / 2, N * S / 2 + 8); g.textAlign = 'left'; } };
    const loop = (t) => { if (over) { draw(); return; } clock += t - (last || t); last = t; if (clock > Math.max(60, 140 - body.length * 2)) { clock = 0; step(); } draw(); raf = requestAnimationFrame(loop); };
    const unkey = keys((e) => { const m = { ArrowUp: [0, -1], w: [0, -1], ArrowDown: [0, 1], s: [0, 1], ArrowLeft: [-1, 0], a: [-1, 0], ArrowRight: [1, 0], d: [1, 0] }[e.key];
      if (!m) return false; if (m[0] !== -dir[0] || m[1] !== -dir[1]) want = m; return true; });
    place(); raf = requestAnimationFrame(loop);
    return () => { over = true; cancelAnimationFrame(raf); unkey(); };
  }

  const ALL = { 'xep-gach': blocks, 'cu-vuot-cot': owl, 'ran-san-moi': snake };
  return { start(id, canvas, onScore, onOver) { stop(); stop = ALL[id](canvas, onScore, onOver); return () => stop(); } };
})();
`;

module.exports = { GAMES, SCRIPT };
