//
// @fileoverview Disk and tape images for the virtual 1541
// @module emulator/disk-image
//
// Pure data: nothing here touches the machine or the DOM. VirtualDrive
// (virtual-drive.js) serves these images to the KERNAL's serial routines.
//
// - D64Image: a 1541 disk (35, 40 or 42 tracks, with or without error bytes).
//   Reads and writes files the way 1541 DOS 2.6 does, so a disk written
//   here looks like one a real drive wrote: same directory layout, name
//   matching, block allocation and LOAD"$" listing.
// - D71Image, D81Image: read-only double-sided 1571 and 3.5-inch 1581 disks,
//   served as if by a 1541.
// - T64Image: a read-only tape container presented as a disk.
// - parseP00(): PC64's wrapper around a single file.
// - detectMedia(): what a dropped file is, from its name and magic bytes.
// - petsciiToDisplayText() / displayTextToPetscii(): file names as text.
//
// File names are PETSCII bytes. Methods that take a name or a pattern also
// accept a string, converted with displayTextToPetscii(). Patterns follow
// the 1541: '?' matches any one character, '*' matches the rest of the name.
//
// Failures a 1541 reports on its command channel are thrown as DiskError,
// carrying the DOS error number (63 FILE EXISTS, 72 DISK FULL...).
//

// ============================================================================
// DOS STATUS
// ============================================================================

// Message texts of the DOS error numbers this module and the drive report.
// OK and FILES SCRATCHED really do start with a space: "00, OK,00,00".
export const DOS_MESSAGES = Object.freeze({
    0: ' OK',
    1: ' FILES SCRATCHED',
    26: 'WRITE PROTECT ON',
    30: 'SYNTAX ERROR',
    31: 'SYNTAX ERROR',
    32: 'SYNTAX ERROR',
    33: 'SYNTAX ERROR',
    34: 'SYNTAX ERROR',
    60: 'WRITE FILE OPEN',
    61: 'FILE NOT OPEN',
    62: 'FILE NOT FOUND',
    63: 'FILE EXISTS',
    64: 'FILE TYPE MISMATCH',
    66: 'ILLEGAL TRACK OR SECTOR',
    70: 'NO CHANNEL',
    71: 'DIR ERROR',
    72: 'DISK FULL',
    73: 'CBM DOS V2.6 1541',
    74: 'DRIVE NOT READY',
});

//
// The line a 1541 sends on its command channel, without the closing CR.
// e.g. dosStatusText(62) is "62,FILE NOT FOUND,00,00".
//
export function dosStatusText(code, track = 0, sector = 0) {
    const two = (n) => String(n).padStart(2, '0');
    return `${two(code)},${DOS_MESSAGES[code] ?? 'ERROR'},${two(track)},${two(sector)}`;
}

export class DiskError extends Error {
    constructor(code, track = 0, sector = 0) {
        super(dosStatusText(code, track, sector));
        this.name = 'DiskError';
        this.code = code;
        this.track = track;
        this.sector = sector;
    }
}

// ============================================================================
// PETSCII TEXT
// ============================================================================

// PETSCII as the C64 shows it after power-on (upper case and graphics).
// Graphics become the nearest box-drawing or block character; $C0-$DF repeat
// $60-$7F and $E0-$FE repeat $A0-$BE.
const PETSCII_GRAPHICS_60 = [
    '─', '♠', '│', '─', '─', '─', '─', '│',
    '│', '╮', '╰', '╯', '└', '╲', '╱', '┌',
    '┐', '●', '▁', '♥', '▏', '╭', '╳', '○',
    '♣', '▕', '♦', '┼', '▒', '│', 'π', '◥',
];
const PETSCII_GRAPHICS_A0 = [
    '\u00A0', '▌', '▄', '▔', '▁', '▏', '▒', '▕',
    '▒', '◤', '▐', '├', '▗', '└', '┐', '▂',
    '┌', '┴', '┬', '┤', '▎', '▍', '▐', '▀',
    '▀', '▃', '┘', '▖', '▝', '┘', '▘', '▚',
];

function petsciiChar(code) {
    if (code >= 0x20 && code <= 0x5B) return String.fromCharCode(code);
    if (code === 0x5C) return '£';
    if (code === 0x5D) return ']';
    if (code === 0x5E) return '↑';
    if (code === 0x5F) return '←';
    if (code === 0xFF) return 'π';
    if (code >= 0x60 && code <= 0x7F) return PETSCII_GRAPHICS_60[code - 0x60];
    if (code >= 0xC0 && code <= 0xDF) return PETSCII_GRAPHICS_60[code - 0xC0];
    if (code >= 0xA0 && code <= 0xBF) return PETSCII_GRAPHICS_A0[code - 0xA0];
    if (code >= 0xE0) return PETSCII_GRAPHICS_A0[code - 0xE0];
    return '·';   // control codes have no glyph
}

//
// PETSCII bytes as display text, e.g. for a directory shown in the page.
//
export function petsciiToDisplayText(bytes) {
    let text = '';
    for (const code of bytes) text += petsciiChar(code);
    return text;
}

let textToPetsciiMap = null;

function textCharToPetscii(ch) {
    const code = ch.charCodeAt(0);
    // C64 file names are typed unshifted, which shows as upper case.
    if (code >= 0x61 && code <= 0x7A) return code - 0x20;
    if (code >= 0x20 && code <= 0x5D && code !== 0x5C) return code;
    if (!textToPetsciiMap) {
        textToPetsciiMap = new Map([
            ['£', 0x5C], ['↑', 0x5E], ['←', 0x5F], ['π', 0xFF],
            // Characters PETSCII lacks, as the C64 glyph that looks like them
            ['^', 0x5E], ['_', 0xA4], ['\\', 0xCD], ['|', 0xDD], ['`', 0x27],
            ['{', 0x28], ['}', 0x29], ['~', 0x2D],
        ]);
        for (let i = 0; i < 32; i++) {
            if (!textToPetsciiMap.has(PETSCII_GRAPHICS_60[i])) {
                textToPetsciiMap.set(PETSCII_GRAPHICS_60[i], 0xC0 + i);
            }
            if (!textToPetsciiMap.has(PETSCII_GRAPHICS_A0[i])) {
                textToPetsciiMap.set(PETSCII_GRAPHICS_A0[i], 0xA0 + i);
            }
        }
    }
    // Anything else becomes '-': a '?' would turn a name into a pattern.
    return textToPetsciiMap.get(ch) ?? 0x2D;
}

