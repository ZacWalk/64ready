// Builds ZZ's data from the zacwalk.com game: the characters (font, terrain, HUD), the
// sprites, the old computers, the bosses and the stages (terrain runs and waves). Everything
// is drawn by the web game's own art.js and laid out by its stage.js, then fitted to the C64.
//
//   node convert.mjs [outdir]     writes gen_*.asm and preview PNGs
import { pathToFileURL } from 'node:url';
import { writeFileSync, mkdirSync } from 'node:fs';
import { Sheet } from './pngout.mjs';

const HERE = new URL('.', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const GAME = (process.env.ZACWALK ?? `${HERE}../../../zacwalk`).replace(/[\\/]$/, '') + '/web/static/game/';
const art = await import(pathToFileURL(GAME + 'art.js'));
const stg = await import(pathToFileURL(GAME + 'stage.js'));
const { Bitmap } = art;
const OUT = process.argv[2] ?? '.';
mkdirSync(OUT, { recursive: true });

// ---------------------------------------------------------------------------
// Colours: the 64ready emulator's palette, and where each web colour goes
// ---------------------------------------------------------------------------
const C64RGB = [0x000000, 0xffffff, 0x68372b, 0x70a4b2, 0x6f3d86, 0x588d43, 0x352879, 0xb8c76f,
  0x6f4f25, 0x433900, 0x9a6759, 0x444444, 0x6c6c6c, 0x9ad284, 0x6c5eb5, 0x959595];
const K = { BLACK: 0, WHITE: 1, RED: 2, CYAN: 3, PURPLE: 4, GREEN: 5, BLUE: 6, YELLOW: 7, ORANGE: 8,
  BROWN: 9, LRED: 10, DGREY: 11, GREY: 12, LGREEN: 13, LBLUE: 14, LGREY: 15 };
const WEB2C64 = new Map([
  [art.BLACK, 0], [art.WHITE, 1], [art.RED, 2], [art.CYAN, 3], [art.PURPLE, 4], [art.GREEN, 5],
  [art.BLUE, 14], [art.YELLOW, 7], [art.AMBER, 8], [art.BROWN, 9], [art.PINK, 10], [art.DGREY, 11],
  [art.GREY, 12], [art.LGREEN, 13], [art.LBLUE, 14], [art.LGREY, 15], [art.DBLUE, 6], [art.NAVY, 6],
  [art.NIGHT, 0], [art.BEIGE, 15], [art.TAN, 12], [art.KHAKI, 9], [art.DBROWN, 9],
]);
const rgb = (c) => [(C64RGB[c] >> 16) & 255, (C64RGB[c] >> 8) & 255, C64RGB[c] & 255];
const dist = (a, b) => {
  const [r1, g1, b1] = rgb(a);
  const [r2, g2, b2] = rgb(b);
  return 2 * (r1 - r2) ** 2 + 4 * (g1 - g2) ** 2 + 3 * (b1 - b2) ** 2;
};
// Index into `choices` of the C64 colour nearest to C64 colour c.
const nearest = (c, choices) => {
  let best = 0;
  for (let i = 1; i < choices.length; i++) if (dist(c, choices[i]) < dist(c, choices[best])) best = i;
  return best;
};

// ---------------------------------------------------------------------------
// Bitmap helpers (web Bitmaps hold palette indices; 0 clear, 1 black)
// ---------------------------------------------------------------------------
// Every other column: a widened web bitmap back to its fat (multicolour) pixels.
function fat(bm) {
  const b = new Bitmap(Math.ceil(bm.w / 2), bm.h);
  for (let y = 0; y < bm.h; y++) {
    for (let x = 0; x < b.w; x++) {
      const a = bm.get(2 * x, y);
      const c = bm.get(2 * x + 1, y);
      b.set(x, y, a > art.BLACK ? a : c > art.BLACK ? c : a || c);
    }
  }
  return b;
}
// The box around everything that is neither clear nor (with `outline`) black.
function crop(bm, dropBlack = true) {
  let x0 = bm.w, y0 = bm.h, x1 = -1, y1 = -1;
  for (let y = 0; y < bm.h; y++) {
    for (let x = 0; x < bm.w; x++) {
      const c = bm.get(x, y);
      if (c === art.CLEAR || (dropBlack && c === art.BLACK)) continue;
      x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y);
    }
  }
  const b = new Bitmap(x1 - x0 + 1, y1 - y0 + 1);
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) b.set(x, y, bm.get(x + x0, y + y0));
  return b;
}
// Squeezes a bitmap to fit w x h by dropping columns and rows evenly.
function fit(bm, w, h) {
  const W = Math.min(w, bm.w);
  const H = Math.min(h, bm.h);
  const b = new Bitmap(W, H);
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) b.set(x, y, bm.get(Math.floor((x * bm.w) / W), Math.floor((y * bm.h) / H)));
  }
  return b;
}
function mirror(bm) {
  const b = new Bitmap(bm.w, bm.h);
  for (let y = 0; y < bm.h; y++) for (let x = 0; x < bm.w; x++) b.set(x, y, bm.get(bm.w - 1 - x, y));
  return b;
}

// ---------------------------------------------------------------------------
// Sprites: 64 bytes each, at $2800 (pointer $A0) onwards
// ---------------------------------------------------------------------------
const SPRITE_BASE = 0x2800;
const sprites = []; // { name, bytes, mc, colour (preview), grid }
const spriteIndex = {};
// grid: rows of values; MC: 12 wide, 0 clear, 1 = $D025, 2 = own, 3 = $D026. Hi-res: 24 wide, 0/1.
function addSprite(name, grid, mc, own) {
  const bytes = new Uint8Array(64);
  for (let y = 0; y < 21; y++) {
    for (let bx = 0; bx < 3; bx++) {
      let v = 0;
      for (let k = 0; k < (mc ? 4 : 8); k++) {
        const x = bx * (mc ? 4 : 8) + k;
        const p = grid[y]?.[x] ?? 0;
        v = mc ? (v << 2) | p : (v << 1) | (p ? 1 : 0);
      }
      bytes[y * 3 + bx] = v;
    }
  }
  spriteIndex[name] = sprites.length;
  sprites.push({ name, bytes, mc, own, grid });
  return sprites.length - 1;
}
const emptyGrid = (w) => Array.from({ length: 21 }, () => new Array(w).fill(0));
// A fat-pixel bitmap into a multicolour sprite grid, centred unless placed.
function mcGrid(bm, own, { ox = null, oy = null, dark = K.DGREY, light = K.WHITE } = {}) {
  const g = emptyGrid(12);
  const x0 = ox ?? Math.floor((12 - bm.w) / 2);
  const y0 = oy ?? Math.floor((21 - bm.h) / 2);
  const choices = [dark, own, light];
  for (let y = 0; y < bm.h; y++) {
    for (let x = 0; x < bm.w; x++) {
      const c = bm.get(x, y);
      if (c === art.CLEAR || c === art.BLACK) continue;
      const gx = x + x0;
      const gy = y + y0;
      if (gx < 0 || gx >= 12 || gy < 0 || gy >= 21) continue;
      g[gy][gx] = 1 + nearest(WEB2C64.get(c), choices);
    }
  }
  return g;
}
function hiGrid(bm, { ox = null, oy = null, keepBlack = false } = {}) {
  const g = emptyGrid(24);
  const x0 = ox ?? Math.floor((24 - bm.w) / 2);
  const y0 = oy ?? Math.floor((21 - bm.h) / 2);
  for (let y = 0; y < bm.h; y++) {
    for (let x = 0; x < bm.w; x++) {
      const c = bm.get(x, y);
      if (c === art.CLEAR || (!keepBlack && c === art.BLACK)) continue;
      const gx = x + x0;
      const gy = y + y0;
      if (gx >= 0 && gx < 24 && gy >= 0 && gy < 21) g[gy][gx] = 1;
    }
  }
  return g;
}

