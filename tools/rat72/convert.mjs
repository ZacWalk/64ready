// Builds Rat72's data from the zacwalk.com game: the characters (font, terrain, HUD), the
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
const hwMod = await import(pathToFileURL(GAME + 'hardware.js'));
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

// Reference look for baking cast and boss-eye sprites (red flesh, light-blue armour, yellow eye);
// each stage recolours sprites at runtime from LOOKS.
const ST0 = stg.STAGES.find((s) => s.seed === 2026);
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
// The bosses' eye (the same shape for every boss, in its colours).
{
  const b0 = art.boss(ST0.seed, ST0.look, 'i8088');
  b0.core.forEach((c, i) => addSprite(`eye${i}`, mcGrid(crop(fat(c), false), K.YELLOW), true, K.YELLOW));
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
  const s = {
    ' ': 0x20, '!': 0x21, '#': 0x23, '$': 0x24, "'": 0x27, '(': 0x28, ')': 0x29,
    '*': 0x2a, '+': 0x2b, ',': 0x2c, '-': 0x2d, '.': 0x2e, '/': 0x2f, ':': 0x3a,
    '<': 0x3c, '>': 0x3e, '?': 0x3f, '[': 0x1b, ']': 0x1d,
  };
  if (ch >= '0' && ch <= '9') return ch.charCodeAt(0);
  return s[ch];
};
const FONT = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$\'()*+,-./:<>?[]';
for (const ch of FONT) {
  const b = new Bitmap(8, 8);
  art.drawGlyph(b, ch, 1, 0, art.WHITE, true);
  const rows = blank8();
  for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) rows[y][x] = b.get(x, y) ? 1 : 0;
  setHi(screenCode(ch), rows);
}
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
setMC(0x6f, [[3, 3, 3, 3], [3, 2, 2, 2], [3, 2, 2, 2], [3, 2, 2, 2], [3, 2, 2, 2], [3, 2, 2, 1], [3, 2, 1, 1], [3, 1, 1, 1]], 'LOGO');

// Screen-space stars: a hi-res dot at every x phase, at two different heights.
for (let phase = 0; phase < 16; phase++) {
  const rows = blank8();
  rows[phase < 8 ? 2 : 6][phase & 7] = 1;
  setHi(0x70 + phase, rows);
}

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
  { sky: K.BLACK, dark: K.BLUE, mid: K.LBLUE, light: K.WHITE, flesh: K.ORANGE, armour: K.LGREY, eye: K.RED },
  { sky: K.BLACK, dark: K.DGREY, mid: K.LGREY, light: K.WHITE, flesh: K.RED, armour: K.LBLUE, eye: K.YELLOW },
  { sky: K.BLACK, dark: K.BLUE, mid: K.PURPLE, light: K.WHITE, flesh: K.GREEN, armour: K.GREY, eye: K.RED },
  { sky: K.BLACK, dark: K.BROWN, mid: K.ORANGE, light: K.YELLOW, flesh: K.LBLUE, armour: K.GREY, eye: K.RED },
  { sky: K.BLACK, dark: K.DGREY, mid: K.GREY, light: K.CYAN, flesh: K.ORANGE, armour: K.LBLUE, eye: K.RED },
];

// ---------------------------------------------------------------------------
// The old computers, era peripherals & stage-opening CPU specimens:
// converted from hardware.js into multicolour characters ($C0-$DF pool).
// Stage-bound computers and CPU intros match their exact stage ($D022/$D023)
// palette perceptually; shared peripherals use brightness roles + accent colour RAM.
// ---------------------------------------------------------------------------
const lum = (c) => {
  const [r, g, b] = rgb(c);
  return 0.3 * r + 0.59 * g + 0.11 * b;
};
const rgbDist = ([r1, g1, b1], [r2, g2, b2]) => 2 * (r1 - r2) ** 2 + 4 * (g1 - g2) ** 2 + 3 * (b1 - b2) ** 2;
const rgbSat = ([r, g, b]) => Math.max(r, g, b) - Math.min(r, g, b);
const nearestC64Rgb = (col, choices = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]) => {
  let best = 0;
  let bd = Infinity;
  for (let i = 0; i < choices.length; i++) {
    const d = rgbDist(col, rgb(choices[i]));
    if (d < bd) { bd = d; best = i; }
  }
  return best;
};