//
// Text (e.g. a name typed in the page) as PETSCII bytes. Lower case maps to
// the unshifted letters, as typing on the C64 would; the inverse of
// petsciiToDisplayText() for everything that function produces.
//
export function displayTextToPetscii(text) {
    const bytes = [];
    for (const ch of String(text)) bytes.push(textCharToPetscii(ch));
    return Uint8Array.from(bytes);
}

// A plain Uint8Array view of the input. Subclasses are rewrapped: a Node
// Buffer's slice() is a view into a shared pool, not a copy.
function asBytes(input) {
    if (input instanceof Uint8Array) {
        return input.constructor === Uint8Array ? input : new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
    }
    if (input instanceof ArrayBuffer) return new Uint8Array(input);
    if (ArrayBuffer.isView(input)) return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
    if (Array.isArray(input)) return Uint8Array.from(input);
    throw new TypeError('Expected bytes: a Uint8Array, an ArrayBuffer or an array');
}

function nameBytes(name) {
    return typeof name === 'string' ? displayTextToPetscii(name) : asBytes(name);
}

function startsWithText(bytes, text) {
    if (bytes.length < text.length) return false;
    for (let i = 0; i < text.length; i++) {
        if (bytes[i] !== text.charCodeAt(i)) return false;
    }
    return true;
}

// ============================================================================
// DIRECTORY ENTRIES, NAME MATCHING AND THE LOAD"$" LISTING
// ============================================================================

// CBM is a partition on a 1581 disk
const FILE_TYPES = ['DEL', 'SEQ', 'PRG', 'USR', 'REL', 'CBM'];
const FILE_TYPE_CODES = { DEL: 0, SEQ: 1, PRG: 2, USR: 3, REL: 4 };
const TYPE_CLOSED = 0x80;
const TYPE_LOCKED = 0x40;
const NAME_PAD = 0xA0;
const ASTERISK = 0x2A;
const QUESTION = 0x3F;

function fileTypeName(typeByte) {
    return FILE_TYPES[typeByte & 0x0F] ?? '???';
}

// A name as it is stored in a directory entry: 16 bytes padded with $A0.
function nameField(name) {
    const field = new Uint8Array(16).fill(NAME_PAD);
    field.set(name.subarray(0, 16));
    return field;
}

function trimNamePadding(field) {
    let end = field.length;
    while (end > 0 && field[end - 1] === NAME_PAD) end--;
    return field.slice(0, end);
}

//
// The 1541's name comparison (COMPAR). A pattern character must equal the
// name's, or be '?' where the name has not yet ended; '*' accepts the rest.
// A pattern that runs out first matches only if the name ends there too.
//
function matchesPattern(field, pattern) {
    for (let i = 0; i < pattern.length; i++) {
        const p = pattern[i];
        if (p === ASTERISK) return true;
        if (i >= 16) return false;
        const c = field[i];
        if (p !== c && (p !== QUESTION || c === NAME_PAD)) return false;
    }
    return pattern.length >= 16 || field[pattern.length] === NAME_PAD;
}

function hasWildcards(name) {
    return name.includes(ASTERISK) || name.includes(QUESTION);
}

function checkNewName(name) {
    if (name.length === 0) throw new DiskError(34);
    if (hasWildcards(name)) throw new DiskError(33);
}

function splitBytes(bytes, separator) {
    const parts = [];
    let start = 0;
    for (let i = 0; i <= bytes.length; i++) {
        if (i === bytes.length || bytes[i] === separator) {
            parts.push(bytes.subarray(start, i));
            start = i + 1;
        }
    }
    return parts;
}

//
// "A*,B*=P" -> two patterns and a file type: what follows '$:' in LOAD"$".
// An empty filter lists everything.
//
function parseListingFilter(filter) {
    const bytes = filter == null ? new Uint8Array(0) : nameBytes(filter);
    const patterns = [];
    let type = null;
    for (const part of splitBytes(bytes, 0x2C)) {
        const equals = part.indexOf(0x3D);
        const pattern = equals >= 0 ? part.subarray(0, equals) : part;
        if (equals >= 0) {
            const letter = String.fromCharCode(part[equals + 1] ?? 0);
            const code = { D: 0, S: 1, P: 2, U: 3, R: 4, L: 4 }[letter];
            if (code !== undefined) type = code;
        }
        if (pattern.length) patterns.push(pattern);
    }
    return { patterns, type };
}

function entryMatchesFilter(entry, filter) {
    if (filter.type !== null && (entry.typeByte & 0x07) !== filter.type) return false;
    return filter.patterns.length === 0 ||
        filter.patterns.some((pattern) => matchesPattern(entry.nameField, pattern));
}

//
// The first entry matching a pattern, in directory order. DEL entries are
// left out unless asked for: on real disks they are separator lines, often
// pointing at the directory itself, and never something to read.
//
function findInDirectory(entries, pattern, { type = null, includeDel = false } = {}) {
    const bytes = nameBytes(pattern);
    for (const entry of entries) {
        if (entry.type === 'DEL' && !includeDel && type !== 'DEL') continue;
        if (type !== null && entry.type !== type) continue;
        if (matchesPattern(entry.nameField, bytes)) return entry;
    }
    return null;
}

//
// 27 characters of one listing line after its line number (the block
// count), built as the 1541's GETNAM does: the name keeps its fixed place
// whatever the width of the number, the closing quote goes where the name
// ends (its first $A0 or '"'), and every byte after that quote has bit 7
// cleared, which turns $A0 padding into spaces and shows any hidden rest of
// the name, as in the "NAME",8,1 trick.
//
function listingLine(entry) {
    const line = new Uint8Array(27).fill(0x20);
    const blocks = entry.blocks;
    const x = blocks >= 100 ? 22 : blocks >= 10 ? 23 : 24;
    const typeByte = entry.typeByte;
    const type = fileTypeName(typeByte);
    if (typeByte & TYPE_LOCKED) line[x + 1] = 0x3C;
    for (let i = 0; i < 3; i++) line[x - 2 + i] = type.charCodeAt(i) & 0x7F;
    if (!(typeByte & TYPE_CLOSED)) line[x - 3] = ASTERISK;
    line[x - 4] = NAME_PAD;
    line.set(entry.nameField, x - 20);
    line[x - 21] = 0x22;
    let end = x - 20;
    while (end < 27 && line[end] !== 0x22 && line[end] !== NAME_PAD) end++;
    if (end < 27) line[end] = 0x22;
    for (let i = end + 1; i < 27; i++) line[i] &= 0x7F;
    return withoutLineEnds(line);
}

