// Builds Rat72: the hand-written parts (rat72_*.asm), the converter's data (gen/), computed
// tables and the music, in address order, into one source; assembles it with 64ready's assembler
// and, if it assembles, writes it to web/static/games/rat72.asm (or to the file given).
//   node tools/rat72/build.mjs [--convert] [out.asm]
//   --convert  draws gen/ afresh from the web game first (see convert.mjs)
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';

const DIR = new URL('.', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const SITE = `${DIR}../../`;
const OUT = process.argv.slice(2).find((a) => !a.startsWith('--')) ?? `${SITE}web/static/games/rat72.asm`;
const EMU = `${SITE}web/static/js/emulator/`;
const { Assembler } = await import(pathToFileURL(EMU + 'assembler.js'));

if (!existsSync(`${DIR}gen/gen_data.asm`) || process.argv.includes('--convert')) {
  const py = existsSync(`${SITE}.venv/Scripts/python.exe`) ? `${SITE}.venv/Scripts/python.exe` : 'python';
  execFileSync(py, [`${DIR}convert.py`, `${DIR}gen`], { stdio: 'inherit' });
}
const consts = readFileSync(`${DIR}gen/gen_consts.asm`, 'utf8');
const P = Object.fromEntries([...consts.matchAll(/^(\w+)\s*=\s*\$([0-9A-F]+)/gm)].map((m) => [m[1], parseInt(m[2], 16)]));

// ---- computed tables
const hex = (v) => '$' + (v & 255).toString(16).toUpperCase().padStart(2, '0');
const rows = (name, values, per = 16) => {
  const out = [`${name}:`];
  for (let i = 0; i < values.length; i += per) out.push(`        BYTE ${values.slice(i, i + per).map(hex).join(',')}`);
  return out;
};
const T = ['; ---- computed tables (build.mjs)'];
T.push(...rows('sin_tab', Array.from({ length: 256 }, (_, i) => Math.round(127 * Math.sin((i / 256) * 2 * Math.PI)))));
T.push(...rows('atan_tab', Array.from({ length: 33 }, (_, i) => Math.round((Math.atan(i / 32) * 128) / Math.PI))));
const D = Array.from({ length: 16 }, (_, i) => i);
T.push(...rows('bspeed_tab', D.map((i) => Math.round((1.25 + 0.14 * i) * 64))));
T.push(...rows('inv_rate', D.map((i) => Math.min(255, Math.round(256 / (1 + 0.22 * i))))));
T.push(...rows('reload120', D.map((i) => Math.round(120 / (1 + 0.22 * i)))));
T.push(...rows('reload80', D.map((i) => Math.round(80 / (1 + 0.22 * i)))));
T.push(...rows('chance_tab', D.map((i) => Math.min(255, Math.round(144 * (1 + 0.22 * i))))));
T.push(...rows('boss_hp_lo', D.map((i) => (110 + 45 * i) & 255)));
T.push(...rows('boss_hp_hi', D.map((i) => (110 + 45 * i) >> 8)));
T.push(...rows('ring_step', Array.from({ length: 17 }, (_, n) => (n ? Math.round(256 / n) & 255 : 0))));
const C = Array.from({ length: 71 }, (_, c) => c / 70);
T.push(...rows('beam_h_of', C.map((c) => Math.round(4 + 12 * c))));
T.push(...rows('beam_dmg_of', C.map((c) => Math.round(3 + 14 * c))));
T.push(...rows('gauge_lit', C.map((c) => Math.floor(c * 16 + 1e-6))));
T.push(...rows('nose_of', C.map((c, i) => (i < 4 ? P.P_SHIP_R : i < 35 ? P.P_SHIP_C2 : i < 53 ? P.P_SHIP_C3 : P.P_SHIP_C4))));
T.push(...rows('beam_ptr_of', Array.from({ length: 17 }, (_, h) => (h <= 5 ? P.P_BEAM4 : h <= 9 ? P.P_BEAM8 : h <= 13 ? P.P_BEAM12 : P.P_BEAM16))));
const ALPHA = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.!? ';
const sc = (ch) => (ch >= 'A' && ch <= 'Z' ? ch.charCodeAt(0) - 64 : ch.charCodeAt(0));
const next = new Array(64).fill(1);
const prev = new Array(64).fill(1);
[...ALPHA].forEach((ch, i) => {
  next[sc(ch)] = sc(ALPHA[(i + 1) % ALPHA.length]);
  prev[sc(ch)] = sc(ALPHA[(i - 1 + ALPHA.length) % ALPHA.length]);
});
T.push(...rows('alpha_next', next), ...rows('alpha_prev', prev));
writeFileSync(`${DIR}gen/gen_tables.asm`, T.join('\n') + '\n');

// ---- the multiplexer's eight setters, one for each hardware sprite: Y = the sprite (VS_ index)
const M = ["; ---- the multiplexer's setters, one for each hardware sprite (build.mjs)"];
M.push(`ss_lo:  BYTE ${[...Array(8).keys()].map((s) => `<(ss_${s}-1)`).join(',')}`);
M.push(`ss_hi:  BYTE ${[...Array(8).keys()].map((s) => `>(ss_${s}-1)`).join(',')}`);
const h2 = (v) => '$' + v.toString(16).toUpperCase();
for (let s = 0; s < 8; s++) {
  M.push(
    `ss_${s}:`,
    '        LDA vs_x,Y',
    `        STA VIC+${h2(2 * s)}`,
    '        LDA vs_y,Y',
    `        STA VIC+${h2(2 * s + 1)}`,
    '        LDA vs_ptr,Y',
    `        STA SCREEN_A+${h2(0x3f8 + s)}`,
    `        STA SCREEN_B+${h2(0x3f8 + s)}`,
    '        LDA vs_col,Y',
    `        STA VIC+${h2(0x27 + s)}`,
    '        LDA vs_xhi,Y',
    `        BEQ ss_${s}_lo`,
    '        LDA VIC+$10',
    `        ORA #${h2(1 << s)}`,
    `        BNE ss_${s}_hi`,
    `ss_${s}_lo:`,
    '        LDA VIC+$10',
    `        AND #${h2(255 - (1 << s))}`,
    `ss_${s}_hi:`,
    '        STA VIC+$10',
    '        LDA vs_flags,Y',
    `        CMP hw_attr+${s}`,
    `        BNE ss_${s}_attr`,
    '        RTS',
    `ss_${s}_attr:`,
    `        LDY #${s}`,
    '        JMP ss_attr',
  );
}
writeFileSync(`${DIR}gen/gen_mux.asm`, [
  ...M,
  '; The first eight entries of the display list, from X up to it_end, at the top of the',
  '; screen: entry n is hardware sprite n, batching all eight X bit-8 flags into one $D010 write.',
  'set_eight:',
  '        LDA #0',
  '        STA se_msb',
  ...[...Array(8).keys()].flatMap((s) => [
    '        CPX it_end',
    `        BNE se_${s}_go`,
    '        JMP se_done',
    `se_${s}_go:`,
    '        LDY dl_idx,X',
    '        LDA vs_x,Y',
    `        STA VIC+${h2(2 * s)}`,
    '        LDA vs_y,Y',
    `        STA VIC+${h2(2 * s + 1)}`,
    '        LDA vs_ptr,Y',
    `        STA SCREEN_A+${h2(0x3f8 + s)}`,
    `        STA SCREEN_B+${h2(0x3f8 + s)}`,
    '        LDA vs_col,Y',
    `        STA VIC+${h2(0x27 + s)}`,
    '        LDA vs_xhi,Y',
    `        BEQ se_${s}_lo`,
    '        LDA se_msb',
    `        ORA #${h2(1 << s)}`,
    '        STA se_msb',
    `se_${s}_lo:`,
    '        LDA vs_flags,Y',
    `        CMP hw_attr+${s}`,
    `        BEQ se_${s}_ok`,
    `        LDY #${s}`,
    '        JSR ss_attr',
    `se_${s}_ok:`,
    '        INX',
  ]),
  'se_done:',
  '        LDA se_msb',
  '        STA VIC+$10',
  '        RTS',
].join('\n') + '\n');

// ---- the parts, in address order
const part = (name) => ({ name, text: readFileSync(`${DIR}${name}`, 'utf8').replace(/\r\n/g, '\n') });
const gen = (name) => ({ name: `gen/${name}`, text: readFileSync(`${DIR}gen/${name}`, 'utf8').replace(/\r\n/g, '\n') });
const raw = (name, text) => ({ name, text });
const parts = [
  part('rat72_head.asm'),
  gen('gen_consts.asm'),
  part('rat72_engine.asm'),
  gen('gen_mux.asm'),
  part('rat72_game.asm'),
  part('rat72_util.asm'),
  gen('gen_part1.asm'),
  raw('(end of part 1)', 'code1_end:\n'),
  gen('gen_charset.asm'),
  gen('gen_sprites.asm'),
  raw('(part 2)', '; ---- more of the program, and its data\n        ORG $4000\ncode2:\n'),
  part('rat72_ship.asm'),
  part('rat72_enemies.asm'),
  part('rat72_text.asm'),
  part('rat72_data.asm'),
  gen('gen_tables.asm'),
  gen('gen_data.asm'),
  raw('(end of part 2)', 'code2_end:\n'),
  raw('(music)', '; ---- the music: turbo-sid\'s player with the ZacWalk tunes and effects\n        ORG $A000\n' + readFileSync(`${DIR}music_a000.asm`, 'utf8').replace(/\r\n/g, '\n') + '\nmusic_end:\n'),
  raw('(part 3)', '; ---- the rest of the program, after the music\n        ORG $C480\ncode3:\n'),
  part('rat72_boss.asm'),
  gen('gen_boss.asm'),
  raw('(end of part 3)', 'code3_end:\n'),
];
let text = '';
const where = [];
let line = 1;
let mi = 0;
for (const p of parts) {
  let t = p.text.endsWith('\n') ? p.text : p.text + '\n';
  let shift = 0;
  const skipMod = p.name.startsWith('(') || p.name === 'rat72_head.asm' || p.name === 'gen/gen_consts.asm';
  if (!skipMod && !/^\s*ORG/m.test(t.split('\n').find((l) => /^\s*ORG|^\w+:/.test(l)) ?? '')) { t = `mod_${mi++}:\n` + t; shift = 1; }
  else if (!skipMod) t = t.replace(/(^\s*ORG[^\n]*\n)/m, `$1mod_${mi++}:\n`);
  p.mod = skipMod ? null : `MOD_${mi - 1}`;
  where.push({ name: p.name, from: line + shift, lines: t.split('\n').length - 1 });
  line += t.split('\n').length - 1;
  text += t;
}
const t0 = Date.now();
const res = new Assembler().assemble(text);
const ms = Date.now() - t0;
const locate = (n) => {
  const w = where.findLast((x) => x.from <= n);
  return `${w.name}:${n - w.from + 1}`;
};
if (!res.success) {
  console.log(`ASSEMBLY FAILED (${res.errors.length} errors, ${ms} ms)`);
  const S0 = res.symbols ?? {};
  if (S0.CODE1_END) console.log(`  (part 1 ends at $${S0.CODE1_END.toString(16)}, part 2 at $${(S0.CODE2_END ?? 0).toString(16)})`);
  const mods = parts.filter((p) => p.mod && S0[p.mod] !== undefined).map((p) => [p.name, S0[p.mod]]);
  for (let i = 0; i < mods.length; i++) {
    const end = i + 1 < mods.length ? mods[i + 1][1] : null;
    console.log(`  ${mods[i][0].padEnd(20)} $${mods[i][1].toString(16)}${end && end > mods[i][1] ? ` ${end - mods[i][1]} bytes` : ''}`);
  }
  const seen = new Set();
  for (const e of res.errors) {
    const key = e.message;
    if (seen.has(key) && seen.size > 60) continue;
    seen.add(key);
    console.log(`  ${locate(e.lineNum)}: ${e.message}`);
  }
  process.exit(1);
}
const S = res.symbols;
const h4 = (v) => '$' + v.toString(16).toUpperCase().padStart(4, '0');
console.log(`assembled ${res.bytes.length} bytes ${h4(res.startAddress)}-${h4(res.startAddress + res.bytes.length - 1)} in ${ms} ms, ${line - 1} lines, ${(text.length / 1024).toFixed(0)} KB`);
console.log(`part 1 ${h4(0x810)}-${h4(S.CODE1_END - 1)} (${S.CODE1_END - 0x810} bytes, ${0x2000 - S.CODE1_END} free)`);
console.log(`sprite ${h4(0x2800)}-${h4(S.SPRITES_END - 1)} (${S.SPRITES_END - 0x2800} bytes, ${0x3c00 - S.SPRITES_END} free)`);
console.log(`part 2 ${h4(0x4000)}-${h4(S.CODE2_END - 1)} (${S.CODE2_END - 0x4000} bytes, ${0xa000 - S.CODE2_END} free)`);
console.log(`music  ${h4(0xa000)}-${h4(S.MUSIC_END - 1)} (${S.MUSIC_END - 0xa000} bytes, ${0xc480 - S.MUSIC_END} free)`);
console.log(`part 3 ${h4(0xc480)}-${h4(S.CODE3_END - 1)} (${S.CODE3_END - 0xc480} bytes, ${0xd000 - S.CODE3_END} free)`);
const overlaps = [
  [S.CODE1_END > 0x2000, 'part 1 runs into the characters'],
  [S.SPRITES_END > 0x3c00, 'sprites/props run into screen B'],
  [S.CODE2_END > 0xa000, 'part 2 runs into the music'],
  [S.MUSIC_END > 0xc480, 'music runs into part 3'],
  [S.CODE3_END > 0xd000, 'part 3 runs into the I/O'],
].filter(([bad]) => bad);
for (const [, what] of overlaps) console.log(`!! ${what}`);
if (overlaps.length) process.exit(1);
writeFileSync(OUT, text);
writeFileSync(`${DIR}rat72.sym.json`, JSON.stringify(S));
console.log(`written to ${OUT}`);