// Which stage each stage-specific hardware sprite belongs to (for exact $D022/$D023 matching).
const HW_STAGE = {
  cpu_6502: 0, apple2: 0, c64: 0,
  cpu_z80: 1, spectrum: 1, amstrad: 1,
  cpu_8088: 2, ibm: 2, tandy1000: 2,
  cpu_68000: 3, amiga500: 3, macintosh: 3,
  cpu_80286: 4, ibmat: 4, clone286: 4,
};

// Perceptual RGB distance with hue-consistency guard so neutral grey chips don't drift
// to C64 mud-red (#68372B), green phosphor CRTs stay green, and warm beige cases never turn olive.
function c64PixelDist(p, c64Idx) {
  const target = rgb(c64Idx);
  let d = rgbDist(p, target);
  const [r, g, b] = p;
  const sat = Math.max(r, g, b) - Math.min(r, g, b);
  if (sat < 22) {
    // Neutral grey/charcoal: penalise strongly chromatic mud-red, green, purple, yellow.
    if (c64Idx === K.RED || c64Idx === K.GREEN || c64Idx === K.PURPLE) d += 18000;
    if (c64Idx === K.YELLOW && r < 150) d += 14000;
  } else if (g > r + 10 && g > b + 10) {
    // Green-phosphor CRT or green key: strongly favour GREEN, reject RED/PURPLE.
    if (c64Idx === K.GREEN || c64Idx === K.LGREEN) d *= 0.45;
    else if (c64Idx === K.RED || c64Idx === K.PURPLE) d += 25000;
  } else if (r >= g && g >= b && r - b >= 14) {
    // Warm beige / tan / brown casing: avoid olive GREEN or BLUE substitution.
    if (c64Idx === K.GREEN) d += 24000;
  }
  return d;
}

// Downsample hi-res hardware sprite (w x h) to C64 fat pixels (ceil(w/2) x targetH), preserving
// saturated accents (rainbow stripes, LEDs, CRT phosphor text, gold pins). Computers taller
// than 48px drop 2-4 uniform interior rows so they land cleanly on 6 exact C64 rows (no
// 3px 7th-row roof sliver that wastes tiles).
function hwFatRgb(hw, maxH = 48) {
  const fw = Math.ceil(hw.w / 2);
  let srcRows = Array.from({ length: hw.h }, (_, y) => y);
  if (hw.h > maxH) {
    // Drop the most redundant interior scanlines (smallest diff vs neighbour) until height == maxH.
    const rowSig = (y) => {
      const s = [];
      for (let x = 0; x < hw.w; x++) s.push(hw.px[y * hw.w + x]);
      return s;
    };
    const sigs = srcRows.map(rowSig);
    while (srcRows.length > maxH) {
      let bestIdx = 1, bestDiff = Infinity;
      for (let i = 2; i < srcRows.length - 2; i++) {
        let diff = 0;
        const a = sigs[srcRows[i]], b = sigs[srcRows[i - 1]];
        for (let x = 0; x < hw.w; x++) if (a[x] !== b[x]) diff++;
        if (diff < bestDiff) { bestDiff = diff; bestIdx = i; }
      }
      srcRows.splice(bestIdx, 1);
    }
  }
  const h = srcRows.length;
  const grid = Array.from({ length: h }, () => new Array(fw).fill(null));
  for (let y = 0; y < h; y++) {
    const sy = srcRows[y];
    for (let fx = 0; fx < fw; fx++) {
      const a = hw.px[sy * hw.w + fx * 2];
      const b = fx * 2 + 1 < hw.w ? hw.px[sy * hw.w + fx * 2 + 1] : 0;
      if (!a && !b) continue;
      if (a && !b) { grid[y][fx] = hw.palette[a]; continue; }
      if (!a && b) { grid[y][fx] = hw.palette[b]; continue; }
      const ca = hw.palette[a];
      const cb = hw.palette[b];
      const sa = rgbSat(ca), sb = rgbSat(cb);
      if (sa > sb + 35) grid[y][fx] = ca;
      else if (sb > sa + 35) grid[y][fx] = cb;
      else grid[y][fx] = [(ca[0] + cb[0]) >> 1, (ca[1] + cb[1]) >> 1, (ca[2] + cb[2]) >> 1];
    }
  }
  return { fw, h, grid };
}