// A $00 in a name would end its BASIC line early and garble the lines after
// it, so it shows as ? instead.
const withoutLineEnds = line => line.map(byte => byte || 0x3F);

//
// The BASIC program a 1541 sends for LOAD"$": loaded at $0401, each line in
// a 32-byte record whose link is a dummy $0101 (BASIC relinks after LOAD).
// header23 holds the 23 bytes from the disk name to the DOS type, as in the
// BAM at $90-$A6.
//
function buildDirectoryProgram(header23, entries, blocksFree, filter) {
    const out = [0x01, 0x04];
    const head = new Uint8Array(25).fill(0x20);
    // Padding shows as spaces, except that a disk without a DOS version
    // byte reads "1" there, as DOS 1 disks did.
    for (let i = 22; i >= 0; i--) {
        let c = header23[i];
        if (c === NAME_PAD) c = i === 22 ? 0x31 : 0x20;
        head[2 + i] = c;
    }
    head[0] = 0x12;   // RVS ON
    head[1] = 0x22;
    head[18] = 0x22;
    head[19] = 0x20;
    out.push(0x01, 0x01, 0x00, 0x00, ...withoutLineEnds(head), 0x00);
    for (const entry of entries) {
        if (!entryMatchesFilter(entry, filter)) continue;
        out.push(0x01, 0x01, entry.blocks & 0xFF, (entry.blocks >> 8) & 0xFF, ...listingLine(entry), 0x00);
    }
    const free = new Uint8Array(25).fill(0x20);
    for (let i = 0; i < 12; i++) free[i] = 'BLOCKS FREE.'.charCodeAt(i);
    out.push(0x01, 0x01, blocksFree & 0xFF, (blocksFree >> 8) & 0xFF, ...free, 0x00, 0x00, 0x00);
    return Uint8Array.from(out);
}

function publicEntry(fields) {
    return {
        ...fields,
        name: trimNamePadding(fields.nameField),
        text: petsciiToDisplayText(trimNamePadding(fields.nameField)),
        type: fileTypeName(fields.typeByte),
        closed: (fields.typeByte & TYPE_CLOSED) !== 0,
        locked: (fields.typeByte & TYPE_LOCKED) !== 0,
    };
}

// ============================================================================
// WHAT ALL COMMODORE DISKS SHARE
// ============================================================================

//
// Reading a disk: 256-byte sectors, files chained through their first two
// bytes, and a directory chain on one track. The drives differ in where the
// directory is (layout: its track, the first sector of its chain, and where
// the 23 bytes of name, ID and DOS type start in sector 0) and in
// sectorIndex() and blocksFree, which a subclass gives. Read-only unless the
// subclass can write.
//
class CbmDiskImage {
    constructor(bytes, sectors, layout) {
        this.bytes = bytes;
        this.sectorCount = sectors;
        this.layout = layout;
    }

    get writable() {
        return false;
    }

    headerText() {
        const offset = this.sectorOffset(this.layout.track, 0) + this.layout.nameOffset;
        return this.bytes.subarray(offset, offset + 23);
    }

    // Disk name from the header block, without its $A0 padding
    get name() {
        return petsciiToDisplayText(trimNamePadding(this.headerText().subarray(0, 16)));
    }

    // The five characters shown after the name in the listing header:
    // normally the disk ID, a space and the DOS type, as in "01 2A".
    get id() {
        const field = this.headerText().slice(18).map((c) => (c === NAME_PAD ? 0x20 : c));
        return petsciiToDisplayText(field).trimEnd();
    }

    //
    // Every entry a 1541 lists (non-zero type byte), in directory order:
    // { name, text, type, closed, locked, blocks, track, sector,
    //   loadAddress, nameField, typeByte, slot }
    // name is PETSCII without the $A0 padding; text is name for display;
    // track/sector locate the first block; loadAddress is null unless the
    // file is a PRG with one; slot is where the entry is stored.
    //
    directory() {
        const entries = [];
        for (const slot of this.slotOffsets()) {
            const typeByte = this.bytes[slot + 2];
            if (typeByte !== 0) entries.push(this.entryAt(slot));
        }
        return entries;
    }

    //
    // First entry matching a pattern (DEL entries only on request).
    // @param {string|Uint8Array} pattern
    // @param {Object} options - { type: 'PRG'|..., includeDel: false }
    //
    findFile(pattern, options = {}) {
        return findInDirectory(this.directory(), pattern, options);
    }

    //
    // A file's contents, following its track/sector chain. A chain that
    // loops or points off the disk ends the file where the bad link is.
    // @param {Object|string|Uint8Array} entry - From directory(), or a pattern
    //
    readFile(entry) {
        const file = this.resolveEntry(entry);
        return this.readChain(file.track, file.sector);
    }

    writeFile() {
        throw new DiskError(26);
    }

    scratch() {
        throw new DiskError(26);
    }

    rename() {
        throw new DiskError(26);
    }

    format() {
        throw new DiskError(26);
    }

    validate() {
        throw new DiskError(26);
    }

    // A copy of the whole image, error bytes included, e.g. for a download
    toBytes() {
        return this.bytes.slice();
    }

    //
    // What LOAD"$",8 loads (see buildDirectoryProgram).
    // @param {string|Uint8Array} [filter] - Patterns after "$:", e.g. "A*,B*=P"
    //
    directoryProgram(filter) {
        return buildDirectoryProgram(this.headerText(), this.directory(), this.blocksFree, parseListingFilter(filter));
    }

    //
    // The directory read as a sequential file from its header block, as OPEN 2,8,2,"$"
    // returns it on a 1541 (any secondary address other than 0).
    //
    rawDirectory() {
        return this.readChain(this.layout.track, 0);
    }

    sectorOffset(track, sector) {
        const index = this.sectorIndex(track, sector);
        return index < 0 ? -1 : index * 256;
    }