const ST0 = stg.STAGES[0];
const cast = art.enemySet(ST0.seed, ST0.look);
const FLESH0 = K.RED;
const ARMOUR0 = K.LBLUE;
const METAL = K.LGREY;

// The ship: two multicolour sprites side by side, its 12 rows at rows 4-15. The nose sprite
// has three more frames with the beam's charge glowing at the nose.
const shipFat = fat(art.ship()); // 16 x 12
{
  const left = new Bitmap(12, 12);
  const right = new Bitmap(4, 12);
  for (let y = 0; y < 12; y++) {
    for (let x = 0; x < 12; x++) left.set(x, y, shipFat.get(x, y));
    for (let x = 0; x < 4; x++) right.set(x, y, shipFat.get(12 + x, y));
  }
  addSprite('ship_l', mcGrid(left, METAL, { ox: 0, oy: 4 }), true, METAL);
  const nose = mcGrid(right, METAL, { ox: 0, oy: 4 });
  addSprite('ship_r', nose, true, METAL);
  // The charge: a disc at the nose (x 32, y 7 in ship pixels = fat x 16, row 11), radius r.
  for (const r of [2, 3, 4]) {
    const g = nose.map((row) => row.slice());
    for (let y = -r; y <= r; y++) {
      for (let x = -r; x <= r; x++) {
        const d = Math.hypot(x * 2, y);
        if (d > r + 0.3) continue;
        const gx = 4 + x;
        const gy = 11 + y;
        if (gx >= 0 && gx < 12 && gy >= 0 && gy < 21) g[gy][gx] = d < r - 1.5 ? 3 : 2;
      }
    }
    addSprite(`ship_c${r}`, g, true, K.LBLUE);
  }
}
art.podFrames().forEach((f, i) => addSprite(`pod${i}`, mcGrid(fat(f), K.LBLUE), true, K.LBLUE));

// The cast, from the first stage's look; each stage recolours them (own colours in STAGE_LOOK).
const castSprite = (name, bm, own, opts = {}) => {
  let b = crop(fat(bm));
  b = fit(b, opts.w ?? 12, opts.h ?? 21);
  if (opts.flip) b = mirror(b);
  return addSprite(name, mcGrid(b, own), true, own);
};
cast.drifter.forEach((f, i) => castSprite(`drifter${i}`, f, FLESH0));
castSprite('darter', cast.darter[0], ARMOUR0);
castSprite('rear', cast.darter[0], ARMOUR0, { flip: true });
cast.spore.forEach((f, i) => castSprite(`spore${i}`, f, FLESH0));
castSprite('head', cast.head[0], FLESH0);
castSprite('segment', cast.segment[0], FLESH0);
cast.carrier.forEach((f, i) => castSprite(`carrier${i}`, f, METAL));
// Turrets: the armoured ball with its barrel, in five aims from down-right to down-left.
{
  const ball = crop(fat(cast.turret[0]));
  for (let k = 0; k < 5; k++) {
    const a = 0.15 + (k * (Math.PI - 0.3)) / 4;
    const g = mcGrid(ball, ARMOUR0, { ox: 6 - Math.floor(ball.w / 2), oy: 10 - Math.floor(ball.h / 2) });
    for (let i = 4; i <= 10; i++) {
      const gx = Math.round(6 + (Math.cos(a) * i) / 2);
      const gy = Math.round(10 + Math.sin(a) * i);
      if (gx >= 0 && gx < 12 && gy >= 0 && gy < 21) g[gy][gx] = i === 10 ? 3 : 2;
    }
    addSprite(`turret${k}`, g, true, ARMOUR0);
  }
}
// The cruiser: three sprites wide, squeezed to 21 rows.
{
  let b = crop(fat(cast.cruiser[0]));
  b = fit(b, 36, 21);
  for (let s = 0; s < 3; s++) {
    const part = new Bitmap(12, b.h);
    for (let y = 0; y < b.h; y++) for (let x = 0; x < 12; x++) part.set(x, y, b.get(s * 12 + x - Math.floor((36 - b.w) / 2), y));
    addSprite(`cruiser${s}`, mcGrid(part, ARMOUR0, { ox: 0 }), true, ARMOUR0);
  }
}
// Robots: the endoskeletons, hi-res and stretched to double height, facing left, then right.
const endo = art.endoskeleton();
const ROBOT_FRAMES = [[0, 0], [0, 2], [0, 4], [0, 6], [2, 6]]; // [aim, pose]: walking, standing, aiming up
const robotGrid = (bm, flip) => {
  const half = new Bitmap(bm.w, Math.ceil(bm.h / 2));
  for (let y = 0; y < half.h; y++) {
    for (let x = 0; x < bm.w; x++) {
      const a = bm.get(x, 2 * y);
      const c = bm.get(x, 2 * y + 1);
      half.set(x, y, a > art.BLACK ? a : c > art.BLACK ? c : art.CLEAR);
    }
  }
  const b = flip ? mirror(half) : half;
  return hiGrid(b, { ox: Math.floor((24 - b.w) / 2), oy: 21 - b.h });
};
for (const flip of [false, true]) {
  ROBOT_FRAMES.forEach(([a, p], i) => addSprite(`robot${flip ? 'R' : 'L'}${i}`, robotGrid(endo.frames[a][p].bitmap, flip), false, K.LGREY));
}
const robotMuzzle = endo.frames[0][6].muzzle;
addSprite('skull', hiGrid(endo.skull), false, K.LGREY);
// Power-ups: the capsules, their letters cut out.
const CAPSULES = [['S', art.YELLOW, K.YELLOW], ['W', art.LGREEN, K.LGREEN], ['B', art.LBLUE, K.LBLUE], ['*', art.PINK, K.LRED]];
for (const [l, c, k] of CAPSULES) addSprite(`cap${l === '*' ? 'X' : l}`, hiGrid(art.capsule(c, l)), false, k);
// Explosions: five frames of a fireball (own colour yellow/orange).
for (let f = 0; f < 5; f++) {
  const g = emptyGrid(12);
  const R = [2.5, 4.5, 6, 7.5, 8.5][f];
  let seed = 77 + f * 13;
  const rnd = () => ((seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
  for (let y = 0; y < 21; y++) {
    for (let x = 0; x < 12; x++) {
      const dx = (x - 5.5) * 2;
      const dy = y - 10;
      const d = Math.hypot(dx, dy) + rnd() * 1.6;
      if (d > R) continue;
      const t = d / R;
      let v;
      if (f <= 1) v = t < 0.5 ? 3 : 2;
      else if (f === 2) v = t < 0.35 ? 3 : t < 0.75 ? 2 : 1;
      else if (f === 3) v = t < 0.45 ? 0 : t < 0.8 ? 2 : 1;
      else v = t < 0.6 ? 0 : rnd() < 0.5 ? 1 : 0;
      g[y][x] = v;
    }
  }
  addSprite(`boom${f}`, g, true, K.YELLOW);
}
// The beam: a band of blue light with a white-hot core, four heights; X-expanded.
for (const h of [4, 8, 12, 16]) {
  const g = emptyGrid(12);
  const top = 10 - Math.floor(h / 2);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < 12; x++) {
      const edge = y === 0 || y === h - 1;
      const core = y >= Math.floor(h / 2) - 1 && y < Math.floor(h / 2) - 1 + Math.max(2, Math.floor(h / 4));
      g[top + y][x] = core ? 3 : edge ? 1 : 2;
    }
  }
  addSprite(`beam${h}`, g, true, K.LBLUE);
}
// The bosses' eye (the same shape for every boss, in its colours), and the C64's cursor.
{
  const b0 = art.boss(ST0.seed, ST0.look, 'head');
  b0.core.forEach((c, i) => addSprite(`eye${i}`, mcGrid(crop(fat(c), false), K.YELLOW), true, K.YELLOW));
  const seg = crop(fat(b0.segment));
  addSprite('limb', mcGrid(seg, FLESH0), true, FLESH0);
  // The limbs' balls in pairs, 7 pixels apart at 16 angles (half the sprites): centred on the
  // middle of the pair, the inner ball over the outer.
  for (let k = 0; k < 16; k++) {
    const a = (k * Math.PI * 2) / 16;
    const dx = (7 * Math.cos(a)) / 2;
    const dy = 7 * Math.sin(a);
    const cx0 = Math.floor((12 - seg.w) / 2) + seg.w / 2; // where the single ball's middle is
    const cy0 = Math.floor((21 - seg.h) / 2) + seg.h / 2;
    const g = emptyGrid(12);
    const put = (cx, cy) => {
      const one = mcGrid(seg, FLESH0, { ox: Math.round(cx - seg.w / 2), oy: Math.round(cy - seg.h / 2) });
      for (let y = 0; y < 21; y++) for (let x = 0; x < 12; x++) if (one[y][x]) g[y][x] = one[y][x];
    };
    put(cx0 + dx / 2, cy0 + dy / 2);
    put(cx0 - dx / 2, cy0 - dy / 2);
    addSprite(`limb2_${k}`, g, true, FLESH0);
  }
  const cur = new Bitmap(16, 10);
  cur.fill(2, 1, 12, 8, art.LBLUE);
  addSprite('cursor', hiGrid(cur, { ox: 0, oy: 0 }), false, K.LBLUE);
}
if (sprites.length > 80) throw new Error(`too many sprites: ${sprites.length}`);

