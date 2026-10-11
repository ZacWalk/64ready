//
// @fileoverview LOAD mode: the visitor's own disks, tapes, programs and
// cartridges
// @module lab/load-mode
//
// Nothing is uploaded: files are read in the browser and kept on the
// visitor's shelf (media-shelf.js). Disks and tapes go into the virtual
// drive 8 (emulator/virtual-drive.js), which answers the KERNAL's own LOAD,
// SAVE and directory. So running a file types LOAD"NAME",8,1 and RUN into a
// freshly started C64, as on a real one, while the drive works at warp
// speed. A program file on its own goes into the drive on a disk made for
// it. A .tap recording goes into the cassette deck (emulator/datasette.js),
// where LOAD on its own finds it. A cartridge plugs in and restarts the C64. The disk left in the drive
// is put back on the next visit, with whatever programs saved on it.
//

import { rom_chars } from '../emulator/roms.js';
import { PALETTE } from '../emulator/vic-ii.js';
import { ChipModel } from '../emulator/sid.js';
import { D64Image, D71Image, D81Image, T64Image, parseP00, detectMedia, unsupportedFormat } from '../emulator/disk-image.js';
import { g64ToD64, lynxToD64, joinZipcodes } from '../emulator/disk-formats.js';
import { TapImage } from '../emulator/datasette.js';
import { Cartridge } from '../emulator/cartridge.js';
import { unzip } from '../emulator/archive.js';
import { downloadBlob, storage } from './files.js';

const BASIC_START = 0x0801;
// The shelf id of the disk left in the drive, put back on the next visit.
const DRIVE_PREFERENCE = 'turbo8bit.drive';
const WARP_PREFERENCE = 'turbo8bit.warp';
const KIND_NAMES = { d64: 'Disk', d71: 'Disk', d81: 'Disk', t64: 'Tape', tap: 'Tape', prg: 'Program', p00: 'Program', crt: 'Cartridge' };
// What a .zip holding several things inserts, best first.
const INSERT_ORDER = ['d64', 'd81', 'd71', 't64', 'tap', 'crt', 'prg', 'p00'];
// What can be left in the drive for the next visit.
const DISK_IMAGES = {
    d64: bytes => D64Image.fromBytes(bytes),
    d71: bytes => D71Image.fromBytes(bytes),
    d81: bytes => D81Image.fromBytes(bytes),
    t64: bytes => T64Image.fromBytes(bytes)
};
const READ_ONLY_NOTES = {
    d71: 'A 1571 disk, read as if by a 1541. Programs cannot save to it.',
    d81: 'A 1581 disk, read as if by a 1541. Programs cannot save to it.',
    t64: 'A tape image, read through the disk drive. Programs cannot save to it.'
};
// A modified disk is written back to the shelf after this quiet spell.
const SAVE_DELAY_MS = 800;
// "PRESS PLAY" in screen codes: LOAD is waiting for the tape.
const PRESS_PLAY_CODES = [16, 18, 5, 19, 19, 32, 16, 12, 1, 25];

//
// The screen code a PETSCII character shows as, in the C64's upper case and
// graphics character set. Control characters show reversed, as they do
// inside quotes.
//
export function petsciiToScreenCode(code) {
    if (code < 0x20) return code + 0x80;
    if (code < 0x40) return code;
    if (code < 0x60) return code - 0x40;
    if (code < 0x80) return code - 0x20;
    if (code < 0xA0) return code + 0x40;
    if (code < 0xC0) return code - 0x40;
    if (code === 0xFF) return 0x5E;
    return code - 0x80;
}

//
// The lines of a BASIC program file (a directory from LOAD"$",8), each as
// its line number and its bytes.
//
export function programLines(prg) {
    const lines = [];
    let offset = 2;
    while (offset + 4 <= prg.length) {
        if ((prg[offset] | prg[offset + 1]) === 0) break;
        const number = prg[offset + 2] | (prg[offset + 3] << 8);
        let end = offset + 4;
        while (end < prg.length && prg[end] !== 0) end++;
        lines.push({ number, text: prg.slice(offset + 4, end) });
        offset = end + 1;
    }
    return lines;
}