    readChain(track, sector) {
        const parts = [];
        let length = 0;
        const visited = new Uint8Array(this.sectorCount);
        while (track !== 0) {
            const index = this.sectorIndex(track, sector);
            if (index < 0 || visited[index]) break;
            visited[index] = 1;
            const offset = index * 256;
            const nextTrack = this.bytes[offset];
            const nextSector = this.bytes[offset + 1];
            // In the last block, byte 1 is the index of the last byte used.
            const end = nextTrack === 0 ? Math.max(nextSector, 1) + 1 : 256;
            parts.push(this.bytes.subarray(offset + 2, offset + end));
            length += end - 2;
            track = nextTrack;
            sector = nextSector;
        }
        const data = new Uint8Array(length);
        let position = 0;
        for (const part of parts) {
            data.set(part, position);
            position += part.length;
        }
        return data;
    }

    // Like DOS, the directory starts at a fixed block whatever the header's link says.
    directorySectors() {
        const sectors = [];
        const visited = new Uint8Array(this.sectorCount);
        let { track, firstSector: sector } = this.layout;
        while (track !== 0) {
            const index = this.sectorIndex(track, sector);
            if (index < 0 || visited[index]) break;
            visited[index] = 1;
            sectors.push([track, sector]);
            track = this.bytes[index * 256];
            sector = this.bytes[index * 256 + 1];
        }
        return sectors;
    }

    // Byte offsets of the 32-byte directory slots, eight per sector
    slotOffsets() {
        const slots = [];
        for (const [track, sector] of this.directorySectors()) {
            const offset = this.sectorOffset(track, sector);
            for (let i = 0; i < 8; i++) slots.push(offset + 32 * i);
        }
        return slots;
    }

    entryAt(slot) {
        const b = this.bytes;
        const typeByte = b[slot + 2];
        const track = b[slot + 3];
        const sector = b[slot + 4];
        let loadAddress = null;
        if ((typeByte & 0x0F) === FILE_TYPE_CODES.PRG) {
            const offset = this.sectorOffset(track, sector);
            if (offset >= 0 && (b[offset] !== 0 || b[offset + 1] >= 3)) {
                loadAddress = b[offset + 2] | (b[offset + 3] << 8);
            }
        }
        return publicEntry({
            nameField: b.slice(slot + 5, slot + 21),
            typeByte,
            blocks: b[slot + 30] | (b[slot + 31] << 8),
            track,
            sector,
            loadAddress,
            slot,
        });
    }

    resolveEntry(entry) {
        if (entry && typeof entry === 'object' && entry.nameField) return entry;
        const found = this.findFile(entry);
        if (!found) throw new DiskError(62);
        return found;
    }
}

// ============================================================================
// D64: 1541 DISK IMAGE
// ============================================================================

// Image size -> geometry. Images with error bytes carry one byte per sector
// after the sector data; they are kept as they are and ignored.
const D64_LAYOUTS = new Map([
    [174848, { tracks: 35, sectors: 683 }],
    [175531, { tracks: 35, sectors: 683 }],
    [196608, { tracks: 40, sectors: 768 }],
    [197376, { tracks: 40, sectors: 768 }],
    [205312, { tracks: 42, sectors: 802 }],
    [206114, { tracks: 42, sectors: 802 }],
]);
const D64_DIR_TRACK = 18;
// DOS 2.6 keeps a BAM for tracks 1-35 only. The tracks beyond, in a longer
// image, can be read, but this drive, like a stock 1541, never allocates them.
const D64_BAM_TRACKS = 35;
const D64_FILE_INTERLEAVE = 10;
const D64_DIR_INTERLEAVE = 3;
const D64_BAM_NAME = 0x90;
const D64_LAYOUT = Object.freeze({ track: D64_DIR_TRACK, firstSector: 1, nameOffset: D64_BAM_NAME });

function d64SectorsPerTrack(track) {
    if (track <= 17) return 21;
    if (track <= 24) return 19;
    if (track <= 30) return 18;
    return 17;
}

// D64_TRACK_START[t] = index of track t's sector 0 in the image
const D64_TRACK_START = (() => {
    const start = [0, 0];
    for (let track = 1; track <= 42; track++) start.push(start[track] + d64SectorsPerTrack(track));
    return start;
})();

// A 35-track image cut short, after a whole sector and past the directory:
// the missing sectors read as empty.
function isShortD64(size) {
    return size % 256 === 0 && size < 683 * 256 && size >= D64_TRACK_START[D64_DIR_TRACK + 1] * 256;
}

export class D64Image extends CbmDiskImage {
    //
    // @param {Uint8Array|ArrayBuffer|Array} input - A .d64 file, perhaps cut short
    // @returns {D64Image} An image owning a copy of the bytes
    //
    static fromBytes(input) {
        const bytes = asBytes(input);
        if (isShortD64(bytes.length)) {
            const whole = new Uint8Array(683 * 256);
            whole.set(bytes);
            return new D64Image(whole, 35, 683);
        }
        const layout = D64_LAYOUTS.get(bytes.length);
        if (!layout) {
            throw new Error(`Not a D64 disk image: ${bytes.length} bytes ` +
                '(a 35-track image has 174848, a 40-track image 196608)');
        }
        return new D64Image(bytes.slice(), layout.tracks, layout.sectors);
    }

    //
    // A freshly formatted 35-track disk, as N:name,id leaves it.
    //
    static blank(name = '', id = '00') {
        const image = new D64Image(new Uint8Array(174848), 35, 683);
        image.format(name, id);
        return image;
    }

    constructor(bytes, tracks, sectors) {
        super(bytes, sectors, D64_LAYOUT);
        this.tracks = tracks;
    }

    get kind() {
        return 'd64';
    }

    get writable() {
        return true;
    }

    // As the 1541 counts them: tracks 1-35 except the directory track
    get blocksFree() {
        const bam = this.sectorOffset(D64_DIR_TRACK, 0);
        let free = 0;
        for (let track = 1; track <= D64_BAM_TRACKS; track++) {
            if (track !== D64_DIR_TRACK) free += this.bytes[bam + 4 * track];
        }
        return free;
    }