// ---------------------------------------------------------------------------
// Characters: one 2K set at $2000
// ---------------------------------------------------------------------------
const charset = new Uint8Array(2048);
const charName = new Map();
// MC tile: 8 rows of 4 roles (0 bg, 1 $D022, 2 $D023, 3 colour RAM)
function setMC(code, rows, name) {
  for (let y = 0; y < 8; y++) {
    let v = 0;
    for (let x = 0; x < 4; x++) v = (v << 2) | (rows[y][x] & 3);
    charset[code * 8 + y] = v;
  }
  if (name) charName.set(name, code);
}
function setHi(code, rows, name) {
  for (let y = 0; y < 8; y++) {
    let v = 0;
    for (let x = 0; x < 8; x++) v = (v << 1) | (rows[y]?.[x] ? 1 : 0);
    charset[code * 8 + y] = v;
  }
  if (name) charName.set(name, code);
}
const blank8 = () => Array.from({ length: 8 }, () => new Array(8).fill(0));

// The font, the web game's own 5x7 capitals in bold, at their C64 screen codes.
const screenCode = (ch) => {
  if (ch >= 'A' && ch <= 'Z') return ch.charCodeAt(0) - 64;
  const s = { ' ': 0x20, '!': 0x21, "'": 0x27, '*': 0x2a, ',': 0x2c, '-': 0x2d, '.': 0x2e, ':': 0x3a, '<': 0x3c, '>': 0x3e, '?': 0x3f };
  if (ch >= '0' && ch <= '9') return ch.charCodeAt(0);
  return s[ch];
};
const FONT = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!\'*,-.:<>?';
for (const ch of FONT) {
  const b = new Bitmap(8, 8);
  art.drawGlyph(b, ch, 1, 0, art.WHITE, true);
  const rows = blank8();
  for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) rows[y][x] = b.get(x, y) ? 1 : 0;
  setHi(screenCode(ch), rows);
}
// Stars: dots in the sky, in the playfield's colours.
const STAR_CODES = [0x1b, 0x1c, 0x1d, 0x23, 0x24, 0x25, 0x26];
const STAR_DOTS = [[1, 2, 1], [3, 5, 3], [2, 1, 2], [0, 6, 1], [2, 4, 3], [1, 7, 1], [3, 3, 2]]; // [x, y, role]
STAR_CODES.forEach((code, i) => {
  const rows = Array.from({ length: 8 }, () => [0, 0, 0, 0]);
  const [x, y, r] = STAR_DOTS[i];
  rows[y][x] = r;
  setMC(code, rows);
});
// HUD: the line over it, a ship in reserve, a cell of the beam gauge.
setHi(0x1e, [[], [], [], [], [], [], [], [1, 1, 1, 1, 1, 1, 1, 1]], 'HUD_LINE');
setHi(0x1f, [[], [0, 1, 1, 1], [1, 1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1, 1], [], [], [], []], 'LIFE');
setHi(0x22, [[], [1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1], []], 'GAUGE');
// Big text: quarter blocks, 4x4 pixels each.
for (let q = 0; q < 16; q++) {
  const rows = blank8();
  for (let y = 0; y < 8; y++) {
    for (let x = 0; x < 8; x++) rows[y][x] = (q >> ((y < 4 ? 0 : 2) + (x < 4 ? 0 : 1))) & 1;
  }
  setHi(0x40 + q, rows);
}
// Enemy bullets: a 4x4 orb at 2-pixel steps; at the last step across a cell it takes two.
const ORB = [[0, 1, 1, 0], [1, 1, 1, 1], [1, 1, 1, 1], [0, 1, 1, 0]];
for (let sy = 0; sy < 3; sy++) {
  for (let sx = 0; sx < 5; sx++) {
    const rows = blank8();
    for (let y = 0; y < 4; y++) {
      for (let x = 0; x < 4; x++) {
        if (!ORB[y][x]) continue;
        const px = sx < 3 ? 2 * sx + x : sx === 3 ? 6 + x : x - 2;
        if (px >= 0 && px < 8) rows[2 * sy + y][px] = 1;
      }
    }
    setHi(0x50 + sy * 5 + sx, rows);
  }
}
// The ship's shots: a dash two pixels tall, at four heights in a cell.
for (let sy = 0; sy < 4; sy++) {
  const rows = blank8();
  for (let x = 1; x < 8; x++) rows[2 * sy][x] = rows[2 * sy + 1][x] = 1;
  setHi(0x60 + sy, rows);
}
// The boss's bar: 0-8 pixels filled, between two lines.
for (let k = 0; k <= 8; k++) {
  const rows = blank8();
  for (let x = 0; x < 8; x++) {
    rows[0][x] = rows[7][x] = 1;
    for (let y = 2; y <= 5; y++) if (x < k) rows[y][x] = 1;
  }
  setHi(0x64 + k, rows);
}
// Hazard stripes (two cells make one 16-pixel stripe; the game slides them along).
for (let k = 0; k < 2; k++) {
  const rows = blank8();
  for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) rows[y][x] = (x + 8 * k - y + 16) % 16 < 8 ? 1 : 0;
  setHi(0x6d + k, rows);
}
// A bevelled block for the title's logo (multicolour).
setMC(0x70, [[3, 3, 3, 3], [3, 2, 2, 2], [3, 2, 2, 2], [3, 2, 2, 2], [3, 2, 2, 2], [3, 2, 2, 1], [3, 2, 1, 1], [3, 1, 1, 1]], 'LOGO');