function convertHardware(kind, { maxChars = 24, bottomAlign = true } = {}) {
  const hw = hwMod.hardware(kind);
  const { fw, h, grid } = hwFatRgb(hw, 48);
  const cols = Math.ceil(fw / 4);
  const rows = Math.ceil(h / 8);
  const xOff = Math.floor((cols * 4 - fw) / 2);
  const yOff = bottomAlign ? rows * 8 - h : Math.floor((rows * 8 - h) / 2);
  const stageIdx = HW_STAGE[kind];
  const stageLook = stageIdx !== undefined ? LOOKS[stageIdx] : null;
  const rawChars = [];
  const key = new Map();
  const map = [];
  const cram = [];

  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      let cell;
      let col;
      let top = 8;
      if (stageLook) {
        // Stage-aware perceptual RGB match against [sky, dark, mid, cr] for cr in 0..7.
        let best = null;
        for (let cr = 0; cr < 8; cr++) {
          const set = [stageLook.sky, stageLook.dark, stageLook.mid, cr];
          let err = 0;
          const t = [];
          let cellTop = 8;
          for (let y = 0; y < 8; y++) {
            const row = [];
            for (let x = 0; x < 4; x++) {
              const fx = c * 4 + x - xOff;
              const fy = r * 8 + y - yOff;
              const p = fx >= 0 && fx < fw && fy >= 0 && fy < h ? grid[fy][fx] : null;
              if (!p) { row.push(0); continue; }
              if (y < cellTop) cellTop = y;
              let bi = 0, bd = Infinity;
              for (let k = 0; k < 4; k++) {
                const d = c64PixelDist(p, set[k]);
                if (d < bd) { bd = d; bi = k; }
              }
              const wt = rgbSat(p) > 45 ? 2.4 : 1.0;
              err += bd * wt;
              row.push(bi);
            }
            t.push(row);
          }
          if (!best || err < best.err) best = { err, t, cr, top: cellTop };
        }
        cell = best.t;
        col = best.cr;
        top = best.top;
      } else {
        // Stage-agnostic peripheral: dark -> role 1, mid -> role 2, bright/vivid -> role 3 (colour RAM 0..7).
        cell = [];
        const bright = new Map();
        for (let y = 0; y < 8; y++) {
          const row = [];
          for (let x = 0; x < 4; x++) {
            const fx = c * 4 + x - xOff;
            const fy = r * 8 + y - yOff;
            const p = fx >= 0 && fx < fw && fy >= 0 && fy < h ? grid[fy][fx] : null;
            if (!p) { row.push(0); continue; }
            if (y < top) top = y;
            const l = 0.3 * p[0] + 0.59 * p[1] + 0.11 * p[2];
            const sat = rgbSat(p);
            if (l < 30) row.push(0);
            else if (sat > 55 || l >= 155) {
              row.push(3);
              const cr = [0, 1, 2, 3, 4, 5, 6, 7][nearestC64Rgb(p, [0, 1, 2, 3, 4, 5, 6, 7])];
              bright.set(cr, (bright.get(cr) ?? 0) + (sat > 55 ? 3 : 1));
            } else if (l < 95) row.push(1);
            else row.push(2);
          }
          cell.push(row);
        }
        col = K.WHITE;
        if (bright.size) col = [...bright.entries()].sort((a, b) => b[1] - a[1])[0][0];
      }

      const empty = cell.every((row) => row.every((v) => v === 0));
      if (empty) {
        map.push(-1);
        cram.push(col);
      } else {
        const sig = cell.flat().join('');
        if (!key.has(sig)) {
          key.set(sig, rawChars.length);
          rawChars.push({ t: cell, top });
        }
        map.push(key.get(sig));
        cram.push(col);
      }
    }
  }

  // Merge closest tiles when unique count exceeds maxChars (keeps PROP_POOL <= 31 and ROM lean).
  const merged = rawChars.map((_, i) => i);
  const active = rawChars.map((_, i) => i);
  const tileDiff = (a, b) => {
    let d = 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 4; x++) if (rawChars[a].t[y][x] !== rawChars[b].t[y][x]) d++;
    return d;
  };
  while (active.length > maxChars && active.length > 1) {
    let bi = 0, bj = 1, bd = Infinity;
    for (let i = 0; i < active.length; i++) for (let j = i + 1; j < active.length; j++) {
      const d = tileDiff(active[i], active[j]);
      if (d < bd) { bd = d; bi = i; bj = j; }
    }
    const keep = active[bi], drop = active[bj];
    for (let k = 0; k < merged.length; k++) if (merged[k] === drop) merged[k] = keep;
    active.splice(bj, 1);
  }
  const idxMap = new Map(active.map((orig, i) => [orig, i]));
  const chars = active.map((orig) => rawChars[orig]);
  const outMap = map.map((m) => (m < 0 ? 0x20 : PROP_POOL + idxMap.get(merged[m])));
  return { kind, stageIdx, cols, rows, chars, map: outMap, cram, uniqueBefore: rawChars.length };
}