    //
    // Write a file as DOS 2.6 does: blocks allocated with interleave 10
    // outward from the directory track, the entry in the first free slot.
    // An existing closed file is an error (63) unless replace is set. An
    // empty file holds one carriage return, as DOS closes it. On any error
    // the disk is left unchanged.
    // @returns {Object} The new directory entry
    //
    writeFile(name, data, type = 'PRG', { replace = false } = {}) {
        const fileName = nameBytes(name).slice(0, 16);
        checkNewName(fileName);
        type = String(type).toUpperCase();
        const typeCode = FILE_TYPE_CODES[type];
        if (typeCode === undefined || typeCode === 0 || typeCode === 4) throw new DiskError(33);
        let content = asBytes(data);
        if (content.length === 0) content = Uint8Array.of(0x0D);

        const snapshot = this.bytes.slice();
        try {
            const existing = this.findFile(fileName, { includeDel: true });
            let slot = -1;
            if (existing && existing.closed) {
                if (!replace) throw new DiskError(63);
                if (existing.type !== type) throw new DiskError(64);
                slot = existing.slot;
            } else if (existing) {
                // DOS drops an unclosed entry and writes the file anew; the
                // old blocks stay allocated until a validate.
                this.bytes[existing.slot + 2] = 0;
            }
            if (slot < 0) return this.addEntry(fileName, content, TYPE_CLOSED | typeCode);
            const chain = this.allocateChain(Math.ceil(content.length / 254));
            this.writeChain(chain, content);
            const oldTrack = this.bytes[slot + 3];
            const oldSector = this.bytes[slot + 4];
            this.writeEntry(slot, TYPE_CLOSED | typeCode, chain[0], fileName, chain.length);
            this.freeChain(oldTrack, oldSector);
            return this.entryAt(slot);
        } catch (error) {
            this.bytes.set(snapshot);
            throw error;
        }
    }

    //
    // Copy a file from an archive of another disk: any name that disk had
    // will do, even one with a wildcard in it or one already here. A failure
    // (72, DISK FULL) can leave the image half written.
    //
    addFile(name, data, type) {
        const content = data.length ? data : Uint8Array.of(0x0D);
        return this.addEntry(name.slice(0, 16), content, TYPE_CLOSED | (FILE_TYPE_CODES[type] ?? FILE_TYPE_CODES.PRG));
    }

    addEntry(name, content, typeByte) {
        const chain = this.allocateChain(Math.ceil(content.length / 254));
        this.writeChain(chain, content);
        const slot = this.allocateSlot();
        this.writeEntry(slot, typeByte, chain[0], name, chain.length);
        return this.entryAt(slot);
    }

    //
    // Scratch every file matching any of the patterns, as S: does: locked
    // files are kept, and an unclosed file loses its entry but not its
    // blocks. Unlike a real 1541, a chain is never freed into the directory
    // track, so scratching a DEL separator that points at the BAM is safe.
    // @param {string|Uint8Array|Array} patterns - One pattern or a list
    // @returns {number} Files scratched
    //
    scratch(patterns) {
        const list = (Array.isArray(patterns) && typeof patterns[0] !== 'number' ? patterns : [patterns])
            .map(nameBytes)
            .filter((pattern) => pattern.length > 0);
        let count = 0;
        for (const slot of this.slotOffsets()) {
            const typeByte = this.bytes[slot + 2];
            if (typeByte === 0 || (typeByte & TYPE_LOCKED)) continue;
            const field = this.bytes.subarray(slot + 5, slot + 21);
            if (!list.some((pattern) => matchesPattern(field, pattern))) continue;
            this.bytes[slot + 2] = 0;
            if (this.bytes[slot + 21]) this.freeChain(this.bytes[slot + 21], this.bytes[slot + 22]);
            if (typeByte & TYPE_CLOSED) this.freeChain(this.bytes[slot + 3], this.bytes[slot + 4]);
            count++;
        }
        return count;
    }

    //
    // R:new=old. Throws 63 if the new name exists, 62 if the old does not.
    //
    rename(newName, oldName) {
        const name = nameBytes(newName).slice(0, 16);
        checkNewName(name);
        if (this.findFile(name, { includeDel: true })) throw new DiskError(63);
        const entry = this.findFile(oldName, { includeDel: true });
        if (!entry) throw new DiskError(62);
        this.bytes.set(nameField(name), entry.slot + 5);
        return this.entryAt(entry.slot);
    }

    //
    // N:name,id. With an id every sector is cleared; without one the disk
    // keeps its ID and data blocks and only the BAM and directory are reset.
    //
    format(name, id = null) {
        const bam = this.sectorOffset(D64_DIR_TRACK, 0);
        const oldId = this.bytes.slice(bam + 0xA2, bam + 0xA4);
        if (id !== null && id !== undefined) {
            this.bytes.fill(0, 0, this.sectorCount * 256);
            this.bytes.fill(0x01, this.sectorCount * 256);   // error bytes: all sectors fine
        }
        const b = this.bytes;
        b.fill(0, bam, bam + 256);
        b[bam] = D64_DIR_TRACK;
        b[bam + 1] = 1;
        b[bam + 2] = 0x41;   // DOS version 'A'
        for (let track = 1; track <= D64_BAM_TRACKS; track++) {
            const sectors = d64SectorsPerTrack(track);
            const bits = 2 ** sectors - 1;
            b[bam + 4 * track] = sectors;
            b[bam + 4 * track + 1] = bits & 0xFF;
            b[bam + 4 * track + 2] = (bits >> 8) & 0xFF;
            b[bam + 4 * track + 3] = (bits >> 16) & 0xFF;
        }
        b.fill(NAME_PAD, bam + D64_BAM_NAME, bam + 0xAB);
        b.set(nameBytes(name).subarray(0, 16), bam + D64_BAM_NAME);
        const idBytes = id === null || id === undefined ? oldId : nameBytes(id);
        b[bam + 0xA2] = idBytes[0] ?? 0x20;
        b[bam + 0xA3] = idBytes[1] ?? 0x20;
        b[bam + 0xA5] = 0x32;   // DOS type "2A"
        b[bam + 0xA6] = 0x41;
        this.allocateSector(D64_DIR_TRACK, 0);
        this.allocateSector(D64_DIR_TRACK, 1);
        const dir = this.sectorOffset(D64_DIR_TRACK, 1);
        b.fill(0, dir, dir + 256);
        b[dir + 1] = 0xFF;
    }