// Terrain: machinery after art.js's terrain(), in roles. 0 black, 1 dark, 2 mid, 3 light.
const PATTERNS = [
  (i, j) => [3, 2, 1, 0][j % 4], // pipes lying along
  (i, j) => (i === 0 ? 0 : i === 1 ? 3 : [3, 3, 2, 2, 1, 1, 0, 0][j % 8]), // a fat pipe, with joints
  (i) => [3, 2, 1][i % 3], // ribs
  (i, j) => ((i + j) % 2 ? 0 : 1), // a grille
  (i, j) => (i % 3 === 1 && j % 3 === 1 ? 3 : 2), // a bolted plate
  (i, j) => (j > 0 && j < 7 && i > 0 && i < 3 ? (j % 2 ? 0 : 1) : 2), // a vent
];
const tile = (fn) => Array.from({ length: 8 }, (_, y) => Array.from({ length: 4 }, (_, x) => fn(x, y)));
const flipV = (t) => t.slice().reverse();
const edge = (t) => t.map((row) => [0, ...row.slice(1)]);
const SOLID = new Map(); // code -> [first solid row, last solid row]
let code = 0x80;
const terrainTile = (name, t, solid = [0, 7]) => {
  setMC(code, t, name);
  SOLID.set(code, solid);
  code++;
};
terrainTile('SURF_F', tile((x, y) => [3, 3, 2, 0, 0, 3, 2, 2][y]));
terrainTile('CSURF_F', tile((x, y) => [2, 2, 3, 0, 1, 0, 1, 2][y]));
terrainTile('SURF_H', tile((x, y) => (y < 4 ? 0 : [3, 3, 2, 0][y - 4])), [4, 7]);
terrainTile('CSURF_H', tile((x, y) => (y >= 4 ? 0 : [1, 0, 1, 2][y])), [0, 3]);
for (let p = 0; p < PATTERNS.length; p++) {
  const body = tile((x, y) => PATTERNS[p](x, y + 2));
  const top = tile((x, y) => (y === 0 ? 0 : y === 1 ? 3 : PATTERNS[p](x, y - 2)));
  terrainTile(`BODY${p}`, body);
  terrainTile(`FTOP${p}`, top);
  terrainTile(`CBOT${p}`, flipV(top));
  terrainTile(`BODY${p}E`, edge(body));
  terrainTile(`FTOP${p}E`, edge(top));
  terrainTile(`CBOT${p}E`, edge(flipV(top)));
}
terrainTile('DEEP', tile((x, y) => ((x + y) % 2 ? 0 : 1)));
terrainTile('DEEP_BLACK', tile(() => 0));
const tankRow = (shades) => tile((x, y) => (y === 0 ? 0 : y === 1 ? (shades[x] === 1 ? 2 : shades[x] === 0 ? 0 : 3) : shades[x]));
terrainTile('TANK1', tankRow([0, 2, 3, 0]));
terrainTile('TANKL', tankRow([0, 1, 2, 3]));
terrainTile('TANKR', tankRow([3, 2, 1, 0]));
const TERRAIN_END = code;
if (TERRAIN_END > 0xc0) throw new Error('terrain tiles overflow');
const PROP_POOL = 0xc0;
const BOSS_FIRST = 0x82; // codes the boss may take: all but the arena's SURF_F and CSURF_F

// ---------------------------------------------------------------------------
// Stage looks: the C64 colours of each stage
// ---------------------------------------------------------------------------
// sky ($D021), rock dark ($D022), rock mid ($D023), rock light (colour RAM, 0-7),
// flesh, armour (sprite colours), eye (boss eye sprite colour), text colour for the name
const LOOKS = [
  { sky: K.BLACK, dark: K.DGREY, mid: K.LGREY, light: K.WHITE, flesh: K.RED, armour: K.LBLUE, eye: K.YELLOW },
  { sky: K.BLACK, dark: K.BLUE, mid: K.PURPLE, light: K.WHITE, flesh: K.GREEN, armour: K.GREY, eye: K.RED },
  { sky: K.BLACK, dark: K.BROWN, mid: K.ORANGE, light: K.YELLOW, flesh: K.LBLUE, armour: K.GREY, eye: K.RED },
  { sky: K.BLACK, dark: K.DGREY, mid: K.GREY, light: K.CYAN, flesh: K.ORANGE, armour: K.LBLUE, eye: K.RED },
  { sky: K.BLUE, dark: K.BLACK, mid: K.LBLUE, light: K.WHITE, flesh: K.ORANGE, armour: K.GREY, eye: K.RED },
];

// ---------------------------------------------------------------------------
// The old computers: one at a time in the pool at $C0-$FF
// ---------------------------------------------------------------------------
// Prop pixels take roles by brightness: dark -> $D022, mid -> $D023, bright -> colour RAM,
// whose colour (0-7) each cell picks for its brightest pixels.
const lum = (c) => {
  const [r, g, b] = rgb(c);
  return 0.3 * r + 0.59 * g + 0.11 * b;
};
function convertProp(kind) {
  const { bitmap } = art.prop(kind);
  const w = bitmap.w * 2;
  const cols = Math.ceil(w / 8);
  const rows = Math.ceil(bitmap.h / 8);
  const yOff = rows * 8 - bitmap.h; // bottom aligned
  const chars = [];
  const map = [];
  const cram = [];
  const solid = [];
  const key = new Map();
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      const cell = [];
      const bright = new Map();
      for (let y = 0; y < 8; y++) {
        const row = [];
        for (let x = 0; x < 4; x++) {
          const fx = c * 4 + x;
          const fy = r * 8 + y - yOff;
          const p = fx < bitmap.w && fy >= 0 ? bitmap.get(fx, fy) : art.CLEAR;
          if (p === art.CLEAR || p === art.BLACK) {
            row.push(p === art.BLACK ? 4 : 0); // 4 = solid black, drawn as background
            continue;
          }
          const k = WEB2C64.get(p);
          const l = lum(k);
          if (l < 70) row.push(1);
          else if (l < 135) row.push(2);
          else {
            row.push(3);
            bright.set(k, (bright.get(k) ?? 0) + 1);
          }
        }
        cell.push(row);
      }
      // colour RAM: the brightest pixels' colour, brought into 0-7
      let col = K.WHITE;
      if (bright.size) {
        const [k] = [...bright.entries()].sort((a, b) => b[1] - a[1])[0];
        col = k < 8 ? k : nearest(k, [0, 1, 2, 3, 4, 5, 6, 7]);
      }
      let top = 8;
      for (let x = 0; x < 4; x++) for (let y = 0; y < 8; y++) if (cell[y][x]) { top = Math.min(top, y); break; }
      const t = cell.map((row) => row.map((v) => (v === 4 ? 0 : v)));
      const sig = t.flat().join('');
      if (top === 8) {
        map.push(0x20);
      } else {
        if (!key.has(sig)) {
          key.set(sig, chars.length);
          chars.push({ t, top });
        }
        map.push(PROP_POOL + key.get(sig));
      }
      cram.push(col);
      solid.push(top);
    }
  }
  if (chars.length > 64) throw new Error(`${kind}: ${chars.length} chars`);
  return { kind, cols, rows, chars, map, cram };
}
const PROPS = ['ibm', 'c64', 'zx81'].map(convertProp);