//
// How LIST shows a line: the screen codes of its characters. RVS ON
// reverses what follows outside quotes; inside quotes control characters
// are shown, reversed, rather than obeyed.
//
export function listedScreenCodes({ number, text }) {
    const bytes = [...`${number} `].map(ch => ch.charCodeAt(0)).concat([...text]);
    const codes = [];
    let quoted = false;
    let reverse = false;
    for (const byte of bytes) {
        if (byte === 0x22) quoted = !quoted;
        else if (!quoted && byte === 0x12) { reverse = true; continue; }
        else if (!quoted && byte === 0x92) { reverse = false; continue; }
        else if (!quoted && (byte < 0x20 || (byte >= 0x80 && byte < 0xA0))) continue;
        const code = petsciiToScreenCode(byte);
        codes.push(reverse ? code ^ 0x80 : code);
    }
    return codes;
}

//
// A name the visitor can see typed into LOAD"...": characters that cannot
// be typed safely inside quotes become ?, the 1541's one-character wildcard.
//
export function typedFileName(nameBytes) {
    return [...nameBytes].map(byte => (byte >= 0x20 && byte < 0x60 && byte !== 0x22)
        ? String.fromCharCode(byte) : '?').join('');
}

// A PC file name as a C64 file name: upper case, at most 16 characters. The
// wildcards ? and * cannot be in the name of a file on a disk.
function c64Name(fileName) {
    const base = fileName.replace(/\.[^.]*$/, '').toUpperCase().replace(/[^A-Z0-9 !#$%&'()+,\-./:;<=>@[\]]/g, '-');
    return Uint8Array.from((base || 'PROGRAM').slice(0, 16), ch => ch.charCodeAt(0));
}

//
// Read a file, or throw an error saying why it cannot be used.
// @returns {Object|null} The disk or T64 to put in the drive (a disk made
//   for it, for a program), the TapImage for a .tap, or null for a cartridge
//
function openMedia({ name, kind, bytes }) {
    if (!kind) {
        const format = unsupportedFormat(name, bytes);
        throw new Error(format ? `it is ${format}, which this C64 cannot use`
            : 'it is not a disk, tape, program or cartridge this C64 can use');
    }
    if (kind === 'crt') {
        if (!new Cartridge().load(bytes.slice().buffer)) throw new Error('it is not a cartridge image this C64 can read');
        return null;
    }
    if (kind === 'tap') return TapImage.fromBytes(bytes);
    if (DISK_IMAGES[kind]) return DISK_IMAGES[kind](bytes);
    const program = kind === 'p00' ? parseP00(bytes) : { nameBytes: [], prg: bytes };
    if (program.prg.length < 3) throw new Error('it has no program in it');
    const ownName = Uint8Array.from(program.nameBytes, byte => (byte === 0x2A || byte === 0x3F ? 0x2D : byte));
    const disk = D64Image.blank(c64Name(name), '64');
    disk.writeFile(ownName.length ? ownName : c64Name(name), program.prg, 'PRG');
    return disk;
}

// A raw or archived copy of a disk becomes a .d64, which programs can save to.
function asDisk(item) {
    const { name, kind, bytes } = item;
    if (kind !== 'g64' && kind !== 'lnx') return item;
    const disk = kind === 'g64' ? g64ToD64(bytes) : lynxToD64(bytes, c64Name(name));
    return { name: name.replace(/\.[^.]*$/, '.d64'), kind: 'd64', bytes: disk.toBytes() };
}

//
// Whether RUN starts a file: one that loads at $0801, or that loads lower
// (over the screen, often) and holds a BASIC line there. RUN needs the zero
// byte before the line.
//
function startsWithRun(image, entry) {
    const { loadAddress } = entry;
    if (loadAddress === BASIC_START) return true;
    if (loadAddress === null || loadAddress > BASIC_START) return false;
    const line = BASIC_START - loadAddress + 2;
    const prg = image.readFile(entry);
    const nextLine = prg[line] | (prg[line + 1] << 8);
    return prg[line - 1] === 0 && nextLine > BASIC_START + 4 && nextLine <= BASIC_START + 0x100;
}

function drawScreenCodes(canvas, codes, foreground, background) {
    canvas.width = Math.max(1, codes.length) * 8;
    canvas.height = 8;
    canvas.style.setProperty('--chars', codes.length);
    const context = canvas.getContext('2d');
    const pixels = context.createImageData(canvas.width, 8);
    const ink = PALETTE[foreground];
    const paper = PALETTE[background];
    codes.forEach((code, column) => {
        for (let row = 0; row < 8; row++) {
            const bits = rom_chars[code * 8 + row];
            for (let x = 0; x < 8; x++) {
                const rgb = (bits >> (7 - x)) & 1 ? ink : paper;
                const i = (row * canvas.width + column * 8 + x) * 4;
                pixels.data[i] = rgb >> 16;
                pixels.data[i + 1] = (rgb >> 8) & 0xFF;
                pixels.data[i + 2] = rgb & 0xFF;
                pixels.data[i + 3] = 255;
            }
        }
    });
    context.putImageData(pixels, 0, 0);
}

const screenText = codes => codes.map(code => {
    const c = code & 0x7F;
    if (c === 0) return '@';
    if (c <= 26) return String.fromCharCode(64 + c);
    if (c >= 32 && c < 64) return String.fromCharCode(c);
    return '·';
}).join('');

//
// @param {Object} options
// @param {C64Emulator} options.emulator
// @param {VirtualDrive} options.drive - Drive 8, already attached
// @param {Datasette} options.deck - The cassette deck, already attached
// @param {MediaShelf} options.shelf
// @param {HTMLElement} options.status
// @param {HTMLElement} options.root - The emulator element (gets drive-busy)
// @param {Function} options.$ - Look an element up by id
// @param {string} [options.demoDiskUrl] - The built-in 64READY disk
//
export function createLoadMode({
    emulator, drive, deck, shelf, status, root, $, demoDiskUrl = null,
    showScreen = () => {}, focusScreen = () => {}
}) {
    const say = message => { status.textContent = message; };
    const driveCard = $('driveCard');
    const directoryList = $('directoryList');
    const driveNote = $('driveNote');
    const driveTitle = $('driveTitle');
    const driveBadge = $('driveBadge');
    const cartCard = $('cartCard');
    const cartInfo = $('cartInfo');
    const shelfList = $('shelfList');
    const shelfNote = $('shelfNote');
    const drop = $('loadDrop');
    const picker = $('loadPicker');

    // What is in the drive: its shelf id (null for the built-in disk until
    // something is saved on it) and a name for downloads.
    let inDrive = null;
    let runRequest = 0;
    let saveTimer = null;
    // The disk changed since it was last stored, with what inDrive said of it.
    let unsaved = null;
    let saving = Promise.resolve();
    let warp = storage.get(WARP_PREFERENCE) !== 'off';

    // ---- The drive ----

    // The drive is busy while bytes cross the bus (drive.activity counts
    // them), and for a few frames after, so warp speed does not stutter
    // between one file and the next. Its light also shows a file open.
    const QUIET_FRAMES = 8;
    let lastActivity = drive.activity;
    let quietFrames = QUIET_FRAMES;
    const driveBusy = () => quietFrames < QUIET_FRAMES;
    emulator.autoWarp = () => warp && (driveBusy() || deck.loading);
    emulator.onFrame(frames => {
        if (drive.activity !== lastActivity) {
            lastActivity = drive.activity;
            quietFrames = 0;
        } else {
            quietFrames = Math.min(QUIET_FRAMES, quietFrames + frames);
        }
        root.classList.toggle('drive-busy', driveBusy() || drive.ledOn);
    });

    drive.onChange = image => {
        if (inDrive && image.kind === 'd64') unsaved = { image, disk: inDrive };
        clearTimeout(saveTimer);
        saveTimer = setTimeout(flushSave, SAVE_DELAY_MS);
        renderDirectory();
    };

    //
    // Store the changed disk now. Its bytes are taken at once, so the drive
    // may be emptied, or the page left, straight after.
    // @returns {Promise<void>} Settles when every disk so far is stored
    //
    function flushSave() {
        clearTimeout(saveTimer);
        if (unsaved) {
            const { image, disk } = unsaved;
            unsaved = null;
            const bytes = image.toBytes();
            saving = saving.then(() => storeDisk(disk, bytes))
                .catch(error => console.error(`Could not keep ${disk.name}:`, error));
        }
        return saving;
    }
    window.addEventListener('pagehide', flushSave);
    document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'hidden') flushSave();
    });

    // Programs saved to a disk stay on it: write it back to the shelf. A disk
    // made for a program file, or the built-in disk, becomes a disk of the
    // visitor's own the first time something is saved on it. `disk` may have
    // left the drive by now.
    async function storeDisk(disk, bytes) {
        if (disk.id !== null && disk.kind === 'd64') {
            await shelf.update(disk.id, bytes);
            return;
        }
        const name = `${disk.name.replace(/\.[^.]*$/, '')}.d64`;
        const id = await shelf.add({ name, kind: 'd64', bytes });
        Object.assign(disk, { name, kind: 'd64', id });
        if (disk === inDrive) {
            if (id !== null) storage.set(DRIVE_PREFERENCE, String(id));
            renderDirectory();
        }
        renderShelf();
    }

    function mount(image, { name, kind, id = null }) {
        flushSave();
        drive.mount(image);
        inDrive = { name, kind, id };
        if (id !== null) storage.set(DRIVE_PREFERENCE, String(id));
        renderDirectory();
        renderShelf();
    }

    function renderDirectory() {
        const image = drive.image;
        driveCard.hidden = !image;
        driveBadge.hidden = !image;
        if (!image) {
            directoryList.replaceChildren();
            return;
        }
        driveTitle.lastChild.textContent = `Drive 8: ${inDrive?.name ?? 'disk'}`;
        const entries = image.directory();
        const lines = programLines(image.directoryProgram());
        const rows = lines.map((line, index) => {
            const entry = index > 0 && index <= entries.length ? entries[index - 1] : null;
            return directoryRow(line, entry, index === 0);
        });
        directoryList.replaceChildren(...rows);
        const download = driveCard.querySelector('[data-drive-action="download"]');
        download.hidden = image.kind !== 'd64';
        driveNote.textContent = READ_ONLY_NOTES[image.kind] ?? '';
    }

    function directoryRow(line, entry, header) {
        const item = document.createElement('li');
        item.className = 'dir-entry';
        const codes = listedScreenCodes(line);
        const canvas = document.createElement('canvas');
        canvas.className = 'dir-line';
        canvas.setAttribute('aria-hidden', 'true');
        drawScreenCodes(canvas, codes, 14, 6);
        const text = document.createElement('span');
        text.className = 'visually-hidden';
        text.textContent = header ? `Disk name: ${screenText(codes)}` : screenText(codes);
        item.append(canvas, text);
        if (entry && entry.type === 'PRG' && entry.closed !== false) {
            const actions = document.createElement('span');
            actions.className = 'dir-actions';
            const label = entry.text ?? screenText(codes);
            if (startsWithRun(drive.image, entry)) {
                actions.append(actionButton('▶ Run', `Run ${label}: LOAD it with ,8,1 then RUN`, 'go',
                    () => runFile(entry)));
            }
            actions.append(actionButton('Load', `LOAD ${label} with ,8,1 and leave it in memory`, '',
                () => runFile(entry, { start: false })));
            item.append(actions);
        }
        return item;
    }

    function actionButton(label, title, className, action) {
        const button = document.createElement('button');
        button.type = 'button';
        button.textContent = label;
        button.title = title;
        if (className) button.className = className;
        button.addEventListener('click', action);
        return button;
    }

    //
    // Type LOAD on a fresh C64, then RUN it: a BASIC program, or a machine
    // code program with a SYS line in BASIC, which is what most disks hold.
    // @param {Object|null} entry - A directory entry, or null for "*"
    //
    async function runFile(entry, { start = true } = {}) {
        const { image } = drive;
        if (!image) return;
        const request = ++runRequest;
        // LOAD needs a name, even for a file that has none.
        const name = entry ? typedFileName(entry.name) || '?' : '*';
        say(`Loading ${entry?.text ?? 'the first program'}...`);
        try {
            await emulator.resetToBasic({ fast: true });
            if (request !== runRequest || drive.image !== image) return;
            emulator.takenOver = true;
            if (entry) drive.chooseFile(Uint8Array.from(name, ch => ch.charCodeAt(0)), entry);
            const loadAddress = entry?.loadAddress ?? BASIC_START;
            const usesRun = !entry || startsWithRun(image, entry);
            const followUp = !start ? '' : usesRun ? 'RUN\n' : `SYS ${loadAddress}\n`;
            // RUN waits in the keyboard buffer while LOAD works, as when
            // typed ahead on a real C64.
            emulator.typeText(`LOAD"${name}",8,1\n${followUp}`);
            say(start ? '' : usesRun
                ? 'Loading into BASIC memory. Type RUN to start it, or LIST to read it.'
                : `Loading at $${loadAddress.toString(16).toUpperCase().padStart(4, '0')}. ` +
                  `Type SYS ${loadAddress} to start it, if it is machine code.`);
            showScreen();
            focusScreen();
        } catch (error) {
            if (request !== runRequest) return;
            console.error('Could not load from the disk:', error);
            say(error.message);
        }
    }

    async function showDirectoryOnScreen() {
        const request = ++runRequest;
        try {
            if (emulator.takenOver || emulator.machine.cartridge) await emulator.resetToBasic({ fast: true });
            else await emulator.whenBasicReady();
            if (request !== runRequest) return;
            emulator.typeText('LOAD"$",8\nLIST\n');
            showScreen();
            focusScreen();
        } catch (error) {
            if (request !== runRequest) return;
            say(error.message);
        }
    }

    driveCard.addEventListener('click', event => {
        const action = event.target.closest('[data-drive-action]')?.dataset.driveAction;
        if (action === 'runFirst') runFile(null);
        else if (action === 'directory') showDirectoryOnScreen();
        else if (action === 'download' && drive.image?.kind === 'd64') {
            const base = (inDrive?.name ?? 'disk').replace(/\.[^.]*$/, '');
            downloadBlob(new Blob([drive.image.toBytes()], { type: 'application/octet-stream' }), `${base}.d64`);
            say(`Saved ${base}.d64: it opens in other C64 emulators too.`);
        } else if (action === 'eject') {
            flushSave();
            drive.eject();
            inDrive = null;
            storage.remove(DRIVE_PREFERENCE);
            renderDirectory();
            renderShelf();
            say('The drive is empty.');
        }
    });

    // ---- The cassette deck ----

    const tapeCard = $('tapeCard');
    const tapeTitle = $('tapeTitle');
    const tapeCounter = $('tapeCounter');
    const tapePosition = $('tapePosition');
    const playButton = $('tapePlay');
    let inDeck = null;
    // PLAY goes down by itself when LOAD asks for it.
    let playWhenAsked = false;

    const clockTime = seconds => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, '0')}`;

    function renderDeck() {
        tapeCard.hidden = !deck.tape;
        if (!deck.tape) return;
        tapeTitle.lastChild.textContent = `Tape: ${inDeck?.name ?? 'tape'}`;
        playButton.textContent = deck.playing ? '■ Stop' : '▶ Play';
        playButton.setAttribute('aria-pressed', String(deck.playing));
        const time = `${clockTime(deck.seconds)} of ${clockTime(deck.tape.seconds)}`;
        tapeCounter.textContent = time;
        tapePosition.max = String(Math.floor(deck.tape.seconds));
        tapePosition.value = String(Math.floor(deck.seconds));
        tapePosition.setAttribute('aria-valuetext', time);
    }

    function askedForPlay() {
        for (let at = 0x400; at <= 0x7E8 - PRESS_PLAY_CODES.length; at++) {
            if (PRESS_PLAY_CODES.every((code, offset) => emulator.machine.peek(at + offset) === code)) return true;
        }
        return false;
    }

    let deckShown = '';
    emulator.onFrame(() => {
        if (!deck.tape) return;
        if (playWhenAsked && askedForPlay()) {
            playWhenAsked = false;
            deck.play();
        }
        root.classList.toggle('tape-busy', deck.running);
        const state = `${deck.playing} ${Math.floor(deck.seconds)}`;
        if (state !== deckShown) {
            deckShown = state;
            renderDeck();
        }
    });
    emulator.onMachineReset(() => {
        playWhenAsked = false;
        root.classList.remove('tape-busy');
        renderDeck();
    });

    // Type LOAD on a fresh C64, press PLAY when it asks, then RUN.
    async function runTape() {
        const { tape } = deck;
        if (!tape) return;
        const request = ++runRequest;
        say('Loading from the tape...');
        try {
            await emulator.resetToBasic({ fast: true });
            if (request !== runRequest || deck.tape !== tape) return;
            emulator.takenOver = true;
            deck.rewind();
            playWhenAsked = true;
            emulator.typeText('LOAD\nRUN\n');
            say('');
            showScreen();
            focusScreen();
        } catch (error) {
            if (request !== runRequest) return;
            console.error('Could not load from the tape:', error);
            say(error.message);
        }
    }

    tapeCard.addEventListener('click', event => {
        const action = event.target.closest('[data-tape-action]')?.dataset.tapeAction;
        if (!action) return;
        if (action === 'run') runTape();
        else playWhenAsked = false;
        if (action === 'play') {
            if (deck.playing) deck.stop();
            else deck.play();
        } else if (action === 'rewind') {
            deck.stop();
            deck.rewind();
        } else if (action === 'eject') {
            deck.eject();
            inDeck = null;
            root.classList.remove('tape-busy');
            renderShelf();
            say('The cassette deck is empty.');
        }
        renderDeck();
    });
    tapePosition.addEventListener('input', () => {
        deck.seek(Number(tapePosition.value));
        renderDeck();
    });

    // ---- The cartridge port ----

    // CRT headers usually name the hardware ("EasyFlash") or nothing at all,
    // so the file's own name is the better title.
    let cartName = '';
    let cartId = null;

    function renderCartridge() {
        const cartridge = emulator.machine.cartridge;
        cartCard.hidden = !cartridge;
        if (!cartridge) {
            cartName = '';
            cartId = null;
            return;
        }
        const info = emulator.machine.getCartridgeInfo?.() ?? {};
        const name = cartName || info.name?.trim() || 'Cartridge';
        $('cartTitle').textContent = `Cartridge: ${name}`;
        cartInfo.textContent = [
            info.typeName,
            info.bankCount > 1 ? `${info.bankCount} banks` : '',
            info.totalSize ? `${Math.round(info.totalSize / 1024)} KB` : ''
        ].filter(Boolean).join(' · ');
    }
    emulator.onMachineReset(renderCartridge);

    cartCard.addEventListener('click', event => {
        const action = event.target.closest('[data-cart-action]')?.dataset.cartAction;
        if (action === 'reset') {
            emulator.reset({ keepCartridge: true });
            emulator.takenOver = true;
            focusScreen();
        } else if (action === 'eject') {
            emulator.reset();
            renderShelf();
            say('The cartridge is out. The C64 restarts into BASIC.');
        }
    });

    function plugIn(bytes, name, id) {
        cartName = name.replace(/\.crt$/i, '');
        emulator.loadCrtFile(bytes, name);
        cartId = id;
        emulator.takenOver = true;
        renderCartridge();
        showScreen();
        focusScreen();
    }

    // ---- Inserting files ----

    //
    // Put a file where it belongs: a disk in the drive, a program on a disk of
    // its own, a tape recording in the deck, a cartridge in the port. With
    // autostart, run it. Throws, leaving the C64 and the shelf alone, if it
    // cannot be used.
    //
    async function insert({ name, kind, bytes }, { autostart = false, id = undefined } = {}) {
        const image = openMedia({ name, kind, bytes });
        if (id === undefined) id = await shelf.add({ name, kind, bytes });
        if (kind === 'crt') {
            plugIn(bytes, name, id);
            say(`${name} is plugged in.`);
            renderShelf();
            return;
        }
        if (kind === 'tap') {
            deck.insert(image);
            inDeck = { name, id };
            renderDeck();
            renderShelf();
            // A game asking for its next side reads it from here.
            if (autostart) await runTape();
            else say(`${name} is in the cassette deck.`);
            return;
        }
        if (kind === 'prg' || kind === 'p00') {
            mount(image, { name, kind: 'prg', id: null });
            inDrive.id = id;
            if (autostart) await runFile(image.directory()[0]);
            else say(`${name} is in the drive, on a disk of its own.`);
            return;
        }
        mount(image, { name, kind, id });
        if (autostart) await runFile(null);
        else say(`${name} is in drive 8. Run a program from its directory.`);
    }

    //
    // The things to insert in a file: itself, or what a .zip holds, best
    // first. One that cannot be read has an error, and comes last.
    //
    async function unpack({ name, bytes, error }) {
        if (error) throw error;
        const kind = detectMedia(name, bytes);
        if (kind !== 'zip') return [asDisk({ name, kind, bytes })];
        const entries = joinZipcodes(await unzip(bytes));
        const usable = entries
            .map(entry => ({ ...entry, name: entry.name.split(/[/\\]/).pop(), kind: detectMedia(entry.name, entry.bytes) }))
            .filter(entry => entry.error || (entry.kind && entry.kind !== 'zip'))
            .map(entry => {
                try {
                    return asDisk(entry);
                } catch (problem) {
                    return { name: entry.name, error: problem };
                }
            });
        if (usable.length === 0) {
            const format = entries.map(entry => unsupportedFormat(entry.name, entry.bytes)).find(Boolean);
            throw new Error(format ? `it holds ${format}, which this C64 cannot use`
                : 'it holds no disks, tapes, programs or cartridges');
        }
        const place = item => (item.error ? INSERT_ORDER.length : INSERT_ORDER.indexOf(item.kind));
        return usable.sort((a, b) => place(a) - place(b));
    }

    // The bytes of a dropped file, or the error reading them.
    async function readDropped(file) {
        try {
            return { name: file.name, bytes: new Uint8Array(await file.arrayBuffer()) };
        } catch (error) {
            return { name: file.name, error };
        }
    }

    function cannotUse(name, error) {
        console.error(`Could not use ${name}:`, error);
        return `Could not use ${name}: ${error.message.replace(/\.$/, '')}.`;
    }

    //
    // Files from a drop or the file picker. The first usable one goes in and
    // the rest go on the shelf; one that cannot be used does not stop them.
    // @returns {Promise<boolean>} Whether anything was inserted
    //
    async function insertFiles(files, { autostart = false } = {}) {
        let inserted = false;
        const problems = [];
        // A zipcode disk is four files, which only mean anything together.
        for (const file of joinZipcodes(await Promise.all([...files].map(readDropped)))) {
            let items = [];
            try {
                items = await unpack(file);
            } catch (error) {
                problems.push(cannotUse(file.name, error));
            }
            for (const item of items) {
                try {
                    if (item.error) throw item.error;
                    if (!inserted) {
                        await insert(item, { autostart });
                        inserted = true;
                    } else {
                        openMedia(item);
                        await shelf.add(item);
                    }
                } catch (error) {
                    problems.push(cannotUse(item.name, error));
                }
            }
        }
        if (problems.length) say([inserted ? status.textContent : '', ...problems].filter(Boolean).join(' '));
        renderShelf();
        return inserted;
    }

    $('loadOpen').addEventListener('click', () => picker.click());
    picker.addEventListener('change', () => {
        const files = [...picker.files];
        picker.value = '';
        if (files.length) insertFiles(files);
    });
    drop.addEventListener('dragover', event => {
        if (![...(event.dataTransfer?.types ?? [])].includes('Files')) return;
        event.preventDefault();
        drop.classList.add('drag-over');
    });
    drop.addEventListener('dragleave', () => drop.classList.remove('drag-over'));
    drop.addEventListener('drop', event => {
        event.preventDefault();
        drop.classList.remove('drag-over');
        insertFiles([...event.dataTransfer.files]);
    });

    // ---- The shelf ----

    async function renderShelf() {
        const items = await shelf.list();
        const current = new Set([inDrive?.id, inDeck?.id, cartId].filter(id => id != null));
        const rows = [];
        if (demoDiskUrl) rows.push(shelfRow({ id: 'demo', name: '64READY.D64', kind: 'd64', builtIn: true }, current));
        for (const item of items) rows.push(shelfRow(item, current));
        shelfList.replaceChildren(...rows);
        shelfNote.textContent = !shelf.available
            ? 'This browser is not keeping files, so the shelf is empty after you leave.'
            : items.length ? '' : 'Files you open stay here, in this browser, so you can come back to them.';
    }

    function shelfRow(item, current) {
        const row = document.createElement('li');
        row.className = 'shelf-item';
        const isCurrent = item.builtIn ? inDrive?.kind === 'demo' : current.has(item.id);
        row.classList.toggle('current', isCurrent);
        const open = document.createElement('button');
        open.type = 'button';
        open.className = 'shelf-open';
        open.title = item.kind === 'crt' ? `Plug ${item.name} in`
            : `Put ${item.name} in the ${item.kind === 'tap' ? 'cassette deck' : 'drive'}`;
        const name = document.createElement('span');
        name.className = 'shelf-name';
        name.textContent = item.name;
        const kind = document.createElement('span');
        kind.className = 'shelf-kind';
        kind.textContent = item.builtIn ? 'Disk · the site\'s games and BASIC programs'
            : `${KIND_NAMES[item.kind] ?? item.kind}${item.size ? ` · ${Math.ceil(item.size / 1024)} KB` : ''}`;
        open.append(name, kind);
        open.addEventListener('click', () => (item.builtIn ? insertDemoDisk() : reopen(item.id)));
        row.append(open);
        if (!item.builtIn) {
            const forget = document.createElement('button');
            forget.type = 'button';
            forget.className = 'shelf-forget';
            forget.textContent = '✕';
            forget.title = `Forget ${item.name}`;
            forget.setAttribute('aria-label', `Forget ${item.name}`);
            forget.addEventListener('click', async () => {
                await shelf.remove(item.id).catch(() => {});
                renderShelf();
            });
            row.append(forget);
        }
        return row;
    }

    async function reopen(id) {
        // It may be the disk in the drive, with something just saved on it.
        await flushSave();
        const item = await shelf.get(id).catch(() => null);
        if (!item) {
            say('That file is no longer on the shelf.');
            renderShelf();
            return;
        }
        await shelf.touch(id).catch(() => {});
        try {
            await insert(item, { id });
        } catch (error) {
            say(cannotUse(item.name, error));
        }
        renderShelf();
    }

    async function insertDemoDisk() {
        try {
            const response = await fetch(demoDiskUrl);
            if (!response.ok) throw new Error(`HTTP ${response.status}`);
            const bytes = new Uint8Array(await response.arrayBuffer());
            mount(D64Image.fromBytes(bytes), { name: '64ready.d64', kind: 'd64', id: null });
            inDrive.kind = 'demo';
            storage.remove(DRIVE_PREFERENCE);
            say('The 64READY disk is in drive 8: its games and BASIC programs, ready to load.');
            renderShelf();
        } catch (error) {
            console.error('Could not fetch the 64READY disk:', error);
            say('Could not fetch the 64READY disk. Please try again.');
        }
    }

    // ---- Machine settings ----

    const videoButtons = [...document.querySelectorAll('[data-video]')];
    const sidButtons = [...document.querySelectorAll('[data-sid]')];
    const warpBox = $('warpLoading');

    function renderSettings() {
        const ntsc = emulator.machine.videoStandard === 'ntsc';
        for (const button of videoButtons) {
            button.setAttribute('aria-pressed', String((button.dataset.video === 'ntsc') === ntsc));
            if (button.dataset.video === 'ntsc') button.disabled = !emulator.machine.setVideoStandard;
        }
        const model = emulator.machine.sid.getChipModel() === ChipModel.MOS8580 ? '8580' : '6581';
        for (const button of sidButtons) button.setAttribute('aria-pressed', String(button.dataset.sid === model));
        warpBox.checked = warp;
    }

    for (const button of videoButtons) {
        button.addEventListener('click', () => {
            const standard = button.dataset.video;
            if (!emulator.machine.setVideoStandard || emulator.machine.videoStandard === standard) return;
            emulator.machine.setVideoStandard(standard);
            // The KERNAL works out PAL or NTSC as it starts.
            emulator.reset({ keepCartridge: !!emulator.machine.cartridge });
            say(`The C64 restarted as a${standard === 'ntsc' ? 'n NTSC' : ' PAL'} machine.`);
            renderSettings();
        });
    }
    for (const button of sidButtons) {
        button.addEventListener('click', () => {
            emulator.machine.sid.setChipModel(button.dataset.sid === '8580' ? ChipModel.MOS8580 : ChipModel.MOS6581);
            renderSettings();
        });
    }
    warpBox.addEventListener('change', () => {
        warp = warpBox.checked;
        storage.set(WARP_PREFERENCE, warp ? 'on' : 'off');
    });

    // ---- Opening ----

    // The disk left in the drive last time goes back in.
    async function init() {
        renderSettings();
        renderCartridge();
        const id = Number(storage.get(DRIVE_PREFERENCE));
        if (id && shelf.available) {
            const item = await shelf.get(id).catch(() => null);
            if (item && DISK_IMAGES[item.kind]) {
                try {
                    mount(openMedia(item), { name: item.name, kind: item.kind, id });
                } catch {
                    storage.remove(DRIVE_PREFERENCE);
                }
            }
        }
        renderDirectory();
        renderDeck();
        await renderShelf();
    }

    return {
        name: 'load',
        editor: null,
        init,
        insert,
        insertFiles,
        runFile,
        runTape,
        activate() {
            renderSettings();
            renderCartridge();
            renderShelf();
        },
        deactivate() {
            flushSave();
        }
    };
}