    //
    // V: rebuild the BAM from the directory and the files' chains, deleting
    // the entries of unclosed files (their blocks become free).
    //
    validate() {
        const b = this.bytes;
        const bam = this.sectorOffset(D64_DIR_TRACK, 0);
        for (let track = 1; track <= D64_BAM_TRACKS; track++) {
            b[bam + 4 * track] = 0;
            b.fill(0, bam + 4 * track + 1, bam + 4 * track + 4);
        }
        const used = new Uint8Array(this.sectorCount);
        const mark = (track, sector) => {
            const index = this.sectorIndex(track, sector);
            if (index < 0 || used[index]) return false;
            used[index] = 1;
            return true;
        };
        mark(D64_DIR_TRACK, 0);
        for (const [track, sector] of this.directorySectors()) mark(track, sector);
        for (const slot of this.slotOffsets()) {
            const typeByte = b[slot + 2];
            if (typeByte === 0) continue;
            if (!(typeByte & TYPE_CLOSED)) {
                b[slot + 2] = 0;
                continue;
            }
            for (const link of [[b[slot + 3], b[slot + 4]], [b[slot + 21], b[slot + 22]]]) {
                let [track, sector] = link;
                while (track !== 0 && mark(track, sector)) {
                    const offset = this.sectorOffset(track, sector);
                    track = b[offset];
                    sector = b[offset + 1];
                }
            }
        }
        for (let track = 1; track <= D64_BAM_TRACKS; track++) {
            for (let sector = 0; sector < d64SectorsPerTrack(track); sector++) {
                if (!used[this.sectorIndex(track, sector)]) this.setSectorFree(track, sector, true);
            }
        }
    }

    // ------------------------------------------------------------------------
    // Sectors and the BAM
    // ------------------------------------------------------------------------

    sectorIndex(track, sector) {
        if (track < 1 || track > this.tracks || sector >= d64SectorsPerTrack(track)) return -1;
        return D64_TRACK_START[track] + sector;
    }

    bamBitOffset(track, sector) {
        return this.sectorOffset(D64_DIR_TRACK, 0) + 4 * track + 1 + (sector >> 3);
    }

    sectorIsFree(track, sector) {
        if (track < 1 || track > D64_BAM_TRACKS) return false;
        return (this.bytes[this.bamBitOffset(track, sector)] & (1 << (sector & 7))) !== 0;
    }

    // The count byte is recomputed from the bitmap, which repairs a BAM
    // whose counts disagree with its bits for every track written to.
    setSectorFree(track, sector, free) {
        const offset = this.bamBitOffset(track, sector);
        if (free) this.bytes[offset] |= 1 << (sector & 7);
        else this.bytes[offset] &= ~(1 << (sector & 7));
        let count = 0;
        for (let s = 0; s < d64SectorsPerTrack(track); s++) {
            if (this.sectorIsFree(track, s)) count++;
        }
        this.bytes[this.sectorOffset(D64_DIR_TRACK, 0) + 4 * track] = count;
    }

    allocateSector(track, sector) {
        this.setSectorFree(track, sector, false);
    }

    firstFreeSector(track, from) {
        for (let sector = from; sector < d64SectorsPerTrack(track); sector++) {
            if (this.sectorIsFree(track, sector)) return sector;
        }
        return -1;
    }

    trackHasFree(track) {
        return track >= 1 && track <= D64_BAM_TRACKS && this.firstFreeSector(track, 0) >= 0;
    }

    //
    // INTTS: a new file starts on the track nearest the directory with a
    // free block, trying below it first (17, 19, 16, 20...), at its first
    // free sector.
    //
    allocateFirstBlock() {
        for (let distance = 1; distance < D64_DIR_TRACK; distance++) {
            for (const track of [D64_DIR_TRACK - distance, D64_DIR_TRACK + distance]) {
                if (track > D64_BAM_TRACKS || !this.trackHasFree(track)) continue;
                const sector = this.firstFreeSector(track, 0);
                this.allocateSector(track, sector);
                return [track, sector];
            }
        }
        throw new DiskError(72);
    }

    //
    // NXTTS: the block after (track, sector) is `interleave` sectors on, on
    // the same track while it has room, then on tracks further from the
    // directory. Past track 1 or 35 the search restarts on the other side;
    // `passes` such restarts end in DISK FULL. When the step runs off the end
    // of the track the 1541 subtracts one more, which is what spreads a
    // file over 0, 10, 20, 8, 18... instead of revisiting the same sectors.
    //
    allocateNextBlock(track, sector, interleave, passes) {
        for (;;) {
            if (this.trackHasFree(track)) {
                const sectors = d64SectorsPerTrack(track);
                let next = sector + interleave;
                if (next > sectors) {
                    next -= sectors;
                    if (next !== 0) next--;
                }
                let found = this.firstFreeSector(track, next);
                if (found < 0) found = this.firstFreeSector(track, 0);
                this.allocateSector(track, found);
                return [track, found];
            }
            if (track === D64_DIR_TRACK) throw new DiskError(72);
            if (track < D64_DIR_TRACK) {
                if (--track === 0) {
                    track = D64_DIR_TRACK + 1;
                    sector = 0;
                    if (--passes === 0) throw new DiskError(72);
                }
            } else if (++track > D64_BAM_TRACKS) {
                track = D64_DIR_TRACK - 1;
                sector = 0;
                if (--passes === 0) throw new DiskError(72);
            }
        }
    }

    allocateChain(blocks) {
        const chain = [this.allocateFirstBlock()];
        while (chain.length < blocks) {
            const [track, sector] = chain[chain.length - 1];
            chain.push(this.allocateNextBlock(track, sector, D64_FILE_INTERLEAVE, 3));
        }
        return chain;
    }

    writeChain(chain, content) {
        for (let i = 0; i < chain.length; i++) {
            const offset = this.sectorOffset(chain[i][0], chain[i][1]);
            const part = content.subarray(i * 254, (i + 1) * 254);
            this.bytes.fill(0, offset, offset + 256);
            if (i + 1 < chain.length) {
                this.bytes[offset] = chain[i + 1][0];
                this.bytes[offset + 1] = chain[i + 1][1];
            } else {
                this.bytes[offset + 1] = part.length + 1;
            }
            this.bytes.set(part, offset + 2);
        }
    }