// ---------------------------------------------------------------------------
// Bosses: multicolour characters in the arena, with their own $D022/$D023
// ---------------------------------------------------------------------------
function convertBoss(index) {
  const S = stg.STAGES[index];
  const b = art.boss(S.seed, S.look, S.kind);
  if (S.kind === 'c64') return convertHiresBoss(index, S, b);
  const body = fat(b.body[0]); // fat pixels
  const cols = Math.ceil(body.w / 4);
  const rows = Math.ceil(body.h / 8);
  const xOff = Math.floor((cols * 4 - body.w) / 2);
  const yOff = Math.floor((rows * 8 - body.h) / 2);
  const sky = LOOKS[index].sky;
  const pix = (fx, fy) => {
    const x = fx - xOff;
    const y = fy - yOff;
    if (x < 0 || y < 0 || x >= body.w || y >= body.h) return -1;
    const p = body.get(x, y);
    if (p === art.CLEAR) return -1;
    return WEB2C64.get(p);
  };
  // Try every pair for $D022/$D023; each cell picks its colour RAM.
  let best = null;
  for (let d2 = 0; d2 < 16; d2++) {
    for (let d3 = 0; d3 < 16; d3++) {
      if (d2 === sky || d3 === sky || d3 === d2) continue;
      let err = 0;
      for (let r = 0; r < rows && (!best || err < best.err); r++) {
        for (let c = 0; c < cols; c++) {
          let cellBest = Infinity;
          for (let cr = 0; cr < 8; cr++) {
            let e = 0;
            const set = [sky, d2, d3, cr];
            for (let y = 0; y < 8; y++) for (let x = 0; x < 4; x++) {
              const p = pix(c * 4 + x, r * 8 + y);
              if (p < 0) continue;
              e += dist(p, set[nearest(p, set)]);
            }
            cellBest = Math.min(cellBest, e);
          }
          err += cellBest;
        }
      }
      if (!best || err < best.err) best = { err, d2, d3 };
    }
  }
  const { d2, d3 } = best;
  const chars = [];
  const key = new Map();
  const map = [];
  const cram = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      let cellBest = null;
      for (let cr = 0; cr < 8; cr++) {
        const set = [sky, d2, d3, cr];
        let e = 0;
        const t = [];
        for (let y = 0; y < 8; y++) {
          const row = [];
          for (let x = 0; x < 4; x++) {
            const p = pix(c * 4 + x, r * 8 + y);
            if (p < 0) { row.push(0); continue; }
            const n = nearest(p, set);
            e += dist(p, set[n]);
            row.push(n);
          }
          t.push(row);
        }
        if (!cellBest || e < cellBest.e) cellBest = { e, t, cr };
      }
      const empty = cellBest.t.every((row) => row.every((v) => v === 0));
      if (empty) {
        map.push(0x20);
        cram.push(0);
        continue;
      }
      const sig = cellBest.t.flat().join('');
      if (!key.has(sig)) {
        key.set(sig, chars.length);
        chars.push(cellBest.t);
      }
      map.push(key.get(sig));
      cram.push(cellBest.cr);
    }
  }
  // Too many characters: merge the closest pairs until they fit.
  const LIMIT = 0x100 - BOSS_FIRST;
  const merged = chars.map((t, i) => i);
  let live = chars.map((t, i) => i);
  const diff = (a, b) => {
    let d = 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 4; x++) if (chars[a][y][x] !== chars[b][y][x]) d++;
    return d;
  };
  while (live.length > LIMIT) {
    let bi = 0, bj = 1, bd = Infinity;
    for (let i = 0; i < live.length; i++) for (let j = i + 1; j < live.length; j++) {
      const d = diff(live[i], live[j]);
      if (d < bd) { bd = d; bi = i; bj = j; }
    }
    const from = live[bj];
    for (let k = 0; k < merged.length; k++) if (merged[k] === from) merged[k] = live[bi];
    live.splice(bj, 1);
  }
  const finalIndex = new Map(live.map((c, i) => [c, i]));
  const outChars = live.map((c) => chars[c]);
  const outMap = map.map((m) => (m === 0x20 ? 0x20 : BOSS_FIRST + finalIndex.get(merged[m])));
  // Where its eye, guns and limbs are, in pixels from the top left of its cells.
  const at = (x, y) => ({ x: Math.round(x + 2 * xOff), y: Math.round(y + yOff) });
  return {
    index, kind: S.kind, name: S.boss, cols, rows, d2, d3, chars: outChars, map: outMap, cram,
    core: at(b.coreAt.x, b.coreAt.y), coreSize: { w: b.core[0].w, h: b.core[0].h },
    guns: b.guns.map((g) => at(g.x, g.y)),
    limbs: b.limbs.map((l) => ({ ...at(l.x, l.y), angle: l.angle, length: l.length })),
    uniqueBefore: chars.length,
  };
}
const BOSSES = [0, 1, 2, 3, 4].map(convertBoss);

// The C64 boss is a C64 screen with text in single pixels: it stays hi-res
// (the playfield switches to hi-res for its fight), one colour a cell over
// the blue sky.
function convertHiresBoss(index, S, b) {
  const body = b.body[0];
  const cols = Math.ceil(body.w / 8);
  const rows = Math.ceil(body.h / 8);
  const xOff = Math.floor((cols * 8 - body.w) / 2);
  const yOff = Math.floor((rows * 8 - body.h) / 2);
  const sky = LOOKS[index].sky;
  const C64B = (p) => (p === art.BLUE ? K.BLUE : p === art.LBLUE ? K.LBLUE : WEB2C64.get(p));
  const chars = [];
  const key = new Map();
  const map = [];
  const cram = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      // the cell's colours, by count; the commonest one that is not the sky draws it
      const count = new Map();
      for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) {
        const px = c * 8 + x - xOff;
        const py = r * 8 + y - yOff;
        if (px < 0 || py < 0 || px >= body.w || py >= body.h) continue;
        const p = body.get(px, py);
        if (p === art.CLEAR) continue;
        const k = C64B(p);
        if (k === sky) continue;
        count.set(k, (count.get(k) ?? 0) + 1);
      }
      if (!count.size) { map.push(0x20); cram.push(0); continue; }
      const ink = [...count.entries()].sort((a, b2) => b2[1] - a[1])[0][0];
      const t = [];
      for (let y = 0; y < 8; y++) {
        let v = 0;
        for (let x = 0; x < 8; x++) {
          const px = c * 8 + x - xOff;
          const py = r * 8 + y - yOff;
          let on = 0;
          if (px >= 0 && py >= 0 && px < body.w && py < body.h) {
            const p = body.get(px, py);
            if (p !== art.CLEAR) {
              const k = C64B(p);
              on = k !== sky && dist(k, ink) <= dist(k, sky) ? 1 : 0;
            }
          }
          v = (v << 1) | on;
        }
        t.push(v);
      }
      const sig = t.join(',');
      if (!key.has(sig)) { key.set(sig, chars.length); chars.push(t); }
      map.push(BOSS_FIRST + key.get(sig));
      cram.push(ink);
    }
  }
  if (chars.length > 0x100 - BOSS_FIRST) throw new Error('c64 boss: too many chars');
  const at = (x, y) => ({ x: Math.round(x + xOff), y: Math.round(y + yOff) });
  return {
    index, kind: S.kind, name: S.boss, cols, rows, d2: 0, d3: 0, hires: true,
    chars, map, cram,
    core: at(b.coreAt.x, b.coreAt.y), coreSize: { w: b.core[0].w, h: b.core[0].h },
    guns: b.guns.map((g) => at(g.x, g.y)), limbs: [], uniqueBefore: chars.length,
  };
}

