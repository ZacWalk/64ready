//
// @fileoverview Read .zip archives of C64 files in the browser
// @module emulator/archive
//
// Disk and tape images are usually passed around zipped. unzip() reads the
// central directory and returns every file: stored entries are copied and
// deflated ones go through the browser's DecompressionStream('deflate-raw').
// No other compression method, encryption or ZIP64 is supported.
//
// A dropped archive is untrusted, so the declared sizes are capped before
// anything is inflated, and inflating stops as soon as an entry produces more
// than it declared: a "zip bomb" fails fast instead of filling memory.
//

export const ZIP_MAX_TOTAL_BYTES = 32 * 1024 * 1024;
export const ZIP_MAX_ENTRIES = 4096;

const ZIP_LOCAL_HEADER = 0x04034B50;
const ZIP_CENTRAL_HEADER = 0x02014B50;
const ZIP_END_OF_DIRECTORY = 0x06054B50;

// A plain Uint8Array view: a Node Buffer's slice() would not copy.
function zipInputBytes(input) {
    if (input instanceof Uint8Array || ArrayBuffer.isView(input)) {
        return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
    }
    if (input instanceof ArrayBuffer) return new Uint8Array(input);
    if (Array.isArray(input)) return Uint8Array.from(input);
    throw new TypeError('Expected the archive as a Uint8Array, an ArrayBuffer or an array');
}

let zipCrcTable = null;

function zipCrc32(bytes) {
    if (!zipCrcTable) {
        zipCrcTable = new Uint32Array(256);
        for (let n = 0; n < 256; n++) {
            let c = n;
            for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
            zipCrcTable[n] = c >>> 0;
        }
    }
    let crc = 0xFFFFFFFF;
    for (let i = 0; i < bytes.length; i++) crc = zipCrcTable[(crc ^ bytes[i]) & 0xFF] ^ (crc >>> 8);
    return (crc ^ 0xFFFFFFFF) >>> 0;
}

// Names are UTF-8 when flag bit 11 says so, otherwise (usually) plain ASCII.
function zipEntryName(bytes, utf8) {
    if (utf8 && typeof TextDecoder !== 'undefined') return new TextDecoder('utf-8').decode(bytes);
    return String.fromCharCode(...bytes);
}

async function inflateRaw(data, size, name) {
    if (typeof DecompressionStream === 'undefined') {
        throw new Error(`${name}: this browser cannot decompress zip files (no DecompressionStream)`);
    }
    const reader = new Blob([data]).stream().pipeThrough(new DecompressionStream('deflate-raw')).getReader();
    const out = new Uint8Array(size);
    let length = 0;
    for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        if (length + value.length > size) {
            await reader.cancel();
            throw new Error(`${name}: inflates to more than the ${size} bytes its header declares`);
        }
        out.set(value, length);
        length += value.length;
    }
    if (length !== size) throw new Error(`${name}: inflates to ${length} bytes, not ${size}`);
    return out;
}

//
// @param {Uint8Array|ArrayBuffer|Array} input - The whole .zip file
// @param {Object} [limits] - { maxTotalBytes, maxEntries }
// @returns {Promise<Array<{name: string, bytes?: Uint8Array, error?: Error}>>}
//   Files in archive order; name keeps any folder path. Folders and macOS
//   resource forks (__MACOSX/) are left out. A file that cannot be read has
//   an error in place of its bytes, so it does not cost the others; if none
//   can be read, the first error is thrown.
//
export async function unzip(input, { maxTotalBytes = ZIP_MAX_TOTAL_BYTES, maxEntries = ZIP_MAX_ENTRIES } = {}) {
    const bytes = zipInputBytes(input);
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const u16 = (at) => view.getUint16(at, true);
    const u32 = (at) => view.getUint32(at, true);
    const corrupt = (what) => new Error(`Corrupt zip archive: ${what}`);

    // The end record sits at the very end, unless a comment (up to 64 KB)
    // follows it.
    let end = -1;
    for (let at = bytes.length - 22; at >= Math.max(0, bytes.length - 22 - 0xFFFF); at--) {
        if (u32(at) === ZIP_END_OF_DIRECTORY) {
            end = at;
            break;
        }
    }
    if (end < 0) throw new Error('Not a zip archive');
    const count = u16(end + 10);
    const directoryOffset = u32(end + 16);
    if (count === 0xFFFF || directoryOffset === 0xFFFFFFFF) throw new Error('ZIP64 archives are not supported');
    if (count > maxEntries) throw new Error(`Zip archive has ${count} entries; at most ${maxEntries} are read`);

    async function readEntry({ name, flags, method, crc, compressedSize, size, localOffset }) {
        if (flags & 1) throw new Error(`${name}: encrypted zip entries are not supported`);
        if (method !== 0 && method !== 8) {
            throw new Error(`${name}: compression method ${method} is not supported (only stored and deflated)`);
        }
        // The local header repeats the name with its own extra field length.
        if (localOffset + 30 > bytes.length || u32(localOffset) !== ZIP_LOCAL_HEADER) {
            throw corrupt(`bad local header for ${name}`);
        }
        const dataStart = localOffset + 30 + u16(localOffset + 26) + u16(localOffset + 28);
        if (dataStart + compressedSize > bytes.length) throw corrupt(`${name} is truncated`);
        const data = bytes.subarray(dataStart, dataStart + compressedSize);

        let content;
        if (method === 0) {
            if (compressedSize !== size) throw corrupt(`${name} has inconsistent sizes`);
            content = data.slice();
        } else {
            content = await inflateRaw(data, size, name);
        }
        if (zipCrc32(content) !== crc) throw corrupt(`${name} fails its CRC check`);
        return content;
    }

    const files = [];
    let total = 0;
    let at = directoryOffset;
    for (let i = 0; i < count; i++) {
        if (at + 46 > end || u32(at) !== ZIP_CENTRAL_HEADER) throw corrupt('bad central directory');
        const flags = u16(at + 8);
        const method = u16(at + 10);
        const crc = u32(at + 16);
        const compressedSize = u32(at + 20);
        const size = u32(at + 24);
        const nameLength = u16(at + 28);
        const localOffset = u32(at + 42);
        const name = zipEntryName(bytes.subarray(at + 46, at + 46 + nameLength), (flags & 0x800) !== 0);
        at += 46 + nameLength + u16(at + 30) + u16(at + 32);

        if (/[/\\]$/.test(name) || name.startsWith('__MACOSX/')) continue;
        total += size;
        if (total > maxTotalBytes) {
            throw new Error(`Zip archive expands to more than ${maxTotalBytes / (1024 * 1024)} MB`);
        }
        try {
            const entry = { name, flags, method, crc, compressedSize, size, localOffset };
            files.push({ name, bytes: await readEntry(entry) });
        } catch (error) {
            files.push({ name, error });
        }
    }
    if (files.length && files.every(file => file.error)) throw files[0].error;
    return files;
}
