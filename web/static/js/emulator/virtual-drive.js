//
// @fileoverview Virtual 1541 disk drive at the KERNAL level
// @module emulator/virtual-drive
//
// A 1541 is a computer of its own on the serial bus. Rather than emulate
// it, this drive stands in for the eight KERNAL routines every disk access
// goes through (TALK, LISTEN, SECOND, TKSA, CIOUT, ACPTR, UNTLK, UNLSN) and
// answers as a 1541 would. Everything above them is the real KERNAL and
// BASIC, so LOAD, SAVE, OPEN/CLOSE, GET#, PRINT#, INPUT#, LOAD"$" and the
// command channel print the C64's own messages and errors. Programs that
// drive the bus themselves (fastloaders, M-W/M-E drive code) do not work:
// there is no 1541 CPU here to run their code.
//
// Usage:
//   const drive = new VirtualDrive();        // device 8
//   drive.attach(machine);                  // installs the KERNAL traps
//   drive.mount(D64Image.fromBytes(bytes));  // or a T64Image, read-only
//   drive.onChange = (image) => queueSave(image.toBytes());
//
// Signals for the page:
// - drive.activity counts bytes moved over the bus. Compare it with the
//   value seen on the previous frame: a change means the drive is busy
//   (light its LED, run at turbo speed while it loads).
// - drive.ledOn is true while a file is open, when a real 1541's LED is lit.
// - drive.errorCode / drive.status hold the command channel's message;
//   a real drive flashes its LED while the code is 20 or more (except 73).
//
// The KERNAL keeps the bus status in ST ($90): the replaced routines OR in
// bit 7 (device not present), bit 6 (EOI, last byte), bit 1 (read timeout,
// which LOAD reports as ?FILE NOT FOUND). LOAD, OPEN, CHKIN and CHKOUT clear
// ST before they start; the routines themselves never do.
//

import { FLAG_C, FLAG_I, FLAG_N, FLAG_Z } from './mos6510.js';
import { rom_kernal } from './roms.js';
import { DiskError, dosStatusText } from './disk-image.js';

// Entry points of the KERNAL's serial-bus routines (KERNAL 901227-03)
const IEC_TALK = 0xED09;
const IEC_LISTEN = 0xED0C;
const IEC_SECOND = 0xEDB9;
const IEC_TKSA = 0xEDC7;
const IEC_CIOUT = 0xEDDD;
const IEC_UNTLK = 0xEDEF;
const IEC_UNLSN = 0xEDFE;
const IEC_ACPTR = 0xEE13;

// The first two bytes of each routine. A replacement KERNAL (JiffyDOS...)
// puts other code at these addresses, which the traps would wreck.
const IEC_SIGNATURES = [
    [IEC_TALK, 0x09, 0x40], [IEC_LISTEN, 0x09, 0x20], [IEC_SECOND, 0x85, 0x95],
    [IEC_TKSA, 0x85, 0x95], [IEC_CIOUT, 0x24, 0x94], [IEC_UNTLK, 0x78, 0x20],
    [IEC_UNLSN, 0xA9, 0x3F], [IEC_ACPTR, 0x78, 0xA9],
];

// KERNAL zero page
const IEC_STATUS = 0x90;          // ST
const IEC_BYTE_BUFFERED = 0x94;   // bit 7: CIOUT is holding the byte in $95
const IEC_BUFFERED_BYTE = 0x95;
const IEC_RECEIVED_BYTE = 0xA4;   // ACPTR assembles its byte here

const ST_READ_TIMEOUT = 0x02;
const ST_EOI = 0x40;
const ST_DEVICE_NOT_PRESENT = 0x80;

// What the secondary address after LISTEN asks for
const SA_DATA = 0x60;
const SA_CLOSE = 0xE0;
const SA_OPEN = 0xF0;

// Each replaced routine costs a little under one raster line, so a trap can
// never carry runFrame across two lines at once (it would skip rendering
// the first and any raster interrupt due on it). A real 1541 takes about a
// millisecond a byte; this is a fast drive.
const IEC_TRAP_CYCLES = 60;

// DOS 2.6's command buffer, which also holds file names: longer is 32, SYNTAX ERROR
const IEC_COMMAND_LIMIT = 42;

