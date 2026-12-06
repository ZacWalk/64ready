import { readFileSync } from 'node:fs';
import { inflateSync } from 'node:zlib';
import { Sheet } from './pngout.mjs';
// node sheet.mjs out.png cols scale a.png b.png ... : a contact sheet, each picture shrunk by `scale`
const [, , outPath, colsArg, scaleArg, ...files] = process.argv;
const cols = +colsArg, sc = +scaleArg;
const imgs = files.map((f) => {
  const buf = readFileSync(f);
  let pos = 8, w = 0, h = 0; const idat = [];
  while (pos < buf.length) { const len = buf.readUInt32BE(pos); const type = buf.toString('ascii', pos + 4, pos + 8); const data = buf.subarray(pos + 8, pos + 8 + len); if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); } if (type === 'IDAT') idat.push(data); pos += 12 + len; }
  return { w, h, raw: inflateSync(Buffer.concat(idat)) };
});
const cw = Math.ceil(imgs[0].w / sc), ch = Math.ceil(imgs[0].h / sc);
const rows = Math.ceil(imgs.length / cols);
const out = new Sheet(cols * (cw + 2), rows * (ch + 2), 0x303030);
imgs.forEach((im, i) => {
  const ox = (i % cols) * (cw + 2), oy = Math.floor(i / cols) * (ch + 2);
  for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
    const sx = Math.min(im.w - 1, x * sc), sy = Math.min(im.h - 1, y * sc);
    const o = sy * (im.w * 3 + 1) + 1 + sx * 3;
    out.set(ox + x, oy + y, (im.raw[o] << 16) | (im.raw[o + 1] << 8) | im.raw[o + 2]);
  }
});
out.save(outPath, 1);