const PROPS = art.PROP_KINDS.map((k) => convertHardware(k, { maxChars: HW_STAGE[k] !== undefined ? 22 : 16, bottomAlign: true }));
const INTROS = stg.STAGES.map((S, i) => ({
  index: i,
  ...convertHardware(S.cpuSprite, { maxChars: 16, bottomAlign: false }),
}));

// ---------------------------------------------------------------------------
// Bosses: multicolour characters in the arena, with 4 animated centipede leg frames
// ---------------------------------------------------------------------------
function convertBoss(index) {
  const S = stg.STAGES[index];
  const b = art.boss(S.seed, S.look, S.kind);
  const bodies = b.body.map(fat); // 4 fat-pixel animation frames
  const body0 = bodies[0];
  const cols = Math.ceil(body0.w / 4);
  const rows = Math.ceil(body0.h / 8);
  const xOff = Math.floor((cols * 4 - body0.w) / 2);
  const yOff = Math.floor((rows * 8 - body0.h) / 2);
  const sky = LOOKS[index].sky;
  const pix = (bm, fx, fy) => {
    const x = fx - xOff;
    const y = fy - yOff;
    if (x < 0 || y < 0 || x >= bm.w || y >= bm.h) return -1;
    const p = bm.get(x, y);
    if (p === art.CLEAR) return -1;
    return WEB2C64.get(p);
  };
  // Try every pair for $D022/$D023 on frame 0; each cell picks one colour RAM across all frames.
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
              const p = pix(body0, c * 4 + x, r * 8 + y);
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
  const rawChars = []; // { frames: [t0, t1, t2, t3], anim: bool }
  const key = new Map();
  const map = [];
  const cram = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      let cellBest = null;
      for (let cr = 0; cr < 8; cr++) {
        const set = [sky, d2, d3, cr];
        let e = 0;
        const frames = bodies.map((bm) => {
          const t = [];
          for (let y = 0; y < 8; y++) {
            const row = [];
            for (let x = 0; x < 4; x++) {
              const p = pix(bm, c * 4 + x, r * 8 + y);
              if (p < 0) { row.push(0); continue; }
              const n = nearest(p, set);
              e += dist(p, set[n]);
              row.push(n);
            }
            t.push(row);
          }
          return t;
        });
        if (!cellBest || e < cellBest.e) cellBest = { e, frames, cr };
      }
      const empty = cellBest.frames.every((t) => t.every((row) => row.every((v) => v === 0)));
      if (empty) {
        map.push(-1);
        cram.push(0);
        continue;
      }
      const sigs = cellBest.frames.map((t) => t.flat().join(''));
      const anim = sigs.some((s) => s !== sigs[0]);
      const sig = sigs.join('|');
      if (!key.has(sig)) {
        key.set(sig, rawChars.length);
        rawChars.push({ frames: cellBest.frames, anim });
      }
      map.push(key.get(sig));
      cram.push(cellBest.cr);
    }
  }
  // Order animated leg tiles FIRST so runtime charset animation is one contiguous copy.
  const animIds = [];
  const staticIds = [];
  rawChars.forEach((ch, i) => (ch.anim ? animIds : staticIds).push(i));
  const LIMIT = 0x100 - BOSS_FIRST;
  // Merge closest static tiles if needed; animated tiles stay crisp.
  const merged = rawChars.map((_, i) => i);
  const diff0 = (a, b) => {
    let d = 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 4; x++) if (rawChars[a].frames[0][y][x] !== rawChars[b].frames[0][y][x]) d++;
    return d;
  };
  while (animIds.length + staticIds.length > LIMIT && staticIds.length > 1) {
    let bi = 0, bj = 1, bd = Infinity;
    for (let i = 0; i < staticIds.length; i++) for (let j = i + 1; j < staticIds.length; j++) {
      const d = diff0(staticIds[i], staticIds[j]);
      if (d < bd) { bd = d; bi = i; bj = j; }
    }
    const from = staticIds[bj];
    for (let k = 0; k < merged.length; k++) if (merged[k] === from) merged[k] = staticIds[bi];
    staticIds.splice(bj, 1);
  }
  const ordered = [...animIds, ...staticIds];
  if (animIds.length > 31) throw new Error(`boss ${S.kind}: ${animIds.length} animated leg tiles (max 31)`);
  const finalIndex = new Map(ordered.map((c, i) => [c, i]));
  const outChars = ordered.map((c) => rawChars[c].frames[0]);
  const animFrames = [0, 1, 2, 3].map((f) => animIds.map((c) => rawChars[c].frames[f]));
  const solid = ordered.map((c) => {
    let lo = 8, hi = 0;
    for (const t of rawChars[c].frames) {
      t.forEach((row, y) => { if (row.some((v) => v)) { lo = Math.min(lo, y); hi = Math.max(hi, y); } });
    }
    return [lo, hi];
  });
  const outMap = map.map((m) => (m < 0 ? 0x20 : BOSS_FIRST + finalIndex.get(merged[m])));
  const at = (x, y) => ({ x: Math.round(x + 2 * xOff), y: Math.round(y + yOff) });
  return {
    index, kind: S.kind, name: S.boss, cols, rows, d2, d3,
    chars: outChars, animCount: animIds.length, animFrames, solid,
    map: outMap, cram,
    core: at(b.coreAt.x, b.coreAt.y), coreSize: { w: b.core[0].w, h: b.core[0].h },
    guns: b.guns.map((g) => at(g.x, g.y)),
    uniqueBefore: rawChars.length,
  };
}
const BOSSES = [0, 1, 2, 3, 4].map(convertBoss);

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

