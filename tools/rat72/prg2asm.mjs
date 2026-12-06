// The music for Rat72: turbo-sid's ZacWalk build (a .prg made with --org $A000) as BYTE lines.
//   node tools/rat72/prg2asm.mjs <ZacWalk.prg> [out.asm]      (out: tools/rat72/music_a000.asm)
import { readFileSync, writeFileSync } from 'node:fs';

const HERE = new URL('.', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const [, , prgPath, outPath = `${HERE}music_a000.asm`] = process.argv;
if (!prgPath) {
  console.log('usage: node prg2asm.mjs <ZacWalk.prg> [out.asm]');
  process.exit(1);
}
const prg = readFileSync(prgPath);
const org = prg[0] | (prg[1] << 8);
if (org !== 0xa000) throw new Error(`${prgPath} loads at $${org.toString(16)}: build it with --org $A000`);
const bytes = [...prg.subarray(2)];
const hex = (v) => '$' + v.toString(16).toUpperCase().padStart(2, '0');
const lines = [
  "; The ZacWalk soundtrack and sound effects: turbo-sid's player and data, built for $A000",
  '; with zero page $FB-$FE (python tools/mid2sid.py zacwalk --org $A000). Do not edit.',
];
for (let i = 0; i < bytes.length; i += 24) lines.push(`        BYTE ${bytes.slice(i, i + 24).map(hex).join(',')}`);
writeFileSync(outPath, lines.join('\n') + '\n');
console.log(`$A000-$${(0xa000 + bytes.length - 1).toString(16).toUpperCase()}: ${bytes.length} bytes to ${outPath}`);