// ---------------------------------------------------------------------------
// Stages: terrain in runs of char columns, the old computers, and the waves
// ---------------------------------------------------------------------------
const KIND_IDS = { swarm: 0, darters: 1, spores: 2, snake: 3, robots: 4, turrets: 5, cruiser: 6, carrier: 7, rear: 8 };
const PH = 168;
function convertStage(index) {
  const st = stg.stage(index);
  const L = st.level;
  const ncols = Math.ceil((st.length + 320) / 8) + 1;
  const arenaCol = Math.floor((st.length - 56) / 8); // flat from here on
  const F = [];
  const Cc = [];
  const kind = [];
  for (let c = 0; c < ncols; c++) {
    let g = 0, ce = 0;
    for (let k = 0; k < 4; k++) {
      const fc = Math.min(L.cols - 1, 4 * c + k);
      g = Math.max(g, L.ground[fc]);
      ce = Math.max(ce, L.ceil[fc]);
    }
    let f4 = Math.round(g / 4);
    let c4 = Math.round(ce / 4);
    if (c >= arenaCol) { f4 = 2; c4 = 2; }
    while (PH - 4 * (f4 + c4) < 72) { if (f4 > c4) f4--; else c4--; }
    F.push(Math.max(1, f4));
    Cc.push(c4);
    kind.push(0);
  }
  // Tanks: whole characters tall, from the floor (kind 1) or the ceiling (kind 2).
  for (const t of L.tanks) {
    const c0 = Math.floor(t.x0 / 4);
    const c1 = Math.max(c0 + 1, Math.round(t.x1 / 4));
    for (let c = c0; c < c1 && c < arenaCol; c++) {
      const h8 = Math.max(2, Math.round(t.h / 8)) * 2;
      if (t.fromTop) { Cc[c] = Math.min(h8, 42 - F[c] - 18); kind[c] = 2; }
      else { F[c] = Math.min(h8, 42 - Cc[c] - 18); kind[c] = 1; }
    }
  }
  // The old computers: on level ground a whole number of characters high.
  const props = [];
  for (const p of L.props) {
    const P = PROPS.find((q) => q.kind === p.kind);
    const c0 = Math.round(p.x / 4);
    let base = 0;
    for (let c = c0 - 1; c <= c0 + P.cols; c++) base = Math.max(base, F[c]);
    base = Math.ceil(base / 2) * 2;
    for (let c = c0 - 1; c <= c0 + P.cols; c++) { F[c] = base; kind[c] = 0; }
    props.push({ id: PROPS.indexOf(P), col: c0, base });
  }
  // Runs of equal columns: [floor | kind << 6, ceiling, length]
  const runs = [];
  for (let c = 0; c < ncols;) {
    let n = 1;
    while (c + n < ncols && n < 255 && F[c + n] === F[c] && Cc[c + n] === Cc[c] && kind[c + n] === kind[c]) n++;
    runs.push([F[c] | (kind[c] << 6), Cc[c], n]);
    c += n;
  }
  // Waves: where, what, how many; turrets and robots get their places on the ledges and floor.
  const waves = [];
  const spots = [];
  const floorAt = (wx) => F[Math.max(0, Math.min(ncols - 1, Math.floor(wx / 8)))] * 4;
  for (const w of st.waves) {
    let kindName = w.kind;
    let aux = 0;
    if (kindName === 'turrets' || kindName === 'robots') {
      const list = [];
      const enter = w.at + 320;
      if (kindName === 'turrets') {
        for (const l of w.ledges) {
          if (list.length >= w.count) break;
          if (l.side !== 'ceil') continue;
          const wx = Math.max(l.x0 + 8, Math.min(l.x1 - 8, enter + 40 + list.length * 36));
          const c = Math.floor(wx / 8);
          if (kind[c] || Cc[c] < 2) continue;
          list.push([wx, Cc[c] * 4]);
        }
        if (!list.length) kindName = 'robots';
      }
      if (kindName === 'robots') {
        let wx = enter + 12;
        for (let i = 0; i < w.count && wx < enter + 140; i++) {
          // bare, level floor a few characters wide, clear of the old computers
          for (; wx < enter + 140; wx += 8) {
            const c = Math.floor(wx / 8);
            const near = props.some((p) => c >= p.col - 2 && c <= p.col + PROPS[p.id].cols + 1);
            if (!near && kind[c] === 0 && Math.abs(floorAt(wx - 8) - floorAt(wx)) <= 4 && Math.abs(floorAt(wx + 8) - floorAt(wx)) <= 4) break;
          }
          if (wx >= enter + 140) break;
          list.push([wx, floorAt(wx)]);
          wx += 28;
        }
      }
      aux = spots.length;
      spots.push(...list.map(([x, y]) => [x, y]));
      waves.push({ at: w.at, kind: KIND_IDS[kindName], y: w.y, count: list.length, aux });
      continue;
    }
    waves.push({ at: w.at, kind: KIND_IDS[kindName], y: w.y, count: w.count, aux });
  }
  return { index, length: st.length, ncols, arenaCol, runs, props, waves, spots };
}
const STAGES = [0, 1, 2, 3, 4].map(convertStage);

// ---------------------------------------------------------------------------
// Output
// ---------------------------------------------------------------------------
const hex = (v) => '$' + v.toString(16).toUpperCase().padStart(2, '0');
const hex4 = (v) => '$' + v.toString(16).toUpperCase().padStart(4, '0');
const byteLines = (bytes, per = 16, indent = '        ') => {
  const out = [];
  for (let i = 0; i < bytes.length; i += per) out.push(`${indent}BYTE ${Array.from(bytes.slice(i, i + per), hex).join(',')}`);
  return out;
};

// Constants the code needs
const consts = [];
const eq = (name, v, comment = '') => consts.push(`${name.padEnd(16)}= ${typeof v === 'number' ? (v > 255 ? hex4(v) : hex(v)) : v}${comment ? `   ; ${comment}` : ''}`);
for (const [name, c] of charName) eq(`C_${name}`, c);
eq('C_TERRAIN_END', TERRAIN_END);
eq('C_PROP_POOL', PROP_POOL);
eq('C_BOSS_FIRST', BOSS_FIRST);
for (const s of sprites) eq(`P_${s.name.toUpperCase()}`, SPRITE_BASE / 64 + sprites.indexOf(s));
eq('ROBOT_MUZZLE_X', robotMuzzle.x);
eq('ROBOT_MUZZLE_Y', robotMuzzle.y);

// The charset (2K at $2000), with the solid table for the code
const charLines = ['; ---- characters ($2000): font, sky, HUD, big text, bullets, terrain', '        ORG $2000', 'charset_data:'];
charLines.push(...byteLines(charset));

// Sprite data
const spriteLines = ['; ---- sprites ($2800)', '        ORG $2800', 'sprite_data:'];
for (const s of sprites) {
  spriteLines.push(`; ${s.name}`);
  spriteLines.push(...byteLines(s.bytes.slice(0, 63), 21));
  spriteLines.push('        BYTE 0');
}

// Data that lives in the code area: solid table, props, bosses, stages
const data = [];
data.push('; ---- which pixel rows of each character are solid: first row, last row (8 = none)');
const solidLo = new Uint8Array(256).fill(8);
const solidHi = new Uint8Array(256).fill(0);
for (const [c, [lo, hi]] of SOLID) { solidLo[c] = lo; solidHi[c] = hi; }
data.push('solid_lo_init:', ...byteLines(solidLo));
data.push('solid_hi_init:', ...byteLines(solidHi));
// the terrain tiles $80-$BF, kept to put back after a boss
data.push('; ---- the terrain characters, to put back after a boss has borrowed them');
data.push('terrain_chars:', ...byteLines(charset.slice(0x80 * 8, 0xc0 * 8)));
// big text: the web game's 5x7 font, a table for each row, by screen code (bit 4 the left)
data.push('; ---- the 5x7 font for big text: seven rows, each a table by screen code');
const bigRows = Array.from({ length: 7 }, () => new Uint8Array(64));
for (const ch of FONT) {
  const b = new Bitmap(5, 7);
  art.drawGlyph(b, ch, 0, 0, art.WHITE, false);
  const sc = screenCode(ch);
  if (sc >= 64) continue;
  for (let y = 0; y < 7; y++) {
    let v = 0;
    for (let x = 0; x < 5; x++) v = (v << 1) | (b.get(x, y) ? 1 : 0);
    bigRows[y][sc] = v;
  }
}
bigRows.forEach((row, y) => data.push(`big_font${y}:`, ...byteLines(row)));
data.push('big_rows_lo: BYTE ' + bigRows.map((r, y) => `<big_font${y}`).join(','));
data.push('big_rows_hi: BYTE ' + bigRows.map((r, y) => `>big_font${y}`).join(','));

data.push('; ---- the old computers: size, characters, map, colours, solid tops');
PROPS.forEach((p, i) => {
  const bytes = [];
  for (const ch of p.chars) for (let y = 0; y < 8; y++) bytes.push(ch.t[y].reduce((v, r) => (v << 2) | r, 0));
  data.push(`prop${i}_chars:   ; ${p.kind}: ${p.chars.length} characters, ${p.cols}x${p.rows}`);
  data.push(...byteLines(bytes));
  data.push(`prop${i}_map:`, ...byteLines(p.map, p.cols));
  data.push(`prop${i}_cram:`, ...byteLines(p.cram.map((c) => c | 8), p.cols));
  data.push(`prop${i}_tops:`, ...byteLines(p.chars.map((c) => c.top)));
});
data.push('prop_cols:   BYTE ' + PROPS.map((p) => p.cols).join(','));
data.push('prop_rows:   BYTE ' + PROPS.map((p) => p.rows).join(','));
data.push('prop_nchars: BYTE ' + PROPS.map((p) => p.chars.length).join(','));
for (const part of ['chars', 'map', 'cram', 'tops']) {
  data.push(`prop_${part}_lo: BYTE ${PROPS.map((p, i) => `<prop${i}_${part}`).join(',')}`);
  data.push(`prop_${part}_hi: BYTE ${PROPS.map((p, i) => `>prop${i}_${part}`).join(',')}`);
}