// Sprite data ($2800-$3BFF): 52 sprites leave ~1.7 KB free before SCREEN_B ($3C00), which
// holds the first batch of retro-computer props so Part 2 ($4000-$9FFF) stays roomy.
const spriteLines = ['; ---- sprites ($2800)', '        ORG $2800', 'sprite_data:'];
for (const s of sprites) {
  spriteLines.push(`; ${s.name}`);
  spriteLines.push(...byteLines(s.bytes.slice(0, 63), 21));
  spriteLines.push('        BYTE 0');
}

const propBlocks = PROPS.map((p, i) => {
  const bytes = [];
  for (const ch of p.chars) for (let y = 0; y < 8; y++) bytes.push(ch.t[y].reduce((v, r) => (v << 2) | r, 0));
  const lines = [
    `prop${i}_chars:   ; ${p.kind}: ${p.chars.length}/${p.uniqueBefore} chars, ${p.cols}x${p.rows}`,
    ...byteLines(bytes),
    `prop${i}_map:`,
    ...byteLines(p.map, p.cols),
    `prop${i}_cram:`,
    ...byteLines(p.cram.map((c) => c | 8), p.cols),
    `prop${i}_tops:`,
    ...byteLines(p.chars.map((c) => c.top)),
  ];
  const size = bytes.length + p.map.length + p.cram.length + p.chars.length;
  return { key: `prop${i}`, lines, size };
});

