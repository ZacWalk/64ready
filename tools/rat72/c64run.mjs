// Headless runner for 64ready games: assemble with the site's assembler, boot the site's C64
// emulator as tests/test_games.py does, play a joystick script, save screenshots, report.
// Usage: node c64run.mjs <file.asm> [script.json] [outdir]
// The script (JSON), every field optional:
//   frames N; inputs [[n, {up,down,left,right,fire}]]; sid "8580"; audio (writes audio.f32)
//   perUpdate: inputs, auto, poke and cprof count game updates (main loop passes), not frames,
//     so the game plays the same however long its updates take; updates N stops after N
//   auto {from, y, x, beam}: an autopilot that holds a line and fires; autoTo n stops it
//   onState {state: [[d, joystick]]}: moves d updates after entering a state (needs perUpdate)
//   poke [[addr, value]] (each frame or update after pokeFrom); pokeOnce; writeAt [[frame, addr, v]]
//   shots [frame]; shotIf {addr, n, min, gap, max}: when min of n bytes from addr are non-zero;
//   shotOnChange [addr] (shotDelay frames after any of them changes)
//   probe [addr] with probeEvery (frames) or probeUpd (updates); dump (the screen as text);
//   dumpColours [row]; dumpBullets; enemies N; dlist N (display lists); watch [addr];
//   trapWrite [lo, hi] (trapMax)
//   cprof [from, to]: cycles per routine (cprofFine: per label; cprofTop N), frames per update and
//   a histogram of update lengths; slow C also profiles the updates over C cycles; calls [name]
//   times each call (callArg: an address shown with it); symbols: the .sym.json (built by build.mjs)
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { pathToFileURL } from 'node:url';