data.push('; ---- the bosses: characters, map, colour RAM, colours and where their eye is');
BOSSES.forEach((b) => {
  const bytes = [];
  if (b.hires) for (const t of b.chars) bytes.push(...t);
  else for (const t of b.chars) for (let y = 0; y < 8; y++) bytes.push(t[y].reduce((v, r) => (v << 2) | r, 0));
  const solid = b.chars.map((t) => {
    let lo = 8, hi = 0;
    t.forEach((row, y) => { if (b.hires ? row : row.some((v) => v)) { lo = Math.min(lo, y); hi = Math.max(hi, y); } });
    return [lo, hi];
  });
  data.push(`boss${b.index}_chars:   ; ${b.name}: ${b.chars.length} characters (${b.uniqueBefore} before merging), ${b.cols}x${b.rows}`);
  data.push(...byteLines(bytes));
  data.push(`boss${b.index}_map:`, ...byteLines(b.map, b.cols));
  data.push(`boss${b.index}_cram:`, ...byteLines(b.cram.map((c) => (b.hires ? c : c | 8)), b.cols));
  data.push(`boss${b.index}_solid_lo:`, ...byteLines(solid.map((s) => s[0])));
  data.push(`boss${b.index}_solid_hi:`, ...byteLines(solid.map((s) => s[1])));
});
for (const part of ['chars', 'map', 'cram', 'solid_lo', 'solid_hi']) {
  data.push(`boss_${part}_lo: BYTE ${BOSSES.map((b) => `<boss${b.index}_${part}`).join(',')}`);
  data.push(`boss_${part}_hi: BYTE ${BOSSES.map((b) => `>boss${b.index}_${part}`).join(',')}`);
}
data.push('boss_nchars: BYTE ' + BOSSES.map((b) => b.chars.length).join(','));
data.push('boss_cols:   BYTE ' + BOSSES.map((b) => b.cols).join(','));
data.push('boss_rows:   BYTE ' + BOSSES.map((b) => b.rows).join(','));
data.push('boss_d022:   BYTE ' + BOSSES.map((b) => b.d2).join(','));
data.push('boss_d023:   BYTE ' + BOSSES.map((b) => b.d3).join(','));
data.push('boss_core_x: BYTE ' + BOSSES.map((b) => b.core.x).join(',') + '   ; pixels from its top left');
data.push('boss_core_y: BYTE ' + BOSSES.map((b) => b.core.y).join(','));
data.push('boss_core_w: BYTE ' + BOSSES.map((b) => b.coreSize.w).join(','));
data.push('boss_core_h: BYTE ' + BOSSES.map((b) => b.coreSize.h).join(','));
data.push('boss_gun0_x: BYTE ' + BOSSES.map((b) => b.guns[0].x).join(','));
data.push('boss_gun0_y: BYTE ' + BOSSES.map((b) => b.guns[0].y).join(','));
data.push('boss_gun1_x: BYTE ' + BOSSES.map((b) => b.guns[1].x).join(','));
data.push('boss_gun1_y: BYTE ' + BOSSES.map((b) => b.guns[1].y).join(','));
data.push('boss_limbs:  BYTE ' + BOSSES.map((b) => b.limbs.length).join(','));
const limb = (b, i) => b.limbs[i] ?? { x: 0, y: 0, angle: 0, length: 0 };
const ang = (a) => (Math.round((a / (2 * Math.PI)) * 256) + 256) & 255;
for (const i of [0, 1]) {
  data.push(`boss_limb${i}_x: BYTE ` + BOSSES.map((b) => limb(b, i).x).join(','));
  data.push(`boss_limb${i}_y: BYTE ` + BOSSES.map((b) => limb(b, i).y).join(','));
  data.push(`boss_limb${i}_a: BYTE ` + BOSSES.map((b) => ang(limb(b, i).angle)).join(','));
}

data.push('; ---- the stages: terrain runs (floor | kind*64, ceiling, columns), in half-rows of 4 pixels');
STAGES.forEach((s) => {
  data.push(`stage${s.index}_runs:   ; ${s.runs.length} runs, ${s.ncols} columns, the arena from column ${s.arenaCol}`);
  data.push(...byteLines(s.runs.flat(), 24));
  data.push('        BYTE $FF');
  data.push(`stage${s.index}_props:   ; column (2 bytes), which, floor`);
  for (const p of s.props) data.push(`        WORD ${p.col}`, `        BYTE ${p.id},${p.base}`);
  data.push('        WORD $FFFF');
  data.push(`stage${s.index}_waves:   ; scroll position (2 bytes), kind, y, count, first spot`);
  for (const w of s.waves) data.push(`        WORD ${w.at}`, `        BYTE ${w.kind},${w.y},${w.count},${w.aux}`);
  data.push('        WORD $FFFF');
  data.push(`stage${s.index}_spots:   ; turret and robot places: world x (2 bytes), height`);
  for (const [x, y] of s.spots) data.push(`        WORD ${x}`, `        BYTE ${y}`);
});
for (const part of ['runs', 'props', 'waves', 'spots']) {
  data.push(`stage_${part}_lo: BYTE ${STAGES.map((s) => `<stage${s.index}_${part}`).join(',')}`);
  data.push(`stage_${part}_hi: BYTE ${STAGES.map((s) => `>stage${s.index}_${part}`).join(',')}`);
}
data.push('stage_length_lo: BYTE ' + STAGES.map((s) => `<${s.length}`).join(','));
data.push('stage_length_hi: BYTE ' + STAGES.map((s) => `>${s.length}`).join(','));
data.push('; ---- each stage\'s colours: sky, rock dark, rock mid, rock light, flesh, armour, eye');
for (const f of ['sky', 'dark', 'mid', 'light', 'flesh', 'armour', 'eye']) data.push(`look_${f}: BYTE ${LOOKS.map((l) => l[f]).join(',')}`);

writeFileSync(`${OUT}/gen_consts.asm`, consts.join('\n') + '\n');
writeFileSync(`${OUT}/gen_charset.asm`, charLines.join('\n') + '\n');
writeFileSync(`${OUT}/gen_sprites.asm`, spriteLines.join('\n') + '\n');
writeFileSync(`${OUT}/gen_data.asm`, data.join('\n') + '\n');

// ---------------------------------------------------------------------------
// Report and previews
// ---------------------------------------------------------------------------
console.log(`sprites ${sprites.length}/80, terrain codes $80-${hex(TERRAIN_END - 1)}`);
for (const p of PROPS) console.log(`prop ${p.kind}: ${p.cols}x${p.rows}, ${p.chars.length} chars`);
for (const b of BOSSES) console.log(`boss ${b.index} ${b.kind}: ${b.cols}x${b.rows}, ${b.uniqueBefore} -> ${b.chars.length} chars, d022 ${b.d2} d023 ${b.d3}, core`, b.core, 'guns', b.guns, 'limbs', b.limbs.map((l) => [l.x, l.y]));
for (const s of STAGES) console.log(`stage ${s.index}: ${s.ncols} cols, ${s.runs.length} runs (${s.runs.length * 3} bytes), ${s.waves.length} waves, ${s.spots.length} spots, props`, s.props.map((p) => [p.id, p.col, p.base]));