// Stage-opening accurate CPU specimens + centered 3-line blurbs (row, col, colour, codes, 0 ... $FF).
const introBlocks = INTROS.map((p, i) => {
  const S = stg.STAGES[i];
  const bytes = [];
  for (const ch of p.chars) for (let y = 0; y < 8; y++) bytes.push(ch.t[y].reduce((v, r) => (v << 2) | r, 0));
  const textBytes = [];
  const textLines = [
    [12, K.YELLOW, S.introTitle],
    [13, K.CYAN, S.introLines[0]],
    [14, K.CYAN, S.introLines[1]],
  ];
  for (const [row, colr, str] of textLines) {
    const up = str.toUpperCase();
    const col = Math.max(1, Math.floor((38 - up.length) / 2));
    textBytes.push(row, col, colr);
    for (const ch of up) {
      const sc = screenCode(ch);
      if (sc === undefined) throw new Error(`No C64 screen code for '${ch}' in stage ${i} intro '${str}'`);
      textBytes.push(sc);
    }
    textBytes.push(0);
  }
  textBytes.push(0xff);
  const lines = [
    `intro${i}_chars:   ; ${p.kind}: ${p.chars.length}/${p.uniqueBefore} chars, ${p.cols}x${p.rows}`,
    ...byteLines(bytes),
    `intro${i}_map:`,
    ...byteLines(p.map, p.cols),
    `intro${i}_cram:`,
    ...byteLines(p.cram.map((c) => c | 8), p.cols),
    `intro${i}_text:   ; ${S.introTitle}`,
    ...byteLines(textBytes),
  ];
  const size = bytes.length + p.map.length + p.cram.length + textBytes.length;
  return { key: `intro${i}`, lines, size };
});

// Pack prop & CPU-intro blocks cleanly (largest-first) across Sprite tail ($3500-$3BFF),
// Part 1 tail ($1D24-$1FFF), Part 3 tail ($C480-$CFFF), and Part 2 ($4000-$9FFF).
const allBlocks = [...propBlocks, ...introBlocks];
let spriteUsed = sprites.length * 64;
const spriteRoom = 0x3c00 - SPRITE_BASE;
let part1Used = 0;
const part1Room = 720;
let part3ExtraUsed = 0;
const part3ExtraRoom = 440;
const placed = new Map();
const part1Lines = ['; ---- packed hardware prop & CPU-intro data (Part 1 free space)'];
const part3ExtraLines = ['; ---- packed hardware prop & CPU-intro data (Part 3 free space)'];
spriteLines.push('; ---- retro computers & peripherals packed after sprites ($3500-$3BFF)');
for (const blk of [...allBlocks].sort((a, b) => b.size - a.size)) {
  if (spriteUsed + blk.size <= spriteRoom) {
    spriteLines.push(...blk.lines);
    spriteUsed += blk.size;
    placed.set(blk.key, 'sprites');
  } else if (part1Used + blk.size <= part1Room) {
    part1Lines.push(...blk.lines);
    part1Used += blk.size;
    placed.set(blk.key, 'part1');
  } else if (part3ExtraUsed + blk.size <= part3ExtraRoom) {
    part3ExtraLines.push(...blk.lines);
    part3ExtraUsed += blk.size;
    placed.set(blk.key, 'part3');
  } else {
    placed.set(blk.key, 'part2');
  }
}
spriteLines.push('sprites_end:');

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