const IEC_CR = 0x0D;
const IEC_FILE_TYPES = { S: 'SEQ', P: 'PRG', U: 'USR', L: 'REL', D: 'DEL' };

function kernalHasStockSerialRoutines() {
    return IEC_SIGNATURES.every(([address, first, second]) =>
        rom_kernal[address - 0xE000] === first && rom_kernal[address - 0xE000 + 1] === second);
}

function orStatus(machine, bits) {
    machine.write(IEC_STATUS, machine.read(IEC_STATUS) | bits);
}

function splitAtCommas(bytes) {
    const parts = [];
    let start = 0;
    for (let i = 0; i <= bytes.length; i++) {
        if (i === bytes.length || bytes[i] === 0x2C) {
            parts.push(bytes.subarray(start, i));
            start = i + 1;
        }
    }
    return parts;
}

// "0:NAME" -> "NAME": this is a one-drive unit, so drive numbers are ignored.
function stripDrivePrefix(bytes) {
    const colon = bytes.indexOf(0x3A);
    return colon >= 0 && colon <= 1 ? bytes.subarray(colon + 1) : bytes;
}

function argumentsAfterColon(command) {
    const colon = command.indexOf(0x3A);
    if (colon < 0) throw new DiskError(34);
    return command.subarray(colon + 1);
}

//
// "@0:NAME,S,W" -> { replace, name, type, mode }. Fields after the name
// give the type (S, P, U, L for REL, D) and the mode (R, W, A, M).
//
function parseFileSpec(bytes) {
    const replace = bytes[0] === 0x40;
    let start = replace ? 1 : 0;
    const colon = bytes.indexOf(0x3A, start);
    if (colon >= 0) start = colon + 1;
    const fields = splitAtCommas(bytes.subarray(start));
    let type = null;
    let mode = null;
    for (const field of fields.slice(1)) {
        const letter = String.fromCharCode(field[0] ?? 0);
        if ('RWAM'.includes(letter)) mode = letter;
        else if (IEC_FILE_TYPES[letter]) type = IEC_FILE_TYPES[letter];
    }
    return { replace, name: fields[0], type, mode };
}

export class VirtualDrive {
    //
    // @param {Object} [options] - { device: 8 }
    //
    constructor({ device = 8 } = {}) {
        this.device = device;
        this.image = null;
        this.readOnly = false;
        // Called with the image after the drive changed it (a SAVE, a
        // scratch...). It runs inside the emulation: keep it short.
        this.onChange = null;
        this.activity = 0;
        this.machine = null;
        // The CPU's trap hook (see MOS6510.step): only the eight entry
        // points get as far as serviceTrap().
        this.trap = (cpu) => cpu.PC >= IEC_TALK && cpu.PC <= IEC_ACPTR && this.serviceTrap(cpu);
        this.reset();
    }

    //
    // What the C64's reset line does to a 1541: open files are dropped
    // (data not yet closed is lost) and the error channel reports the DOS
    // version. The disk stays in.
    //
    reset() {
        this.channels = new Array(15).fill(null);
        this.listening = false;
        this.talking = false;
        this.listenChannel = 0;
        this.listenCommand = 0;   // SA_OPEN or SA_DATA while bytes have somewhere to go
        this.talkChannel = 0;
        this.received = [];
        this.chosen = null;
        this.setError(73);
    }

    //
    // Insert a disk. A T64 (or readOnly) is write-protected: writes fail
    // with 26, WRITE PROTECT ON. Files open on the old disk are dropped.
    // @param {D64Image|T64Image} image
    //
    mount(image, { readOnly = false } = {}) {
        if (!image || typeof image.directory !== 'function') {
            throw new TypeError('mount() expects a D64Image or a T64Image');
        }
        this.channels.fill(null);
        this.chosen = null;
        this.image = image;
        this.readOnly = readOnly || !image.writable;
    }

    eject() {
        this.channels.fill(null);
        this.chosen = null;
        this.image = null;
        this.readOnly = false;
    }

    //
    // Have the next LOAD of exactly `name` read `entry`, whatever DOS would
    // make of that name: a comma, a colon, a leading $ or a wildcard in it
    // would otherwise name something else. The next LOAD, a reset or another
    // disk ends the arrangement.
    // @param {Uint8Array} name - The name as LOAD will send it
    // @param {Object} entry - From the image's directory()
    //
    chooseFile(name, entry) {
        this.chosen = { name: Uint8Array.from(name), entry };
    }

