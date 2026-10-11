//
// @fileoverview Datasette: a cassette deck playing .tap recordings
// @module emulator/datasette
//
// A .tap file is a recording of the signal on a C64 tape: how long each pulse
// lasts, in CPU cycles. The deck plays the pulses to the C64 as a real one
// does, so the KERNAL's LOAD, fast loaders and games that load level by level
// all read it with their own code. Four lines join the two:
//
// - READ: each pulse ends in a falling edge on CIA 1's FLAG pin.
// - SENSE: port $01 bit 4 is low while PLAY is down.
// - MOTOR: port $01 bit 5, driven low, turns the tape.
// - WRITE is not connected: SAVE writes to nothing.
//
// The KERNAL starts the motor by itself when it sees PLAY go down at READY,
// so press PLAY after LOAD, as its message says, or the tape runs past the
// start of the program.
//
// Usage:
//   const deck = new Datasette();
//   deck.attach(machine);
//   deck.insert(TapImage.fromBytes(bytes));
//   deck.play();
//

const TAP_SIGNATURE = 'C64-TAPE-RAW';
const TAP_HEADER_BYTES = 20;
const TAP_MAX_BYTES = 8 * 1024 * 1024;
// A version 0 recording only says that a pulse was longer than it can count.
const TAP_LONG_PULSE = 20000;
const TAP_CYCLES_PER_SECOND = 985248;
// The tape takes about 30 ms to stop when the motor is switched off. Loaders
// that switch it briefly rely on not losing their place.
const MOTOR_RUN_ON_CYCLES = 32000;
// About a quarter of a second of pulses that no program looked at.
const UNHEARD_PULSES = 400;

export class TapImage {
    //
    // @param {Uint8Array} bytes - A .tap file, version 0 or 1. The length in
    //   its header is often wrong, so its data runs to the end of the file.
    //
    static fromBytes(bytes) {
        for (let i = 0; i < TAP_SIGNATURE.length; i++) {
            if (bytes[i] !== TAP_SIGNATURE.charCodeAt(i)) throw new Error('it is not a TAP tape recording');
        }
        const version = bytes[12];
        if (version > 1 || bytes[13] > 1) throw new Error('it is a tape for another Commodore computer');
        if (bytes.length > TAP_MAX_BYTES) throw new Error('it is too long to be a C64 tape');
        const pulses = new Uint32Array(Math.max(0, bytes.length - TAP_HEADER_BYTES));
        let count = 0;
        let cycles = 0;
        for (let at = TAP_HEADER_BYTES; at < bytes.length; at++) {
            let pulse = bytes[at] * 8;
            if (pulse === 0 && version === 0) {
                pulse = TAP_LONG_PULSE;
            } else if (pulse === 0) {
                if (at + 3 >= bytes.length) break;
                pulse = bytes[at + 1] | (bytes[at + 2] << 8) | (bytes[at + 3] << 16);
                at += 3;
            }
            pulses[count++] = pulse;
            cycles += pulse;
        }
        if (count === 0) throw new Error('there is nothing on the tape');
        return new TapImage(pulses.slice(0, count), cycles);
    }

    constructor(pulses, cycles) {
        this.pulses = pulses;
        this.cycles = cycles;
    }

    get seconds() {
        return this.cycles / TAP_CYCLES_PER_SECOND;
    }
}

export class Datasette {
    constructor() {
        this.machine = null;
        this.tape = null;
        this.playing = false;
        this.motor = false;
        // Whether the tape is moving: the machine clocks the deck only then.
        this.running = false;
        this.runOn = 0;
        this.unheard = 0;
        this.rewind();
    }

    attach(machine) {
        this.machine = machine;
        machine.attachDatasette(this);
    }

    insert(tape) {
        this.stop();
        this.tape = tape;
        this.rewind();
    }

    eject() {
        this.insert(null);
    }

    play() {
        if (!this.tape || this.index >= this.tape.pulses.length) return;
        this.playing = true;
        this.running = this.motor;
    }

    stop() {
        this.playing = false;
        this.running = false;
    }

    rewind() {
        this.index = 0;
        this.elapsed = 0;
        this.toEdge = this.tape ? this.tape.pulses[0] : 0;
    }

    // True while a program is loading from the tape, not just letting it run
    get loading() {
        return this.running && this.unheard < UNHEARD_PULSES;
    }

    // Wind the tape to a place on it, in seconds
    seek(seconds) {
        this.rewind();
        if (!this.tape) return;
        const { pulses } = this.tape;
        const target = seconds * TAP_CYCLES_PER_SECOND;
        while (this.index < pulses.length - 1 && this.elapsed + pulses[this.index] <= target) {
            this.elapsed += pulses[this.index++];
        }
        this.toEdge = pulses[this.index];
    }

    // How far the tape has played, in seconds at normal speed
    get seconds() {
        return this.elapsed / TAP_CYCLES_PER_SECOND;
    }

    setMotor(on) {
        if (on === this.motor) return;
        this.motor = on;
        if (on) {
            this.running = this.playing;
            this.unheard = 0;
        } else {
            this.runOn = MOTOR_RUN_ON_CYCLES;
        }
    }

    // Move the tape on. The machine calls this after every instruction.
    clock(cycles) {
        const { pulses } = this.tape;
        this.elapsed += cycles;
        this.toEdge -= cycles;
        while (this.toEdge <= 0) {
            // A loader reads nearly every pulse. A game that left the motor on
            // may still read the interrupt register once a frame.
            if (this.machine.triggerTapeEdge()) this.unheard = Math.max(0, this.unheard - 4);
            else if (this.unheard < UNHEARD_PULSES) this.unheard++;
            if (++this.index >= pulses.length) {
                this.stop();
                return;
            }
            this.toEdge += pulses[this.index];
        }
        if (!this.motor && (this.runOn -= cycles) <= 0) this.running = false;
    }
}
