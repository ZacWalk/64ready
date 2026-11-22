// Rewrites out-of-range branches as an inverted branch over a JMP.
//   node fixbranch.mjs file.asm line [line...]
import { readFileSync, writeFileSync } from 'node:fs';
const [, , file, ...nums] = process.argv;
const INV = { BCC: 'BCS', BCS: 'BCC', BEQ: 'BNE', BNE: 'BEQ', BPL: 'BMI', BMI: 'BPL', BVC: 'BVS', BVS: 'BVC' };
const eol = readFileSync(file, 'utf8').includes('\r\n') ? '\r\n' : '\n';
const lines = readFileSync(file, 'utf8').split(/\r?\n/);
let k = 0;
for (const n of nums.map(Number).sort((a, b) => b - a)) {
  const m = lines[n - 1].match(/^(\s*)(B[A-Z]{2})\s+(\w+)(.*)$/);
  if (!m || !INV[m[2]]) throw new Error(`${file}:${n} is not a branch: ${lines[n - 1]}`);
  const [, ind, op, target, rest] = m;
  const skip = `${target}_j${n}`;
  lines.splice(n - 1, 1, `${ind}${INV[op]} ${skip}${rest}`, `${ind}JMP ${target}`, `${skip}:`);
  k++;
}
writeFileSync(file, lines.join(eol));
console.log(`${file}: ${k} branches`);