    attach(machine) {
        if (!kernalHasStockSerialRoutines()) {
            throw new Error("The virtual drive needs the stock KERNAL's serial routines");
        }
        this.detach();
        machine.attachDrive(this);
        this.machine = machine;
    }

    detach() {
        if (this.machine && this.machine.drive === this) this.machine.detachDrive();
        this.machine = null;
    }

    // The command channel's message, e.g. "62,FILE NOT FOUND,00,00"
    get status() {
        return this.statusText;
    }

    get errorCode() {
        return this.error;
    }

    get ledOn() {
        return this.channels.some((channel) => channel !== null);
    }

    setError(code, track = 0, sector = 0) {
        this.error = code;
        this.statusText = dosStatusText(code, track, sector);
        this.statusBytes = Uint8Array.from([...this.statusText, '\r'].map((c) => c.charCodeAt(0)));
        this.statusPosition = 0;
    }

    // ------------------------------------------------------------------------
    // The replaced KERNAL routines
    // ------------------------------------------------------------------------

    //
    // Carry out the routine at PC if it is one of the eight and the KERNAL
    // ROM is what the CPU sees there: a program that banks the KERNAL out
    // may run its own code at these addresses.
    // @returns {boolean} True when the routine was replaced
    //
    serviceTrap(cpu) {
        const pc = cpu.PC;
        switch (pc) {
            case IEC_TALK: case IEC_LISTEN: case IEC_SECOND: case IEC_TKSA:
            case IEC_CIOUT: case IEC_UNTLK: case IEC_UNLSN: case IEC_ACPTR:
                break;
            default:
                return false;
        }
        const machine = cpu.bus;
        if (!machine.isKernalMapped(pc)) return false;

        switch (pc) {
            case IEC_TALK: this.talk(machine, cpu.A); break;
            case IEC_LISTEN: this.listen(machine, cpu.A); break;
            case IEC_SECOND: this.second(machine, cpu.A); break;
            case IEC_TKSA: this.tksa(machine, cpu.A); break;
            case IEC_CIOUT: this.ciout(machine, cpu.A); break;
            case IEC_UNTLK: this.untalk(machine); break;
            case IEC_UNLSN: this.unlisten(machine); break;
            case IEC_ACPTR: {
                const byte = this.acptr(machine);
                machine.write(IEC_RECEIVED_BYTE, byte);
                cpu.A = byte;
                cpu.P = (cpu.P & ~(FLAG_N | FLAG_Z)) | (byte & FLAG_N) | (byte === 0 ? FLAG_Z : 0);
                break;
            }
        }

        // Leave as the routine's own RTS would: carry clear, and interrupts
        // enabled again by the CLI they all end with (except CIOUT, whose
        // usual path only buffers the byte).
        const low = cpu.pop();
        const high = cpu.pop();
        cpu.PC = (((high << 8) | low) + 1) & 0xFFFF;
        cpu.P &= ~FLAG_C;
        if (pc !== IEC_CIOUT) cpu.P &= ~FLAG_I;
        cpu.cycles += IEC_TRAP_CYCLES;
        return true;
    }

    // LISTEN and TALK address one device. Any of them ends what this drive
    // was doing for the previous command.
    listen(machine, device) {
        this.flushBufferedByte(machine);
        this.endListening();
        this.talking = false;
        this.listening = (device & 0x1F) === this.device;
        if (!this.listening) orStatus(machine, ST_DEVICE_NOT_PRESENT);
    }

    talk(machine, device) {
        this.flushBufferedByte(machine);
        this.endListening();
        this.listening = false;
        this.talking = (device & 0x1F) === this.device;
        if (!this.talking) orStatus(machine, ST_DEVICE_NOT_PRESENT);
    }

    // The secondary address after LISTEN: $Fn opens channel n (a name
    // follows), $En closes it, $6n sends it data.
    second(machine, address) {
        if (!this.listening) {
            orStatus(machine, ST_DEVICE_NOT_PRESENT);
            return;
        }
        this.endListening();
        this.listenChannel = address & 0x0F;
        this.received.length = 0;
        const command = address & 0xF0;
        if (command === SA_CLOSE) {
            this.closeChannel(this.listenChannel);
        } else if (command === SA_OPEN || command === SA_DATA) {
            this.listenCommand = command;
        }
    }