    // Free a file's blocks. Stops at the directory track or at a block that
    // is already free: either means the chain is not this file's any more.
    freeChain(track, sector) {
        const visited = new Uint8Array(this.sectorCount);
        while (track !== 0 && track !== D64_DIR_TRACK) {
            const index = this.sectorIndex(track, sector);
            if (index < 0 || visited[index]) return;
            visited[index] = 1;
            if (track <= D64_BAM_TRACKS) {
                if (this.sectorIsFree(track, sector)) return;
                this.setSectorFree(track, sector, true);
            }
            const offset = index * 256;
            track = this.bytes[offset];
            sector = this.bytes[offset + 1];
        }
    }

    // ------------------------------------------------------------------------
    // Directory
    // ------------------------------------------------------------------------

    writeEntry(slot, typeByte, [track, sector], name, blocks) {
        const b = this.bytes;
        b[slot + 2] = typeByte;
        b[slot + 3] = track;
        b[slot + 4] = sector;
        b.set(nameField(name), slot + 5);
        b.fill(0, slot + 21, slot + 30);
        b[slot + 30] = blocks & 0xFF;
        b[slot + 31] = (blocks >> 8) & 0xFF;
    }

    //
    // The first free slot in directory order; a full directory grows by a
    // block on track 18 (interleave 3: 18/1, 4, 7... 16, 2, 5...).
    //
    allocateSlot() {
        const slots = this.slotOffsets();
        const free = slots.find((slot) => this.bytes[slot + 2] === 0);
        if (free !== undefined) {
            this.bytes.fill(0, free + 2, free + 32);
            return free;
        }
        const sectors = this.directorySectors();
        const [lastTrack, lastSector] = sectors[sectors.length - 1];
        const [track, sector] = this.allocateNextBlock(lastTrack, lastSector, D64_DIR_INTERLEAVE, 1);
        const last = this.sectorOffset(lastTrack, lastSector);
        this.bytes[last] = track;
        this.bytes[last + 1] = sector;
        const offset = this.sectorOffset(track, sector);
        this.bytes.fill(0, offset, offset + 256);
        this.bytes[offset + 1] = 0xFF;
        return offset;
    }
}

// ============================================================================
// D71 AND D81: 1571 AND 1581 DISK IMAGES, READ ONLY
// ============================================================================

const D71_SECTORS = 2 * 683;
const D81_SECTORS = 80 * 40;
// Plain, and with an error byte for each sector
const D71_SIZES = [D71_SECTORS * 256, D71_SECTORS * 257];
const D81_SIZES = [D81_SECTORS * 256, D81_SECTORS * 257];

//
// A double-sided 1571 disk: tracks 36-70 are the second side, laid out as
// tracks 1-35, with their free counts at $DD in the first side's BAM.
//
export class D71Image extends CbmDiskImage {
    static fromBytes(input) {
        const bytes = asBytes(input);
        if (!D71_SIZES.includes(bytes.length)) throw new Error(`Not a D71 disk image: ${bytes.length} bytes`);
        return new D71Image(bytes.slice(), D71_SECTORS, D64_LAYOUT);
    }

    get kind() {
        return 'd71';
    }

    get blocksFree() {
        const bam = this.sectorOffset(D64_DIR_TRACK, 0);
        let free = 0;
        for (let track = 1; track <= D64_BAM_TRACKS; track++) {
            if (track !== D64_DIR_TRACK) free += this.bytes[bam + 4 * track] + this.bytes[bam + 0xDC + track];
        }
        return free;
    }

    sectorIndex(track, sector) {
        const side = track > 35 ? 1 : 0;
        const onSide = track - 35 * side;
        if (onSide < 1 || onSide > 35 || sector >= d64SectorsPerTrack(onSide)) return -1;
        return 683 * side + D64_TRACK_START[onSide] + sector;
    }
}

//
// A 3.5 inch 1581 disk: 80 tracks of 40 sectors, the directory from 40/3 and
// the BAM in 40/1 and 40/2. Partitions list as CBM files but do not open.
//
export class D81Image extends CbmDiskImage {
    static fromBytes(input) {
        const bytes = asBytes(input);
        if (!D81_SIZES.includes(bytes.length)) throw new Error(`Not a D81 disk image: ${bytes.length} bytes`);
        return new D81Image(bytes.slice(), D81_SECTORS, { track: 40, firstSector: 3, nameOffset: 0x04 });
    }

    get kind() {
        return 'd81';
    }

    get blocksFree() {
        let free = 0;
        for (let track = 1; track <= 80; track++) {
            if (track === 40) continue;
            free += this.bytes[this.sectorOffset(40, track <= 40 ? 1 : 2) + 0x10 + 6 * ((track - 1) % 40)];
        }
        return free;
    }

    sectorIndex(track, sector) {
        return track < 1 || track > 80 || sector >= 40 ? -1 : (track - 1) * 40 + sector;
    }
}

// ============================================================================
// T64: TAPE CONTAINER
// ============================================================================

const TAP_MAGIC = 'C64-TAPE-RAW';

// "C64S tape image file", "C64 tape image file" and a few other variants,
// but not a .tap recording of the tape signal, which starts "C64-TAPE-RAW"
function isT64(bytes) {
    if (!startsWithText(bytes, 'C64') || startsWithText(bytes, TAP_MAGIC)) return false;
    const header = String.fromCharCode(...bytes.subarray(0, 32)).toLowerCase();
    return header.includes('tape');
}

