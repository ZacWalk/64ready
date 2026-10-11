//
// @fileoverview Turn archived and raw copies of 1541 disks into D64 images
// @module emulator/disk-formats
//
// Pure data, like disk-image.js. Each of these is another way of keeping the
// contents of a disk, so each becomes a D64Image:
//
// - lynxToD64(): a Lynx archive (.lnx), files packed end to end behind a
//   BASIC program that says to use Lynx to dissolve them.
// - zipcodeToD64(): the four files of a zipcode disk (1!NAME to 4!NAME), each
//   holding some of its tracks, lightly packed. joinZipcodes() finds sets.
// - g64ToD64(): the raw signal of each track (.g64), decoded from GCR. Only
//   the standard sectors survive, so a copy-protected disk may not run.
//
// The input is untrusted: every length in it is checked against the data.
//

import { D64Image, DiskError } from './disk-image.js';

const BLOCK_DATA = 254;
const D64_BYTES_35 = 683 * 256;
const D64_BYTES_40 = 768 * 256;
const LYNX_TYPES = { D: 'DEL', S: 'SEQ', P: 'PRG', U: 'USR', R: 'REL' };

// ============================================================================
// LYNX
// ============================================================================

//
// The archive's own title, as "*STAR LYNX 0.80  JOE/STA", with what is around
// it: the blocks its directory fills, the number of files and where the first
// entry starts. Null if this is not a Lynx archive.
//
function lynxHeader(bytes) {
    const text = String.fromCharCode(...bytes.subarray(0, 512));
    const match = /\r *(\d+) +[^\r]*LYNX[^\r]*\r *(\d+) *\r/i.exec(text);
    return match && { blocks: Number(match[1]), files: Number(match[2]), entries: match.index + match[0].length };
}

//
// @param {Uint8Array} bytes - A .lnx file
// @param {string} name - For the disk, which the archive does not name
//
export function lynxToD64(bytes, name) {
    const header = lynxHeader(bytes);
    if (!header) throw new Error('it is not a Lynx archive');
    const disk = D64Image.blank(name, '64');
    let at = header.entries;
    const damaged = () => new Error('its directory is damaged');
    const field = (shortest = 0) => {
        const end = bytes.indexOf(0x0D, at + shortest);
        if (end < 0 || end - at > 32) throw damaged();
        const value = bytes.subarray(at, end);
        at = end + 1;
        return value;
    };
    const fieldText = () => String.fromCharCode(...field()).trim();
    let start = header.blocks * BLOCK_DATA;
    for (let i = 0; i < header.files; i++) {
        // A name is 16 characters, any of which may be a carriage return,
        // but some archivers leave its padding out.
        const padded = field(bytes[at + 16] === 0x0D ? 16 : 0);
        let nameLength = padded.length;
        while (nameLength > 0 && padded[nameLength - 1] === 0xA0) nameLength--;
        const blocks = Number(fieldText());
        const type = LYNX_TYPES[fieldText()[0]];
        if (type === 'REL') fieldText();   // its record length
        // Bytes used in the last block, counted as DOS does: from its links.
        const used = Number(fieldText());
        if (!type || !Number.isInteger(blocks) || !Number.isInteger(used)) throw damaged();
        const length = blocks === 0 ? 0 : (blocks - 1) * BLOCK_DATA + Math.max(used - 1, 0);
        // Some archivers leave the very last byte out.
        if (start + length > bytes.length + 1) throw new Error('it is cut short');
        try {
            disk.addFile(padded.subarray(0, nameLength), bytes.subarray(start, start + length), type);
        } catch (error) {
            throw error instanceof DiskError ? new Error('it holds more than fits on a 1541 disk') : error;
        }
        start += blocks * BLOCK_DATA;
    }
    return disk;
}

// ============================================================================
// ZIPCODE
// ============================================================================

const ZIPCODE_NAME = /(?:^|[/\\])([1-4])!([^!/\\][^/\\]*)$/;

//
// Which part of a zipcode disk a file is, going by its name and where it
// loads: part 1 at $03FE, with the disk's ID before its tracks, the others
// at $0400. Null if it is not one.
// @returns {{ part: number, name: string }|null}
//
export function zipcodePart(fileName, bytes) {
    const match = ZIPCODE_NAME.exec(fileName);
    if (!match || !bytes || bytes.length < 8 || bytes[1] !== (match[1] === '1' ? 0x03 : 0x04)) return null;
    if (bytes[0] !== (match[1] === '1' ? 0xFE : 0x00)) return null;
    // Some sets keep the C64's names, where a dot ends nothing.
    return { part: Number(match[1]), name: match[2].replace(/\.(z64|prg)$/i, '') };
}

//
// @param {Uint8Array[]} parts - The four files, in order
//
export function zipcodeToD64(parts) {
    const image = new Uint8Array(D64_BYTES_35);
    const disk = D64Image.blank();
    parts.forEach((bytes, index) => {
        let at = index === 0 ? 4 : 2;
        while (at + 2 < bytes.length) {
            const coding = bytes[at] & 0xC0;
            const sector = disk.sectorOffset(bytes[at] & 0x3F, bytes[at + 1]);
            // What follows the last sector is padding.
            if (sector < 0) return;
            const out = image.subarray(sector, sector + 256);
            at += 2;
            if (coding === 0x40) {
                out.fill(bytes[at++]);
            } else if (coding === 0x80) {
                const end = at + 2 + bytes[at];
                const repeat = bytes[at + 1];
                at += 2;
                let to = 0;
                while (at < end && at < bytes.length && to < 256) {
                    if (bytes[at] === repeat) {
                        out.fill(bytes[at + 2], to, to + bytes[at + 1]);
                        to += bytes[at + 1];
                        at += 3;
                    } else {
                        out[to++] = bytes[at++];
                    }
                }
                at = end;
            } else {
                out.set(bytes.subarray(at, at + 256));
                at += 256;
            }
        }
    });
    return D64Image.fromBytes(image);
}