    tksa(machine, address) {
        if (!this.talking) {
            orStatus(machine, ST_DEVICE_NOT_PRESENT);
            return;
        }
        this.talkChannel = address & 0x0F;
    }

    ciout(machine, byte) {
        if (!this.listening) {
            orStatus(machine, ST_DEVICE_NOT_PRESENT);
            return;
        }
        this.receive(byte);
    }

    unlisten(machine) {
        this.flushBufferedByte(machine);
        this.endListening();
        this.listening = false;
    }

    untalk(machine) {
        this.flushBufferedByte(machine);
        this.talking = false;
    }

    //
    // The next byte of the channel being read. With nothing to send (no
    // such file, or all of it sent) the C64 times out: ST gets EOI and read
    // timeout, and the byte returned is a carriage return.
    //
    acptr(machine) {
        if (this.talking && this.talkChannel === 15) return this.sendStatusByte(machine);
        const channel = this.talking ? this.channels[this.talkChannel] : null;
        if (!channel || !channel.data || channel.position >= channel.data.length) {
            orStatus(machine, ST_EOI | ST_READ_TIMEOUT);
            return IEC_CR;
        }
        this.activity++;
        const byte = channel.data[channel.position++];
        if (channel.position === channel.data.length) orStatus(machine, ST_EOI);
        return byte;
    }

    // The command channel sends its message once, EOI on the closing CR,
    // and then reads 00, OK,00,00, as DOS clears it.
    sendStatusByte(machine) {
        this.activity++;
        const byte = this.statusBytes[this.statusPosition++];
        if (this.statusPosition >= this.statusBytes.length) {
            orStatus(machine, ST_EOI);
            this.setError(0);
        }
        return byte;
    }

    //
    // The real CIOUT holds each byte back until the next call so that it can
    // send the last one with EOI; the replacement delivers bytes at once and
    // leaves $94 clear. A byte held from before the drive was attached is
    // sent as the real routines would.
    //
    flushBufferedByte(machine) {
        const flags = machine.read(IEC_BYTE_BUFFERED);
        if (!(flags & 0x80)) return;
        machine.write(IEC_BYTE_BUFFERED, flags & 0x7F);
        if (this.listening) this.receive(machine.read(IEC_BUFFERED_BYTE));
    }

    receive(byte) {
        this.activity++;
        if (this.listenCommand === SA_OPEN || (this.listenCommand === SA_DATA && this.listenChannel === 15)) {
            // One byte past the limit is enough to report it as too long.
            if (this.received.length <= IEC_COMMAND_LIMIT) this.received.push(byte);
        } else if (this.listenCommand === SA_DATA) {
            // Data for a channel that failed to open is dropped and its
            // error kept: a SAVE over an existing file still reports 63.
            const channel = this.channels[this.listenChannel];
            if (channel && channel.written) channel.written.push(byte);
        }
    }

    // A 1541 acts on a file name or a command once the C64 has finished
    // sending it: at UNLISTEN, or when another command interrupts.
    endListening() {
        const command = this.listenCommand;
        this.listenCommand = 0;
        if (command !== SA_OPEN && (command !== SA_DATA || this.listenChannel !== 15)) return;
        const bytes = Uint8Array.from(this.received);
        this.received.length = 0;
        if (command === SA_OPEN) this.open(this.listenChannel, bytes);
        else if (bytes.length) this.execute(bytes);
    }

    // ------------------------------------------------------------------------
    // DOS: files
    // ------------------------------------------------------------------------