data.push('; ---- remaining retro computers, peripherals & stage CPU intros');
for (const blk of allBlocks) {
  if (placed.get(blk.key) === 'part2') data.push(...blk.lines);
}
data.push('prop_cols:   BYTE ' + PROPS.map((p) => p.cols).join(','));
data.push('prop_rows:   BYTE ' + PROPS.map((p) => p.rows).join(','));
data.push('prop_nchars: BYTE ' + PROPS.map((p) => p.chars.length).join(','));
for (const part of ['chars', 'map', 'cram', 'tops']) {
  data.push(`prop_${part}_lo: BYTE ${PROPS.map((p, i) => `<prop${i}_${part}`).join(',')}`);
  data.push(`prop_${part}_hi: BYTE ${PROPS.map((p, i) => `>prop${i}_${part}`).join(',')}`);
}
data.push('intro_cols:   BYTE ' + INTROS.map((p) => p.cols).join(','));
data.push('intro_rows:   BYTE ' + INTROS.map((p) => p.rows).join(','));
data.push('intro_nchars: BYTE ' + INTROS.map((p) => p.chars.length).join(','));
for (const part of ['chars', 'map', 'cram', 'text']) {
  data.push(`intro_${part}_lo: BYTE ${INTROS.map((p, i) => `<intro${i}_${part}`).join(',')}`);
  data.push(`intro_${part}_hi: BYTE ${INTROS.map((p, i) => `>intro${i}_${part}`).join(',')}`);
}

data.push('; ---- the bosses: characters, map, colour RAM, colours and where their eye is');
BOSSES.forEach((b) => {
  const bytes = [];
  for (const t of b.chars) for (let y = 0; y < 8; y++) bytes.push(t[y].reduce((v, r) => (v << 2) | r, 0));
  data.push(`boss${b.index}_chars:   ; ${b.name}: ${b.chars.length} chars (${b.animCount} anim), ${b.cols}x${b.rows}`);
  data.push(...byteLines(bytes));
  data.push(`boss${b.index}_map:`, ...byteLines(b.map, b.cols));
  data.push(`boss${b.index}_cram:`, ...byteLines(b.cram.map((c) => c | 8), b.cols));
  data.push(`boss${b.index}_solid_lo:`, ...byteLines(b.solid.map((s) => s[0])));
  data.push(`boss${b.index}_solid_hi:`, ...byteLines(b.solid.map((s) => s[1])));
});
for (const part of ['chars', 'map', 'cram', 'solid_lo', 'solid_hi']) {
  data.push(`boss_${part}_lo: BYTE ${BOSSES.map((b) => `<boss${b.index}_${part}`).join(',')}`);
  data.push(`boss_${part}_hi: BYTE ${BOSSES.map((b) => `>boss${b.index}_${part}`).join(',')}`);
}
data.push('boss_nchars: BYTE ' + BOSSES.map((b) => b.chars.length).join(','));
data.push('; ---- dim backdrop assembly fragments around each boss: row, col, screen codes, 0 ... $FF');
stg.STAGES.forEach((S, i) => {
  const bytes = [];
  for (const item of S.asm ?? []) {
    bytes.push(item.row, item.col);
    for (const ch of item.text.toUpperCase()) {
      const sc = screenCode(ch);
      if (sc === undefined) throw new Error(`No C64 screen code for '${ch}' in stage ${i} asm '${item.text}'`);
      bytes.push(sc);
    }
    bytes.push(0);
  }
  bytes.push(0xff);
  data.push(`boss${i}_asm:   ; ${S.name} (${S.boss})`);
  data.push(...byteLines(bytes));
});
data.push('boss_asm_lo: BYTE ' + stg.STAGES.map((_, i) => `<boss${i}_asm`).join(','));
data.push('boss_asm_hi: BYTE ' + stg.STAGES.map((_, i) => `>boss${i}_asm`).join(','));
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