// Sprite sheet in stage 1 colours
{
  const per = 10;
  const sh = new Sheet(per * 28 + 4, Math.ceil(sprites.length / per) * 25 + 4, 0x000000);
  sprites.forEach((s, i) => {
    const ox = 4 + (i % per) * 28;
    const oy = 4 + Math.floor(i / per) * 25;
    for (let y = 0; y < 21; y++) {
      for (let x = 0; x < 24; x++) {
        let c = null;
        if (s.mc) {
          const v = s.grid[y][x >> 1];
          c = v === 1 ? K.DGREY : v === 2 ? s.own : v === 3 ? K.WHITE : null;
        } else if (s.grid[y][x]) c = s.own;
        sh.set(ox + x, oy + y, c === null ? 0x181818 : C64RGB[c]);
      }
    }
  });
  sh.save(`${OUT}/preview_sprites.png`, 2);
}
// The charset in stage 1 colours, and each boss and prop as it will look
{
  const look = LOOKS[0];
  const drawChar = (sh, code, ox, oy, cram, d2 = look.dark, d3 = look.mid, bg = look.sky, cs = charset) => {
    for (let y = 0; y < 8; y++) {
      const v = cs[code * 8 + y];
      for (let x = 0; x < 8; x++) {
        let c;
        if (cram >= 8) {
          const bits = (v >> (6 - (x & ~1))) & 3;
          c = [bg, d2, d3, cram & 7][bits];
        } else c = (v >> (7 - x)) & 1 ? cram : bg;
        sh.set(ox + x, oy + y, C64RGB[c]);
      }
    }
  };
  const sh = new Sheet(16 * 9 + 2, 16 * 9 + 2, 0x303030);
  for (let code = 0; code < 256; code++) {
    const mc = code >= 0x80 || STAR_CODES.includes(code) || code === 0x70;
    drawChar(sh, code, 2 + (code % 16) * 9, 2 + Math.floor(code / 16) * 9, mc ? 8 | look.light : 1);
  }
  sh.save(`${OUT}/preview_chars.png`, 2);

  const bsh = new Sheet(5 * 124, 104, 0x303030);
  BOSSES.forEach((b, bi) => {
    if (b.hires) return;
    const cs = charset.slice();
    b.chars.forEach((t, i) => t.forEach((row, y) => { cs[(BOSS_FIRST + i) * 8 + y] = row.reduce((v, r) => (v << 2) | r, 0); }));
    for (let r = 0; r < b.rows; r++) for (let c = 0; c < b.cols; c++) {
      const m = b.map[r * b.cols + c];
      drawChar(bsh, m, bi * 124 + c * 8, r * 8, m === 0x20 ? 8 : b.cram[r * b.cols + c] | 8, b.d2, b.d3, LOOKS[bi].sky, cs);
    }
  });
  bsh.save(`${OUT}/preview_bosses.png`, 1);

  const psh = new Sheet(3 * 116, 44, 0x303030);
  PROPS.forEach((p, pi) => {
    const cs = charset.slice();
    p.chars.forEach((ch, i) => ch.t.forEach((row, y) => { cs[(PROP_POOL + i) * 8 + y] = row.reduce((v, r) => (v << 2) | r, 0); }));
    for (let r = 0; r < p.rows; r++) for (let c = 0; c < p.cols; c++) {
      const m = p.map[r * p.cols + c];
      drawChar(psh, m, pi * 116 + c * 8, r * 8, p.cram[r * p.cols + c] | 8, look.dark, look.mid, look.sky, cs);
    }
  });
  psh.save(`${OUT}/preview_props.png`, 2);
}

// ---------------------------------------------------------------------------
// Preview: the column renderer the game uses, drawing a stretch of a stage
// ---------------------------------------------------------------------------
export function renderColumns(s, from, count, rnd) {
  // expand runs
  const F = [], Cc = [], kind = [];
  for (const [fk, c, n] of s.runs) for (let i = 0; i < n; i++) { F.push(fk & 63); kind.push(fk >> 6); Cc.push(c); }
  const screen = [];
  let panelLeft = 0, p0 = 0, p1 = 0;
  const T = (name) => charName.get(name);
  for (let c = 0; c < from + count; c++) {
    let edgeCol = false;
    if (panelLeft === 0) { panelLeft = 1 + (rnd() % 3); p0 = rnd() % 6; p1 = rnd() % 6; edgeCol = true; }
    panelLeft--;
    if (c < from) continue;
    const col = new Array(21).fill(0x20);
    const pat = (base, p) => T(`${base}${p}${edgeCol ? 'E' : ''}`);
    // floor
    const fy = 168 - 4 * F[c];
    const fr = fy >> 3;
    const half = (fy & 7) === 4;
    const tankAt = (k) => kind[k] === kind[c] && kind[c] !== 0;
    const tankTile = tankAt(c - 1) && !tankAt(c + 1) ? T('TANKR') : !tankAt(c - 1) && tankAt(c + 1) ? T('TANKL') : T('TANK1');
    const fseq = half ? ['FTOP', p0, 'BODY', p0, 'FTOP', p1, 'BODY', p1] : ['BODY', p0, 'FTOP', p1, 'BODY', p1];
    for (let r = fr; r < 21; r++) {
      if (kind[c] === 1) { col[r] = tankTile; continue; }
      const d = r - fr;
      if (d === 0) col[r] = T(half ? 'SURF_H' : 'SURF_F');
      else if (2 * d - 1 < fseq.length) col[r] = pat(fseq[2 * (d - 1)], fseq[2 * (d - 1) + 1]);
      else col[r] = T('DEEP');
    }
    // ceiling
    const C4 = Cc[c];
    if (C4 > 0) {
      const chalf = C4 & 1;
      const cr = chalf ? (C4 - 1) >> 1 : (C4 >> 1) - 1;
      const cseq = chalf ? ['CBOT', p0, 'BODY', p0, 'CBOT', p1, 'BODY', p1] : ['BODY', p0, 'CBOT', p1, 'BODY', p1];
      for (let r = cr; r >= 0; r--) {
        if (kind[c] === 2) { col[r] = tankTile; continue; }
        const d = cr - r;
        if (d === 0) col[r] = T(chalf ? 'CSURF_H' : 'CSURF_F');
        else if (2 * d - 1 < cseq.length) col[r] = pat(cseq[2 * (d - 1)], cseq[2 * (d - 1) + 1]);
        else col[r] = T('DEEP');
      }
    }
    // stars
    for (let r = 0; r < 21; r++) if (col[r] === 0x20 && ((c * 7 + r * 13 + ((c * r) >> 2)) % 23) === 0) col[r] = STAR_CODES[(c + r) % STAR_CODES.length];
    // props
    for (const p of s.props) {
      const P = PROPS[p.id];
      if (c < p.col || c >= p.col + P.cols) continue;
      const baseRow = (168 - 4 * p.base) >> 3; // first row of the floor surface
      for (let r = 0; r < P.rows; r++) {
        const m = P.map[r * P.cols + (c - p.col)];
        if (m !== 0x20) col[baseRow - P.rows + r] = m;
      }
    }
    screen.push(col);
  }
  return screen;
}
{
  let seed = 0x5a;
  const rnd = () => { seed = (seed * 109 + 89) & 255; return seed; };
  const look = LOOKS[0];
  for (const [si, from] of [[0, 0], [0, 70], [0, 120], [1, 150], [2, 160], [4, 100]]) {
    const s = STAGES[si];
    const L = LOOKS[si];
    const scr = renderColumns(s, from, 40, rnd);
    const sh = new Sheet(320, 168, 0);
    const cs = charset.slice();
    const prop = s.props.find((p) => p.col >= from - 14 && p.col < from + 40);
    if (prop) PROPS[prop.id].chars.forEach((ch, i) => ch.t.forEach((row, y) => { cs[(PROP_POOL + i) * 8 + y] = row.reduce((v, r) => (v << 2) | r, 0); }));
    scr.forEach((col, x) => col.forEach((code, r) => {
      let cram = 8 | L.light;
      if (code >= PROP_POOL && prop) {
        const P = PROPS[prop.id];
        const baseRow = (168 - 4 * prop.base) >> 3;
        const pr = r - (baseRow - P.rows);
        const pc = from + x - prop.col;
        if (pr >= 0 && pr < P.rows && pc >= 0 && pc < P.cols) cram = 8 | P.cram[pr * P.cols + pc];
      }
      for (let y = 0; y < 8; y++) {
        const v = cs[code * 8 + y];
        for (let px = 0; px < 8; px++) {
          const bits = (v >> (6 - (px & ~1))) & 3;
          sh.set(x * 8 + px, r * 8 + y, C64RGB[[L.sky, L.dark, L.mid, cram & 7][bits]]);
        }
      }
    }));
    sh.save(`${OUT}/preview_stage${si}_${from}.png`, 1);
  }
}