    //
    // OPEN with a name, which is also how LOAD and SAVE start: channel 0
    // reads (LOAD), 1 writes (SAVE), 2-14 take ",type,mode" after the name,
    // and 15 runs the name as a command.
    //
    open(number, name) {
        let end = name.length;
        while (end > 0 && name[end - 1] === IEC_CR) end--;
        name = name.subarray(0, end);
        if (number === 15) {
            this.execute(name);
            return;
        }
        this.closeChannel(number);
        this.setError(0);
        try {
            if (name.length > IEC_COMMAND_LIMIT) throw new DiskError(32);
            if (name.length === 0) throw new DiskError(34);
            if (!this.image) throw new DiskError(74);
            if (number === 0 && this.chosen) {
                const { name: expected, entry } = this.chosen;
                this.chosen = null;
                if (name.length === expected.length && name.every((byte, i) => byte === expected[i])) {
                    this.channels[number] = { data: this.image.readFile(entry), position: 0 };
                    return;
                }
            }
            if (name[0] === 0x24) {
                this.channels[number] = { data: this.directoryFile(number, name.subarray(1)), position: 0 };
                return;
            }
            // Direct-access buffers ("#") need a 1541's RAM and block commands.
            if (name[0] === 0x23) throw new DiskError(70);
            const spec = parseFileSpec(name);
            const mode = number === 0 ? 'R' : number === 1 ? 'W' : spec.mode ?? 'R';
            if (mode === 'W') this.channels[number] = this.openForWrite(number, spec);
            else if (mode === 'A') this.channels[number] = this.openForAppend(spec);
            else this.channels[number] = this.openForRead(number, spec, mode === 'M');
        } catch (error) {
            this.fail(error);
        }
    }

    //
    // "$", "$0", "$:A*" or "$0:A*,B*=P". On channel 0 (LOAD"$") this is the
    // BASIC listing; any other channel reads the directory's raw blocks as a
    // file, as a 1541 does.
    //
    directoryFile(number, rest) {
        let filter = rest;
        if (filter[0] >= 0x30 && filter[0] <= 0x39) filter = filter.subarray(1);
        if (filter[0] === 0x3A) filter = filter.subarray(1);
        if (number !== 0 && typeof this.image.rawDirectory === 'function') return this.image.rawDirectory();
        return this.image.directoryProgram(filter);
    }

    //
    // LOAD reads any type of file unless the name says which (",S"); LOAD"*"
    // looks for the first program file, as DOS does after a reset. An
    // unclosed file (* in the listing) opens only in M mode.
    //
    openForRead(number, spec, modify) {
        const firstProgram = number === 0 && spec.name[0] === 0x2A;
        const entry = this.image.findFile(spec.name, { type: firstProgram ? 'PRG' : null });
        if (!entry) throw new DiskError(62);
        if (spec.type && entry.type !== spec.type) throw new DiskError(64);
        if (!entry.closed && !modify) throw new DiskError(60);
        return { data: this.image.readFile(entry), position: 0 };
    }

    // The file is written when the channel closes. Errors a 1541 reports at
    // OPEN (63, FILE EXISTS without @) are reported here, and the data dropped.
    openForWrite(number, spec) {
        this.requireWritableDisk();
        const name = spec.name.subarray(0, 16);
        if (name.length === 0) throw new DiskError(34);
        if (name.includes(0x2A) || name.includes(0x3F)) throw new DiskError(33);
        const existing = this.image.findFile(name, { includeDel: true });
        const type = spec.type ?? (number === 1 ? 'PRG' : existing ? existing.type : 'SEQ');
        if (existing && existing.closed) {
            if (!spec.replace) throw new DiskError(63);
            if (existing.type !== type) throw new DiskError(64);
        }
        if (type !== 'PRG' && type !== 'SEQ' && type !== 'USR') throw new DiskError(64);
        return { written: [], name, type, replace: spec.replace };
    }

    openForAppend(spec) {
        this.requireWritableDisk();
        const entry = this.image.findFile(spec.name);
        if (!entry) throw new DiskError(62);
        if (spec.type && entry.type !== spec.type) throw new DiskError(64);
        if (!entry.closed) throw new DiskError(60);
        return { written: Array.from(this.image.readFile(entry)), name: entry.name, type: entry.type, replace: true };
    }

    // CLOSE. Closing the command channel closes every file, as on a 1541.
    closeChannel(number) {
        if (number === 15) {
            for (let n = 0; n < 15; n++) this.closeChannel(n);
            return;
        }
        const channel = this.channels[number];
        this.channels[number] = null;
        if (!channel || !channel.written) return;
        try {
            this.requireWritableDisk();
            this.image.writeFile(channel.name, Uint8Array.from(channel.written), channel.type,
                { replace: channel.replace });
            this.changed();
        } catch (error) {
            this.fail(error);
        }
    }