//
// A .t64 tape archive, served by the drive like a write-protected disk.
// Many T64 files carry a wrong end address (often $C3C6), so a file's length
// comes from where the next file's data starts, or the end of the image.
//
export class T64Image {
    static fromBytes(input) {
        const bytes = asBytes(input).slice();
        if (bytes.length < 64 || !isT64(bytes)) {
            throw new Error('Not a T64 tape image (missing "C64S tape image file" header)');
        }
        const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
        const slots = Math.max(view.getUint16(0x22, true), view.getUint16(0x24, true), 1);
        const raw = [];
        for (let i = 0; i < slots && 0x40 + 32 * (i + 1) <= bytes.length; i++) {
            const at = 0x40 + 32 * i;
            if (bytes[at] === 0) continue;
            const offset = view.getUint32(at + 8, true);
            if (offset >= bytes.length) continue;
            raw.push({ at, offset, start: view.getUint16(at + 2, true), fileType: bytes[at + 1] });
        }
        const offsets = raw.map((file) => file.offset).sort((a, b) => a - b);
        const entries = raw.map((file) => {
            const next = offsets.find((offset) => offset > file.offset) ?? bytes.length;
            const length = next - file.offset;
            const isSeq = file.fileType === 0x81;
            // Tape names are padded with spaces (or zeros): as $A0, the
            // padding a disk directory uses, they match and list the same.
            const field = bytes.slice(file.at + 16, file.at + 32);
            let end = 16;
            while (end > 0 && [0x20, 0x00, NAME_PAD].includes(field[end - 1])) end--;
            field.fill(NAME_PAD, end);
            return publicEntry({
                nameField: field,
                typeByte: TYPE_CLOSED | (isSeq ? FILE_TYPE_CODES.SEQ : FILE_TYPE_CODES.PRG),
                blocks: Math.ceil((length + (isSeq ? 0 : 2)) / 254),
                track: 0,
                sector: 0,
                loadAddress: isSeq ? null : file.start,
                offset: file.offset,
                length,
            });
        });
        const name = bytes.slice(0x28, 0x40).map((c) => (c === 0 ? 0x20 : c));
        return new T64Image(bytes, entries, name);
    }

    constructor(bytes, entries, tapeName) {
        this.bytes = bytes;
        this.entries = entries;
        this.tapeName = tapeName;
    }

    get kind() {
        return 't64';
    }

    get writable() {
        return false;
    }

    get name() {
        return petsciiToDisplayText(this.tapeName).trim();
    }

    get id() {
        return 'T64';
    }

    get blocksFree() {
        return 0;
    }

    directory() {
        return this.entries.map((entry) => ({ ...entry }));
    }

    findFile(pattern, options = {}) {
        return findInDirectory(this.entries, pattern, options);
    }

    // A PRG gets back the load address a tape stores in its header.
    readFile(entry) {
        const file = entry && typeof entry === 'object' && entry.nameField ? entry : this.findFile(entry);
        if (!file) throw new DiskError(62);
        const data = this.bytes.subarray(file.offset, file.offset + file.length);
        if (file.loadAddress === null) return data.slice();
        const prg = new Uint8Array(data.length + 2);
        prg[0] = file.loadAddress & 0xFF;
        prg[1] = file.loadAddress >> 8;
        prg.set(data, 2);
        return prg;
    }

    directoryProgram(filter) {
        const header = new Uint8Array(23).fill(0x20);
        header.set(this.tapeName.subarray(0, 16));
        header.set([0x54, 0x36, 0x34], 18);   // "T64" where a disk shows its ID
        return buildDirectoryProgram(header, this.entries, 0, parseListingFilter(filter));
    }

    writeFile() {
        throw new DiskError(26);
    }

    scratch() {
        throw new DiskError(26);
    }

    rename() {
        throw new DiskError(26);
    }

    format() {
        throw new DiskError(26);
    }

    validate() {
        throw new DiskError(26);
    }

    toBytes() {
        return this.bytes.slice();
    }
}

// ============================================================================
// P00 AND MEDIA DETECTION
// ============================================================================

//
// PC64's .P00 wrapper: "C64File", the C64 file name, then the file.
// @returns {{ name: string, nameBytes: Uint8Array, prg: Uint8Array }}
//
export function parseP00(input) {
    const bytes = asBytes(input);
    if (bytes.length < 26 || !startsWithText(bytes, 'C64File\0')) {
        throw new Error('Not a P00 file (missing "C64File" header)');
    }
    let end = 24;
    while (end > 8 && (bytes[end - 1] === 0 || bytes[end - 1] === NAME_PAD)) end--;
    const name = bytes.slice(8, end);
    return { name: petsciiToDisplayText(name), nameBytes: name, prg: bytes.slice(26) };
}

const UNSUPPORTED_FORMATS = {
    nib: 'an NIB disk image',
    d80: 'a D80 disk image', d82: 'a D82 disk image',
    ark: 'an ARK archive', arc: 'an ARC archive',
    sda: 'a self-dissolving archive', sfx: 'a self-extracting archive', sid: 'a SID tune', vsf: 'a VICE snapshot',
    rar: 'a RAR archive', '7z': 'a 7-Zip archive', gz: 'a gzip archive'
};

const fileExtension = (fileName) => (/\.([^./\\]+)$/.exec(String(fileName)) ?? [])[1]?.toLowerCase() ?? '';

//
// The name of a format this drive knows of but cannot read, or null.
// @returns {string|null} With its article, as in "an ARK archive"
//
export function unsupportedFormat(fileName, input = null) {
    const bytes = input === null ? new Uint8Array(0) : asBytes(input);
    const zipcode = /^([1-6]!!|[a-z]!)/i.exec(String(fileName).split(/[/\\]/).pop());
    if (zipcode) return zipcode[1].length > 2 ? 'a six-pack zipcode archive' : 'a file-pack zipcode archive';
    return UNSUPPORTED_FORMATS[fileExtension(fileName)] ?? null;
}

//
// What a dropped file is: 'd64', 'd71', 'd81', 'g64', 't64', 'tap', 'lnx',
// 'prg', 'p00', 'crt', 'zip' or null. Magic bytes win over the extension; a D64, D71
// or D81 has none, so its size decides.
//
export function detectMedia(fileName = '', input = null) {
    const bytes = input === null || input === undefined ? new Uint8Array(0) : asBytes(input);
    if (bytes.length === 0) return null;
    if (bytes[0] === 0x50 && bytes[1] === 0x4B && (bytes[2] === 3 || bytes[2] === 5)) return 'zip';
    if (startsWithText(bytes, 'C64 CARTRIDGE')) return 'crt';
    if (startsWithText(bytes, 'C64File\0')) return 'p00';
    if (isT64(bytes)) return 't64';
    if (startsWithText(bytes, TAP_MAGIC)) return 'tap';
    if (startsWithText(bytes, 'GCR-1541')) return 'g64';
    if (D64_LAYOUTS.has(bytes.length)) return 'd64';
    if (D71_SIZES.includes(bytes.length)) return 'd71';
    if (D81_SIZES.includes(bytes.length)) return 'd81';
    const extension = fileExtension(fileName);
    if (['d64', 'd71', 'd81', 'g64', 't64', 'tap', 'lnx', 'prg', 'crt', 'zip'].includes(extension)) return extension;
    if (/^p\d\d$/.test(extension)) return 'p00';
    return null;
}