// Animated centipede leg frames (frames 1..3; frame 0 lives at the start of bossN_chars):
// bosses 0-3 fit in Part 2's free space, boss 4 + lookup tables live in gen_boss.asm (Part 3).
const bossAnimLines = ['; ---- centipede leg animation frames & tables (Part 3)'];
BOSSES.forEach((b) => {
  const target = b.index < 4 ? data : bossAnimLines;
  for (let f = 1; f < 4; f++) {
    const bytes = [];
    for (const t of b.animFrames[f]) for (let y = 0; y < 8; y++) bytes.push(t[y].reduce((v, r) => (v << 2) | r, 0));
    target.push(`boss${b.index}_anim${f}:   ; ${b.name} frame ${f} (${b.animCount} chars)`);
    target.push(...byteLines(bytes));
  }
});
bossAnimLines.push('boss_anim_bytes: BYTE ' + BOSSES.map((b) => b.animCount * 8).join(','));
const animLabels = BOSSES.flatMap((b) => [`boss${b.index}_chars`, `boss${b.index}_anim1`, `boss${b.index}_anim2`, `boss${b.index}_anim3`]);
bossAnimLines.push('boss_anim_lo: BYTE ' + animLabels.map((l) => `<${l}`).join(','));
bossAnimLines.push('boss_anim_hi: BYTE ' + animLabels.map((l) => `>${l}`).join(','));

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
data.push('stage_arena_lo:  BYTE ' + STAGES.map((s) => `<${s.arenaCol}`).join(','));
data.push('stage_arena_hi:  BYTE ' + STAGES.map((s) => `>${s.arenaCol}`).join(','));
data.push('; ---- each stage\'s colours: sky, rock dark, rock mid, rock light, flesh, armour, eye');
for (const f of ['sky', 'dark', 'mid', 'light', 'flesh', 'armour', 'eye']) data.push(`look_${f}: BYTE ${LOOKS.map((l) => l[f]).join(',')}`);

bossAnimLines.push(...part3ExtraLines);

writeFileSync(`${OUT}/gen_consts.asm`, consts.join('\n') + '\n');
writeFileSync(`${OUT}/gen_charset.asm`, charLines.join('\n') + '\n');
writeFileSync(`${OUT}/gen_sprites.asm`, spriteLines.join('\n') + '\n');
writeFileSync(`${OUT}/gen_part1.asm`, part1Lines.join('\n') + '\n');
writeFileSync(`${OUT}/gen_data.asm`, data.join('\n') + '\n');
writeFileSync(`${OUT}/gen_boss.asm`, bossAnimLines.join('\n') + '\n');

// ---------------------------------------------------------------------------
// Report and previews
// ---------------------------------------------------------------------------
const countIn = (bank) => [...placed.values()].filter((v) => v === bank).length;
console.log(`sprites ${sprites.length}/80 (hw blocks: sprites=${countIn('sprites')} [${spriteUsed}/${spriteRoom}B], part1=${countIn('part1')} [${part1Used}B], part2=${countIn('part2')}, part3=${countIn('part3')} [${part3ExtraUsed}B]), terrain codes $80-${hex(TERRAIN_END - 1)}`);
for (const p of PROPS) console.log(`prop ${p.kind}: ${p.cols}x${p.rows}, ${p.chars.length}/${p.uniqueBefore} chars`);
for (const p of INTROS) console.log(`intro ${p.kind}: ${p.cols}x${p.rows}, ${p.chars.length}/${p.uniqueBefore} chars`);
for (const b of BOSSES) console.log(`boss ${b.index} ${b.kind}: ${b.cols}x${b.rows}, ${b.uniqueBefore} -> ${b.chars.length} chars (${b.animCount} anim), d022 ${b.d2} d023 ${b.d3}, core`, b.core, 'guns', b.guns);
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
    const mc = code >= 0x80 || code === 0x6f;
    const colour = code >= 0x70 && code <= 0x7f ? K.BLUE : mc ? 8 | look.light : 1;
    drawChar(sh, code, 2 + (code % 16) * 9, 2 + Math.floor(code / 16) * 9, colour);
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

  const allPreview = [...INTROS, ...PROPS];
  const psh = new Sheet(allPreview.length * 72, 64, 0x181822);
  allPreview.forEach((p, pi) => {
    const lk = LOOKS[p.stageIdx ?? 0];
    const cs = charset.slice();
    p.chars.forEach((ch, i) => ch.t.forEach((row, y) => { cs[(PROP_POOL + i) * 8 + y] = row.reduce((v, r) => (v << 2) | r, 0); }));
    for (let r = 0; r < p.rows; r++) for (let c = 0; c < p.cols; c++) {
      const m = p.map[r * p.cols + c];
      drawChar(psh, m, pi * 72 + 4 + c * 8, 64 - p.rows * 8 + r * 8, p.cram[r * p.cols + c] | 8, lk.dark, lk.mid, lk.sky, cs);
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