    // ------------------------------------------------------------------------
    // DOS: commands on channel 15
    // ------------------------------------------------------------------------

    //
    // A command sent with PRINT#15 or as the name in OPEN 15,8,15,"...".
    // Only the first letter counts ("SCRATCH0:X" is "S0:X"). Anything not
    // supported, which includes the block (B-, U1/U2) and memory (M-)
    // commands that need a 1541's RAM, is 31, SYNTAX ERROR.
    //
    execute(command) {
        let end = command.length;
        while (end > 0 && command[end - 1] === IEC_CR) end--;
        command = command.subarray(0, end);
        this.setError(0);
        if (command.length === 0) return;
        try {
            if (command.length > IEC_COMMAND_LIMIT) throw new DiskError(32);
            switch (command[0]) {
                case 0x49:   // I: initialize
                    this.requireDisk();
                    break;
                case 0x56:   // V: validate
                    this.requireWritableDisk();
                    this.image.validate();
                    this.changed();
                    break;
                case 0x55:   // U: user commands; UJ (or U:) resets, as does UI (U9)
                    if (![0x4A, 0x3A, 0x49, 0x39].includes(command[1])) throw new DiskError(31);
                    this.reset();
                    break;
                case 0x53:
                    this.scratchCommand(command);
                    break;
                case 0x52:
                    this.renameCommand(command);
                    break;
                case 0x4E:
                    this.newCommand(command);
                    break;
                case 0x43:
                    this.copyCommand(command);
                    break;
                default:
                    throw new DiskError(31);
            }
        } catch (error) {
            this.fail(error);
        }
    }

    // S:pattern[,pattern...]
    scratchCommand(command) {
        const patterns = splitAtCommas(argumentsAfterColon(command)).map(stripDrivePrefix);
        this.requireWritableDisk();
        const count = this.image.scratch(patterns);
        this.setError(1, count, 0);
        if (count) this.changed();
    }

    // R:new=old
    renameCommand(command) {
        const args = argumentsAfterColon(command);
        const equals = args.indexOf(0x3D);
        if (equals < 0) throw new DiskError(34);
        this.requireWritableDisk();
        this.image.rename(stripDrivePrefix(args.subarray(0, equals)), stripDrivePrefix(args.subarray(equals + 1)));
        this.changed();
    }

    // N:name,id formats; N:name without an ID only clears the directory.
    newCommand(command) {
        const args = argumentsAfterColon(command);
        const comma = args.indexOf(0x2C);
        const name = comma >= 0 ? args.subarray(0, comma) : args;
        if (name.length === 0) throw new DiskError(34);
        this.requireWritableDisk();
        this.image.format(name, comma >= 0 ? args.subarray(comma + 1) : null);
        this.changed();
    }

    // C:new=old[,old...] copies, joining several files into one.
    copyCommand(command) {
        const args = argumentsAfterColon(command);
        const equals = args.indexOf(0x3D);
        if (equals < 0) throw new DiskError(34);
        this.requireWritableDisk();
        const sources = splitAtCommas(args.subarray(equals + 1)).map((pattern) => {
            const entry = this.image.findFile(stripDrivePrefix(pattern));
            if (!entry) throw new DiskError(62);
            return entry;
        });
        const parts = sources.map((entry) => this.image.readFile(entry));
        const data = new Uint8Array(parts.reduce((length, part) => length + part.length, 0));
        let position = 0;
        for (const part of parts) {
            data.set(part, position);
            position += part.length;
        }
        this.image.writeFile(stripDrivePrefix(args.subarray(0, equals)), data, sources[0].type);
        this.changed();
    }

    // ------------------------------------------------------------------------

    requireDisk() {
        if (!this.image) throw new DiskError(74);
    }

    requireWritableDisk() {
        this.requireDisk();
        if (this.readOnly || !this.image.writable) throw new DiskError(26);
    }

    // Errors land on the command channel, never in the emulation loop.
    fail(error) {
        if (error instanceof DiskError) {
            this.setError(error.code, error.track, error.sector);
            return;
        }
        console.error('Virtual drive failed:', error);
        this.setError(71);
    }

    changed() {
        if (typeof this.onChange !== 'function') return;
        try {
            this.onChange(this.image);
        } catch (error) {
            console.error('Virtual drive onChange failed:', error);
        }
    }
}