//
// Put the parts of zipcode disks together. Each set becomes one .d64 file
// where its first part was, or carries an error if a part is missing.
// @param {Array<{name: string, bytes?: Uint8Array, error?: Error}>} files
// @returns {Array} The same, with other files as they were
//
export function joinZipcodes(files) {
    const joined = [];
    const sets = new Map();
    for (const file of files) {
        const found = zipcodePart(file.name, file.bytes);
        if (!found) {
            joined.push(file);
            continue;
        }
        const key = found.name.toLowerCase();
        if (!sets.has(key)) {
            sets.set(key, { name: found.name, parts: [], place: joined.length });
            joined.push(null);
        }
        sets.get(key).parts[found.part - 1] = file.bytes;
    }
    for (const { name, parts, place } of sets.values()) {
        const missing = [0, 1, 2, 3].filter(part => !parts[part]).map(part => `${part + 1}!${name}`);
        joined[place] = missing.length
            ? { name, error: new Error(`a zipcode disk is four files, and ${missing.join(', ')} ${missing.length > 1 ? 'are' : 'is'} missing`) }
            : { name: `${name}.d64`, bytes: zipcodeToD64(parts).toBytes() };
    }
    return joined;
}

// ============================================================================
// G64
// ============================================================================

const G64_TRACK_MAX = 0x2000;
const GCR_HEADER = 0x08;
const GCR_DATA = 0x07;
// The five-bit GCR codes of the sixteen nibbles; any other is unreadable.
const GCR_NIBBLES = (() => {
    const table = new Uint8Array(32).fill(0xFF);
    [10, 11, 18, 19, 14, 15, 22, 23, 9, 25, 26, 27, 13, 29, 30, 21].forEach((code, nibble) => { table[code] = nibble; });
    return table;
})();

//
// The standard sectors on one track. Blocks follow a sync mark, ten or more
// 1 bits, at any bit position; the track is a loop, so a block may run over
// its end.
// @param {Uint8Array} raw - The track's GCR bytes
// @returns {Map<number, {data: Uint8Array, good: boolean}>} By sector
//
function gcrSectors(raw, track) {
    const sectors = new Map();
    const bits = raw.length * 8;
    const bitAt = i => (raw[(i >> 3) % raw.length] >> (7 - (i & 7))) & 1;
    const decode = (from, length) => {
        const out = new Uint8Array(length);
        for (let i = 0; i < length * 2; i++) {
            let code = 0;
            for (let b = 0; b < 5; b++) code = (code << 1) | bitAt(from + i * 5 + b);
            const nibble = GCR_NIBBLES[code];
            if (nibble === 0xFF) return i >= length ? out.fill(0, i >> 1) : null;
            out[i >> 1] = (out[i >> 1] << 4) | nibble;
        }
        return out;
    };
    let ones = 0;
    let header = null;
    // Twice round, so a data block whose header is before the end is read.
    for (let i = 0; i < bits * 2; i++) {
        if (bitAt(i)) {
            ones++;
            continue;
        }
        const synced = ones >= 10;
        ones = 0;
        if (!synced) continue;
        const start = decode(i, 6);
        if (!start) continue;
        if (start[0] === GCR_HEADER) {
            const [, checksum, sector, onTrack, id2, id1] = start;
            header = checksum === (sector ^ onTrack ^ id2 ^ id1) && onTrack === track ? sector : null;
        } else if (start[0] === GCR_DATA && header !== null) {
            const block = decode(i, 258);
            if (block && !sectors.get(header)?.good) {
                const good = block.subarray(1).reduce((sum, byte) => sum ^ byte, 0) === 0;
                sectors.set(header, { data: block.slice(1, 257), good });
            }
            header = null;
        }
    }
    return sectors;
}

export function g64ToD64(bytes) {
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const halfTracks = bytes[9];
    if (bytes.length < 12 + halfTracks * 8) throw new Error('it is cut short');
    const image = new Uint8Array(D64_BYTES_40);
    const layout = D64Image.fromBytes(image);
    let last = 0;
    let directory = 0;
    for (let track = 1; track <= 40 && 2 * (track - 1) < halfTracks; track++) {
        const offset = view.getUint32(12 + 8 * (track - 1), true);
        if (offset === 0 || offset + 2 > bytes.length) continue;
        const length = view.getUint16(offset, true);
        if (length === 0 || length > G64_TRACK_MAX) continue;
        for (const [sector, { data, good }] of gcrSectors(bytes.subarray(offset + 2, offset + 2 + length), track)) {
            const at = layout.sectorOffset(track, sector);
            if (at < 0) continue;
            image.set(data, at);
            if (good) last = track;
            if (track === 18 && sector < 2) directory++;
        }
    }
    if (directory < 2) throw new Error('its directory is not in the standard format, so it needs a real 1541');
    return D64Image.fromBytes(last > 35 ? image : image.subarray(0, D64_BYTES_35));
}