const HERE = new URL('.', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const EMU = `${HERE}../../web/static/js/emulator/`;
const SYMBOLS = `${HERE}rat72.sym.json`;
const { C64Machine } = await import(pathToFileURL(EMU + 'machine.js'));
const { Assembler } = await import(pathToFileURL(EMU + 'assembler.js'));
const { ChipModel } = await import(pathToFileURL(EMU + 'sid.js'));
const { FRAME_BUFFER_WIDTH: W, FRAME_BUFFER_HEIGHT: H } = await import(pathToFileURL(EMU + 'vic-ii.js'));

const [, , asmPath, scriptPath, outDir = '.'] = process.argv;
const script = scriptPath ? JSON.parse(readFileSync(scriptPath, 'utf8')) : { frames: 300, shots: [299] };
mkdirSync(outDir, { recursive: true });

const crcTable = new Uint32Array(256).map((_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
const crc32 = (buf) => {
  let c = 0xffffffff;
  for (const b of buf) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
};
function png(path, rgb, w, h) {
  const raw = Buffer.alloc((w * 3 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 3 + 1)] = 0;
    for (let x = 0; x < w; x++) {
      const v = rgb[y * w + x];
      const o = y * (w * 3 + 1) + 1 + x * 3;
      raw[o] = (v >> 16) & 255;
      raw[o + 1] = (v >> 8) & 255;
      raw[o + 2] = v & 255;
    }
  }
  const chunk = (type, data) => {
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(td));
    return Buffer.concat([len, td, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  writeFileSync(path, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

const source = readFileSync(asmPath, 'utf8');
const t0 = Date.now();
const result = new Assembler().assemble(source);
if (!result.success) {
  console.log('ASSEMBLY FAILED');
  for (const e of result.errors.slice(0, 30)) console.log(`  line ${e.lineNum}: ${e.message}`);
  process.exit(1);
}
const end = result.startAddress + result.bytes.length;
console.log(`assembled ${result.bytes.length} bytes $${result.startAddress.toString(16)}-$${(end - 1).toString(16)} in ${Date.now() - t0} ms`);

const machine = new C64Machine({ audioEnabled: !!script.audio, chipModel: script.sid === '8580' ? ChipModel.MOS8580 : ChipModel.MOS6581 });
const READY = [18, 5, 1, 4, 25, 46];
const atReady = () => {
  for (let a = 0x400; a < 0x7e8 - 6; a++) if (READY.every((c, i) => machine.peek(a + i) === c)) return true;
  return false;
};
for (let f = 0; f < 300 && !atReady(); f++) machine.runFrame();
const cpu = machine.cpu;
const inRom = (pc) => (pc >= 0xa000 && pc < 0xc000) || pc >= 0xe000;
for (let n = 20000; cpu.P & 4 && inRom(cpu.PC) && n > 0; n--) cpu.step();
cpu.P &= ~(4 | 8);
machine.loadCode(result.bytes, result.startAddress);
cpu.PC = result.startAddress;

if (script.trapWrite) { const [lo, hi] = script.trapWrite; const w = machine.write.bind(machine); let n = 0; machine.write = (a, v) => { if (a >= lo && a <= hi && n < (script.trapMax ?? 40)) { n++; console.log(`write $${a.toString(16)}=${v.toString(16)} pc $${cpu.PC.toString(16)} frame? sp ${cpu.SP.toString(16)}`); } return w(a, v); }; }
const inputs = new Map((script.inputs || []).map(([f, s]) => [f, s]));
const shots = new Set(script.shots || []);
const probes = script.probe || [];
const audio = script.audio ? [] : null;
const t1 = Date.now();
// cycle profile: charge every instruction's cycles to the label before it; count main loop passes
let cprofOn = false, loops = 0, cycTotal = 0;
const cyc = new Map();
// perUpdate: inputs, the autopilot and pokes keyed by game update (main loop passes), not by
// frame, so the game plays the same however long its updates take; cprof's window too.
let upd = 0, stopNow = false, cpFrames = 0;
const perUpdate = !!script.perUpdate;
const applyInputs = (n) => {
  if (script.poke && n > (script.pokeFrom ?? 0)) for (const [a, v] of script.poke) machine.ram[a] = v;
  if (script.auto && n >= script.auto.from && !(script.autoTo && n >= script.autoTo)) { const py = machine.peek(0x77); const a = script.auto; const fire = (n % (a.beam ?? 120)) < (a.beam ?? 120) - 8; machine.setJoystick(2, { fire, up: py > a.y + 1, down: py < a.y - 1, right: machine.peek(0x75) < (a.x ?? 60), left: machine.peek(0x75) > (a.x ?? 60) + 2 }); }
  if (inputs.has(n)) machine.setJoystick(2, inputs.get(n));
  if (script.autoTo && n === script.autoTo) machine.setJoystick(2, {});
  if (script.onState) { const st = machine.peek(0x2e); if (st !== globalThis.osState) { globalThis.osState = st; globalThis.osFrom = n; } const seq = script.onState[st]; if (seq) for (const [d, j] of seq) if (n - globalThis.osFrom === d) machine.setJoystick(2, j); }
};
if (script.cprof || perUpdate) {
  const sym = JSON.parse(readFileSync(script.symbols ?? SYMBOLS, 'utf8'));
  const mainLoop = sym.MAIN_LOOP;
  const step = cpu.step.bind(cpu);
  const waitFrame = sym.WAIT_FRAME;
  let tStart = -1;
  const slowAt = script.slow ?? 1e9;
  const cur = new Map();
  globalThis.slow = new Map();
  // inclusive time per call: a shadow stack of JSRs
  const shadow = [];
  const calls = (globalThis.calls = new Map());
  const timeOf = new Set((script.calls ?? []).map((n) => sym[n.toUpperCase()]));
  globalThis.nameOf = new Map(Object.entries(sym).map(([k, v]) => [v, k]));
  const cnt = (base, n) => { let c = 0; for (let i = 0; i < n; i++) if (machine.ram[base + i]) c++; return c; };
  cpu.step = () => {
    const pc = cpu.PC;
    // a pass of the main loop: its JMP back (not an interrupt's RTI landing there)
    const passed = pc === mainLoop && globalThis.lastOp === 0x4C;
    if (passed) {
      upd++;
      if (script.probeUpd && upd % script.probeUpd === 0) console.log(`u${upd}: ` + (script.probe || []).map((a) => `${a.toString(16)}=${machine.peek(a)}`).join(' '));
      if (perUpdate) {
        applyInputs(upd);
        if (script.cprof) cprofOn = upd >= script.cprof[0] && upd < script.cprof[1];
        if (script.updates && upd >= script.updates) stopNow = true;
      }
    }
    if (cprofOn) {
      if (passed) loops++;
      else if (pc === waitFrame && tStart >= 0) {
        const busy = cpu.cycles - tStart;
        (globalThis.busy ??= []).push(busy); { const ph = machine.ram[0x31] & 15; const m = (globalThis.byPhase ??= {}); const e = (m[ph] ??= { n: 0, sum: 0, over: 0 }); e.n++; e.sum += busy; if (busy > 19656) e.over++; }
        tStart = -1;
        if (busy > slowAt) {
          globalThis.slowN = (globalThis.slowN ?? 0) + 1;
          for (const [k, v] of cur) globalThis.slow.set(k, (globalThis.slow.get(k) ?? 0) + v);
          (globalThis.slowK ??= []).push(`e${cnt(sym.E_KIND, 24)} s${cnt(sym.S_KIND, sym.MAX_SHOTS ?? 16)} b${cnt(sym.BL_KIND, 32)} x${cnt(sym.X_T, 12)} spr${machine.ram[sym.NEW_DL_COUNT]} obj${machine.ram[sym.OBJ_N]}`);
        } else (globalThis.fastK ??= []).push(`e${cnt(sym.E_KIND, 24)} s${cnt(sym.S_KIND, sym.MAX_SHOTS ?? 16)} b${cnt(sym.BL_KIND, 32)}`);
        cur.clear();
      }
      if (pc === sym.SCREEN_WORK) { tStart = cpu.cycles; cur.clear(); }
      if (timeOf.size) {
        const op = machine.ram[pc];
        if (op === 0x20) shadow.push([machine.ram[pc + 1] | (machine.ram[pc + 2] << 8), cpu.cycles, script.callArg ? machine.ram[script.callArg] : 0]);
        else if (op === 0x60 && shadow.length) {
          const [t, c0, arg] = shadow.pop();
          if (timeOf.has(t)) { const e = calls.get(t) ?? { n: 0, sum: 0, max: 0, args: 0 }; const d = cpu.cycles - c0; e.n++; e.sum += d; e.max = Math.max(e.max, d); e.args += arg; calls.set(t, e); }
        }
      }
    }
    globalThis.lastOp = machine.ram[pc];
    const c = step();
    if (cprofOn) { cyc.set(pc, (cyc.get(pc) ?? 0) + c); cycTotal += c; if (tStart >= 0) cur.set(pc, (cur.get(pc) ?? 0) + c); }
    return c;
  };
}
let state = {};
if (script.pokeOnce) for (const [a, v] of script.pokeOnce) machine.write(a, v);
for (let f = 0; f < script.frames; f++) {
  if (stopNow) break;
  if (script.writeAt) for (const [wf, a, v] of script.writeAt) if (wf === f) machine.write(a, v);
  if (!perUpdate) {
    applyInputs(f);
    if (script.cprof) cprofOn = f >= script.cprof[0] && f < script.cprof[1];
  }
  if (audio) {
    const buf = new Float32Array(2048);
    machine.runFrame(buf);
    audio.push(buf.slice(0, machine.audioSamplesGenerated ?? buf.length));
  } else machine.runFrame();
  if (cprofOn) cpFrames++;
  if (cpu.halted) {
    console.log(`HALTED at frame ${f}, PC $${cpu.PC.toString(16)}`);
    break;
  }
  if (probes.length && script.probeEvery && f % script.probeEvery === 0) {
    console.log(`f${f}: ` + probes.map((a) => `$${a.toString(16)}=${machine.peek(a)}`).join(' '));
  }
  if (script.enemies && f % script.enemies === 0) { const ks = []; for (let i = 0; i < 24; i++) { const k = machine.peek(0xE000 + i); if (k) ks.push(`#${i}:k${k} x${machine.peek(0xE018 + i)} y${machine.peek(0xE048 + i)} hp${machine.peek(0xE0D8 + i)}`); } console.log(`f${f} scroll ${machine.peek(0x31) + 256 * machine.peek(0x32)} ` + ks.join(' ')); }
  if (script.dlist && f % script.dlist === 0) { const b = machine.peek(0x1e), n = machine.peek(0x1f), nb = machine.peek(0x3c), nn = machine.peek(0x3d); const ent = (base, cnt) => Array.from({ length: cnt }, (_, i) => { const v = machine.peek(0xECC0 + base + i); return `[v${v} y${machine.peek(0xEB80 + v)} x${machine.peek(0xEB40 + v)} p${machine.peek(0xEB00 + v).toString(16)} s${(base + i) & 7} w${machine.peek(0xED40 + base + i)} l${machine.peek(0xED00 + base + i)}]`; }).join(''); console.log(`f${f} cur b${b} n${n} ${ent(b, n)} new b${nb} n${nn} ${ent(nb, nn)}`); }
  if (script.watch) { const v = script.watch.map((a) => machine.peek(a)); const k = v.join(','); if (k !== globalThis.lastWatch) { console.log(`f${f} watch ${v.map((x) => x.toString(16)).join(' ')}`); globalThis.lastWatch = k; } }
  if (script.profile && f >= script.profile[0] && f < script.profile[1]) { (globalThis.prof ??= new Map()).set(cpu.PC, (globalThis.prof.get(cpu.PC) ?? 0) + 1); }
  if (script.shotOnChange) { const k = script.shotOnChange.map((a) => machine.peek(a)).join(','); if (k !== globalThis.lastChange) { globalThis.lastChange = k; globalThis.pendShot = f + (script.shotDelay ?? 120); globalThis.pendKey = k; console.log(`f${f} u${upd} change ${k}`); } if (globalThis.pendShot === f) png(`${outDir}/c${String(f).padStart(6, '0')}_${globalThis.pendKey.replace(/,/g, '-')}.png`, machine.vic.frameBuffer, W, H); }
  if (shots.has(f)) png(`${outDir}/f${String(f).padStart(5, '0')}.png`, machine.vic.frameBuffer, W, H);
  if (script.shotIf) { const s = script.shotIf; let c = 0; for (let i = 0; i < s.n; i++) if (machine.ram[s.addr + i]) c++; if (c >= s.min && f - (globalThis.lastShotIf ?? -1e9) >= (s.gap ?? 300) && (globalThis.shotIfN ?? 0) < (s.max ?? 4)) { globalThis.lastShotIf = f; globalThis.shotIfN = (globalThis.shotIfN ?? 0) + 1; png(`${outDir}/if${String(f).padStart(5, '0')}.png`, machine.vic.frameBuffer, W, H); console.log(`shotIf at frame ${f}: ${c}`); } }
}
const vec = machine.peek(0x314) | (machine.peek(0x315) << 8);
console.log(`ran ${script.frames} frames in ${Date.now() - t1} ms; PC $${cpu.PC.toString(16)}; IRQ vector $${vec.toString(16)} (${vec >= result.startAddress && vec < end ? 'own' : 'NOT own'})`);
if (probes.length) console.log('probe: ' + probes.map((a) => `$${a.toString(16)}=${machine.peek(a)}`).join(' '));
if (script.dumpBullets) { const S = JSON.parse(readFileSync(SYMBOLS, 'utf8')); const n = machine.peek(S.BL_N); const out = []; for (let i = 0; i < 32; i++) out.push(`${i}:k${machine.peek(S.BL_KIND + i)} x${machine.peek(S.BL_X + i)} y${machine.peek(S.BL_Y + i)} v${(machine.peek(S.BL_VX + i) << 24 >> 24)}.${machine.peek(S.BL_VXF + i)},${(machine.peek(S.BL_VY + i) << 24 >> 24)}.${machine.peek(S.BL_VYF + i)}`); console.log(`bl_n ${n} ` + out.join(' | ')); }
if (script.dumpColours) { for (const r of script.dumpColours) { let line = ''; for (let c = 0; c < 40; c++) line += (machine.peek(0xD800 + r * 40 + c) & 15).toString(16); console.log(`colours row ${r}: ${line}`); } const S = JSON.parse(readFileSync(SYMBOLS, 'utf8')); console.log(`blink from ${machine.peek(S.BLINK_FROM)} to ${machine.peek(S.BLINK_TO)} card_n ${machine.peek(S.CARD_N)} obj_n ${machine.peek(S.OBJ_N)} band_top ${machine.peek(S.BAND_TOP)} band_rows ${machine.peek(S.BAND_ROWS)}`); }
if (script.dump) {
  const front = machine.peek(0x39) << 8;
  console.log('front', front.toString(16), 'obj_n', machine.peek(0x46), 'state', machine.peek(0x2e), 'state_t', machine.peek(0x2f));
  for (let r = 0; r < 25; r++) { let line = ''; for (let c = 0; c < 40; c++) { const v = machine.peek((r < 21 ? front : 0x400) + r * 40 + c); line += v === 0x20 ? '.' : v < 0x40 ? String.fromCharCode(v < 0x20 ? v + 64 : v) : v < 0x80 ? '~' : v < 0xc0 ? '#' : '%'; } console.log(String(r).padStart(2), line); }
}
if (script.profile && globalThis.prof) { const sym = JSON.parse(readFileSync(script.symbols ?? SYMBOLS, 'utf8')); const labels = Object.entries(sym).filter(([k]) => !/_J\d+$/.test(k)).sort((a, b) => a[1] - b[1]); const by = new Map(); for (const [pc, n] of globalThis.prof) { let name = '?'; for (const [k, v] of labels) { if (v <= pc) name = k; else break; } by.set(name, (by.get(name) ?? 0) + n); } console.log([...by].sort((a, b) => b[1] - a[1]).slice(0, 25).map(([k, n]) => `  ${k} ${n}`).join('\n')); }
if (script.cprof) {
  const sym = JSON.parse(readFileSync(script.symbols ?? SYMBOLS, 'utf8'));
  const labels = Object.entries(sym).filter(([k]) => !/_J\d+$/.test(k)).sort((a, b) => a[1] - b[1]);
  const routines = new Set([...source.matchAll(/\bJSR\s+([A-Za-z_][A-Za-z0-9_]*)/g)].map((m) => m[1].toUpperCase()));
  for (const k of Object.keys(sym)) if (/^(IRQ|MAIN_LOOP|NMI|MUSIC|SS_\d$|SS_ATTR$)/.test(k)) routines.add(k);
  const fn = script.cprofFine ? labels : labels.filter(([k]) => routines.has(k));
  const by = new Map();
  for (const [pc, n] of cyc) { let name = '?'; for (const [k, v] of fn) { if (v <= pc) name = k; else break; } by.set(name, (by.get(name) ?? 0) + n); }
  const frames = perUpdate ? cpFrames : script.cprof[1] - script.cprof[0];
  console.log(`cycle profile: ${frames} frames, ${loops} updates (${(frames / Math.max(1, loops)).toFixed(2)} frames per update), ${(cycTotal / frames) | 0} cycles a frame`);
  if (globalThis.busy) { const b = globalThis.busy; const over = b.filter((x) => x > 19656).length; const hist = {}; for (const x of b) { const k = Math.floor(x / 2000) * 2; hist[k] = (hist[k] ?? 0) + 1; } console.log(`updates: ${b.length}, busy cycles max ${Math.max(...b)}, mean ${(b.reduce((s, x) => s + x, 0) / b.length) | 0}, over a frame ${over} (${(100 * over / b.length).toFixed(1)}%); by thousands: ${Object.entries(hist).sort((x, y) => x[0] - y[0]).map(([k, n]) => `${k}k:${n}`).join(' ')}`); }
  console.log([...by].sort((a, b) => b[1] - a[1]).slice(0, script.cprofTop ?? 30).map(([k, n]) => `  ${k.padEnd(16)} ${String((n / frames) | 0).padStart(6)} c/frame ${(100 * n / cycTotal).toFixed(1).padStart(5)}%`).join('\n'));
  if (globalThis.byPhase) console.log('by scroll phase: ' + Object.entries(globalThis.byPhase).map(([k, e]) => `${k}:${(e.sum / e.n) | 0}/${e.over}`).join(' '));
  if (globalThis.slowN) {
    const sb = new Map();
    for (const [pc, n] of globalThis.slow) { let name = '?'; for (const [k, v] of fn) { if (v <= pc) name = k; else break; } sb.set(name, (sb.get(name) ?? 0) + n); }
    console.log(`slow updates (over ${script.slow} cycles): ${globalThis.slowN}; cycles per slow update:`);
    console.log([...sb].sort((a, b) => b[1] - a[1]).slice(0, script.cprofTop ?? 30).map(([k, n]) => `  ${k.padEnd(16)} ${String((n / globalThis.slowN) | 0).padStart(6)}`).join('\n'));
    const avg = (list) => { const t = {}; for (const k of list) for (const m of k.matchAll(/([a-z]+)(\d+)/g)) t[m[1]] = (t[m[1]] ?? 0) + +m[2]; return Object.entries(t).map(([k, v]) => `${k} ${(v / list.length).toFixed(1)}`).join(', '); };
    console.log(`slow updates average: ${avg(globalThis.slowK)}`);
    console.log(`other updates average: ${avg(globalThis.fastK ?? [])}`);
  }
  if (globalThis.calls?.size) for (const [t, e] of globalThis.calls) console.log(`  call ${globalThis.nameOf.get(t)}: ${e.n} calls, ${(e.sum / e.n) | 0} cycles each, max ${e.max}${script.callArg ? `, arg ${(e.args / e.n).toFixed(1)}` : ''}`);
}
if (audio) {
  const all = Float32Array.from(audio.flatMap((b) => Array.from(b)));
  writeFileSync(`${outDir}/audio.f32`, Buffer.from(all.buffer));
  console.log(`audio: ${all.length} samples`);
}
