//
// @fileoverview C64 Machine - Core hardware emulation for Turbo8bit
// @module emulator/machine
//
// This module provides the core C64 hardware emulation:
// - C64Machine: The "motherboard" with CPU, memory, and I/O mapping
// - Clock frequency constants (CLOCK_PAL, CLOCK_NTSC)
//
// For the visual emulator with canvas/audio, see emulator.js (C64Emulator).
// For SID file playback, see sid-player.js (SIDPlayer, loadSidTune).
// For PSID driver installation, see psid-driver.js.
// For SID chip emulation, see sid.js.
// For CPU emulation details, see mos6510.js.
//
// Architecture:
//   C64Machine (Bus interface)
//     ├── MOS6510 CPU (instruction-level 6502/6510 timing)
//     ├── SID chip (MOS6581/MOS8580 audio)
//     ├── 64KB RAM
//     ├── ROM mapping (BASIC $A000, KERNAL $E000)
//     └── I/O mapping (VIC-II $D000, SID $D400, CIA $DC00/$DD00)
//
// Usage:
//   import { C64Machine, CLOCK_PAL, CLOCK_NTSC } from './machine.js';
//
//   const machine = new C64Machine();
//   machine.runFrame();  // Execute one frame of emulation
//
// @see https://www.turbo8bit.com/
//

import { MOS6510 } from './mos6510.js';
import { SID, ChipModel, SamplingMethod } from './sid.js';
import { rom_basic, rom_kernal, rom_chars } from './roms.js';
import { Cartridge } from './cartridge.js';
import { VICIIRenderer, FRAME_BUFFER_WIDTH, FRAME_BUFFER_HEIGHT } from './vic-ii.js';

// ============================================================================
// CLOCK FREQUENCIES
// ============================================================================

// PAL C64 master clock frequency (985248 Hz)
export const CLOCK_PAL = 985248;

// NTSC C64 master clock frequency (1022727 Hz)
export const CLOCK_NTSC = 1022727;

// Timing constants
const CYCLES_PER_FRAME_PAL = 19656;   // PAL: ~50 Hz (985248 / 50.125)
const CYCLES_PER_FRAME_NTSC = 17095;  // NTSC: ~60 Hz (1022727 / 59.826)
const RASTER_TIMING_PAL = Object.freeze({
    cyclesPerLine: 63, linesPerFrame: 312, cyclesPerFrame: CYCLES_PER_FRAME_PAL
});
const RASTER_TIMING_NTSC = Object.freeze({
    cyclesPerLine: 65, linesPerFrame: 263, cyclesPerFrame: CYCLES_PER_FRAME_NTSC
});

// Each raster line is drawn from the VIC-II registers as they stand at this
// cycle of it, the middle of the 40-column display window (cycles 16-55 on
// both PAL and NTSC). A write before it shows on this line, a later one from
// the next: raster splits timed into the side borders land exactly, and a
// write partway along a line shows wherever most of that line would have.
const LINE_DRAW_CYCLE = 36;

// Memory addresses
const KEYBUF_LEN_ADDR = 0x00C6;
const KEYBUF_ADDR = 0x0277;

//
// C64Machine - The unified C64 "motherboard"
//
// Implements the Bus interface expected by MOS6510:
// - read(addr): Read byte from memory/ROM/I/O
// - write(addr, val): Write byte to memory/I/O
//
// Integrates:
// - MOS6510 CPU with per-instruction cycle counts
// - SID sound chip
// - Memory banking (BASIC ROM, KERNAL ROM, Character ROM)
// - VIC-II video (simplified)
// - CIA1/CIA2 I/O (simplified)
//
//
// The cycles before a timer counts, after its control register is written: a
// 6526 takes 2 to start it, and 3 to load it first. Tape loaders decrypt games
// with the timers' values, so these must be exact.
//
function startDelay(control, wasRunning, delay) {
    if (!(control & 0x01)) return 0;
    if (control & 0x10) return 3;
    return wasRunning ? delay : 2;
}

//
// A timer's value as a program reads it. One counting clock cycles reloads as
// it reaches zero, so it shows its latch twice and zero never.
//
function timerAValue(cia) {
    const reloading = cia.timerACounter === 0 && cia.timerARunning && !(cia.cra & 0x20);
    return reloading ? cia.timerALatch : cia.timerACounter;
}

function timerBValue(cia) {
    const reloading = cia.timerBCounter === 0 && cia.timerBRunning && !(cia.crb & 0x60);
    return reloading ? cia.timerBLatch : cia.timerBCounter;
}

// Shared monomorphic shape for CIA1 and CIA2 so V8 keeps timer ticking fast.
function createCIAState(timerALatch, isCIA2) {
    return {
        timerALatch,
        timerACounter: timerALatch,
        timerARunning: false,
        timerADelay: 0,
        timerAIrqEnabled: false,
        timerANmiEnabled: false,
        timerBLatch: 0xFFFF,
        timerBCounter: 0xFFFF,
        timerBRunning: false,
        timerBDelay: 0,
        timerBIrqEnabled: false,
        timerBNmiEnabled: false,
        cra: 0,
        crb: 0,
        icrData: 0,
        icrMask: 0,
        nmiLine: true,
        // Time-of-day clock: BCD digits, with PM in bit 7 of the hours
        todTenths: 0,
        todSeconds: 0,
        todMinutes: 0,
        todHours: 0x01,
        alarmTenths: 0,
        alarmSeconds: 0,
        alarmMinutes: 0,
        alarmHours: 0,
        latchTenths: 0,
        latchSeconds: 0,
        latchMinutes: 0,
        latchHours: 0,
        todLatched: false,   // Hours were read: reads are frozen until tenths
        todStopped: true,    // Hours were written: stopped until tenths
        todMainsTicks: 0,    // Mains cycles counted towards the next tenth
        isCIA2
    };
}

// A reset stops the clock at 1:00:00.0 until software sets it.
function resetTOD(cia) {
    cia.todTenths = cia.todSeconds = cia.todMinutes = 0;
    cia.todHours = 0x01;
    cia.alarmTenths = cia.alarmSeconds = cia.alarmMinutes = cia.alarmHours = 0;
    cia.latchTenths = cia.latchSeconds = cia.latchMinutes = cia.latchHours = 0;
    cia.todLatched = false;
    cia.todStopped = true;
    cia.todMainsTicks = 0;
}

// Next BCD value of a 00-59 counter; 0 means it carried.
function nextBCD60(value) {
    if ((value & 0x0F) !== 9) return (value & 0x70) | ((value + 1) & 0x0F);
    return value === 0x59 ? 0 : (value + 0x10) & 0x70;
}

// Next 12-hour BCD value. PM (bit 7) flips as 11 becomes 12.
function nextTODHour(value) {
    const pm = value & 0x80;
    const hour = value & 0x1F;
    if (hour === 0x11) return 0x12 | (pm ^ 0x80);
    if (hour === 0x12) return 0x01 | pm;
    if (hour === 0x09) return 0x10 | pm;
    return ((hour & 0x10) | ((hour + 1) & 0x0F)) | pm;
}

export class C64Machine {
    constructor(options = {}) {
        // Physical RAM is distinct from the chips selected by the CPU's I/O
        // mapping. io holds hardware latches/color RAM at offsets from $D000.
        // Inspect mapped memory with peek(), or hardware with peekIO().
        this.ram = new Uint8Array(65536);
        this.io = new Uint8Array(0x1000);

        // CPU - pass 'this' as the Bus interface
        this.cpu = new MOS6510(this);

        // SID chip - pass final model/clock/sampleRate directly to avoid rebuilding tables
        this.clockFrequency = options.clockFrequency || CLOCK_PAL;
        this.sampleRate = options.sampleRate || 44100;
        this.sid = new SID({
            chipModel: options.chipModel || ChipModel.MOS6581,
            clockFrequency: this.clockFrequency,
            sampleRate: this.sampleRate
        });

        // Headless machines (such as SIDPlayer) still keep exact raster IRQs
        // and Bad Line timing, but skip pixel rendering into the frame buffer.
        this.headless = !!options.headless;

        // Keyboard matrix: 8 rows (CIA1 port A) x 8 columns (CIA1 port B).
        // Bits are active LOW, so 0xFF means "no key held in this row".
        this.keyboardMatrix = new Uint8Array(8).fill(0xFF);

        // CIA1 (IRQ) and CIA2 (NMI) timer state, sharing one object shape
        this.cia1 = createCIAState(0x4025, false);
        this.cia2 = createCIAState(0xFFFF, true);

        // VIC-II state (for raster interrupts and scanline rendering)
        this.vic = {
            rasterCompare: 0,      // Raster line to trigger interrupt ($D012 + $D011 bit 7)
            irqEnable: 0,          // Interrupt enable mask ($D01A)
            irqStatus: 0,          // Interrupt status flags ($D019)
            rasterCycle: 0,        // Global cycle counter for raster position
            lastRasterLine: -1,
            drawnLine: -1,
            badLineStunned: false,
            // Frame buffer for scanline rendering - rendered during CPU execution
            // Each pixel is a packed RGB value (0xRRGGBB)
            frameBuffer: new Uint32Array(FRAME_BUFFER_WIDTH * FRAME_BUFFER_HEIGHT),
            // VICIIRenderer instance for scanline rendering
            renderer: new VICIIRenderer(FRAME_BUFFER_WIDTH, FRAME_BUFFER_HEIGHT)
        };

        // Joystick state
        // Each joystick is a byte with bits active LOW:
        // Bit 0: Up (0 = pressed)
        // Bit 1: Down
        // Bit 2: Left
        // Bit 3: Right
        // Bit 4: Fire
        // Default: 0xFF = all released
        this.joystick1 = 0xFF;  // Joystick 1 (read via CIA1 Port B $DC01)
        this.joystick2 = 0xFF;  // Joystick 2 (read via CIA1 Port A $DC00)

        // Audio state
        this.audioEnabled = options.audioEnabled !== false;
        this.cycleAccumulator = 0;
        this.audioSamplesGenerated = 0;
        this._audioBuffer = null;
        this._audioBufferIndex = 0;
        this._lastSidClockCycles = 0;
        this._frameCyclesExecuted = 0;

        // Frame timing
        const timing = this.rasterTiming;
        this._cyclesPerLine = timing.cyclesPerLine;
        this._linesPerFrame = timing.linesPerFrame;
        this._cyclesPerFullFrame = timing.cyclesPerFrame;
        this.cyclesPerFrame = options.cyclesPerFrame || timing.cyclesPerFrame;
        this.frameCycleStart = 0;

        // The mains supply clocks both CIAs' time-of-day counters
        this._cyclesPerMainsTick = this.clockFrequency / this.mainsFrequency;
        this.mainsCycles = 0;

        // Memory banking flags (cache)
        this.isBasicOn = true;
        this.isKernalOn = true;
        this.isIOOn = true;
        this.isCharOn = false;

        // Memory Map Optimization
        // 256 pages of 256 bytes.
        // Read: 0=RAM, 1=BASIC, 2=KERNAL, 3=CHAR, 4=I/O, 5=CART_LO,
        // 6=CART_HI, 7=open bus. Write: 0=RAM, 1=I/O, 2=unmapped,
        // 3=cartridge RAM.
        this.ultimax = false;  // Cartridge has the C64 in Ultimax mode
        this.readMap = new Uint8Array(256);
        this.writeMap = new Uint8Array(256);

        // Cartridge ROM (optional)
        this.cartRomL = null;  // ROML at $8000-$9FFF (8KB) - legacy
        this.cartRomH = null;  // ROMH at $A000-$BFFF or $E000-$FFFF (8KB) - legacy
        this.cartGame = true;  // /GAME line (active low, true = high/inactive)
        this.cartExrom = true; // /EXROM line (active low, true = high/inactive)

        // CRT Cartridge support (modern approach)
        this.cartridge = null; // Cartridge instance from cartridge.js

        // Virtual disk drive on the serial bus (see attachDrive)
        this.drive = null;
        // Cassette deck on the tape port (see attachDatasette)
        this.datasette = null;

        this.reset();
    }

    get rasterTiming() {
        return this.clockFrequency === CLOCK_NTSC ? RASTER_TIMING_NTSC : RASTER_TIMING_PAL;
    }

    get videoStandard() {
        return this.clockFrequency === CLOCK_NTSC ? 'ntsc' : 'pal';
    }

    get mainsFrequency() {
        return this.clockFrequency === CLOCK_NTSC ? 60 : 50;
    }

    // Frames per second of emulated time: 50.12 on PAL, 59.83 on NTSC
    get frameRate() {
        return this.clockFrequency / this.cyclesPerFrame;
    }

    //
    // Switch between a PAL and an NTSC C64: CPU clock, raster timing and the
    // SID's sampling all follow. Reset afterwards: the KERNAL measures the
    // raster at boot to choose its own timing (PAL/NTSC flag at $02A6).
    // @param {string} standard - 'pal' or 'ntsc'
    //
    setVideoStandard(standard) {
        const name = String(standard).toLowerCase();
        if (name !== 'pal' && name !== 'ntsc') throw new RangeError(`Unknown video standard: ${standard}`);
        this.clockFrequency = name === 'ntsc' ? CLOCK_NTSC : CLOCK_PAL;
        const timing = this.rasterTiming;
        this._cyclesPerLine = timing.cyclesPerLine;
        this._linesPerFrame = timing.linesPerFrame;
        this._cyclesPerFullFrame = timing.cyclesPerFrame;
        this._cyclesPerMainsTick = this.clockFrequency / this.mainsFrequency;
        this.cyclesPerFrame = timing.cyclesPerFrame;
        this.vic.rasterCycle %= this.cyclesPerFrame;
        this.frameOvershoot = 0;
        this.sid.setSamplingParameters(this.clockFrequency, SamplingMethod.DECIMATE, this.sampleRate);
    }

    //
    // Connect a virtual disk drive (virtual-drive.js) to the serial bus. The
    // drive answers the KERNAL's serial routines through the CPU's trap hook.
    // A reset of the machine resets the drive too, as the C64's reset line
    // does a real 1541, but leaves its disk in place.
    //
    attachDrive(drive) {
        this.drive = drive;
        this.cpu.trap = drive.trap;
    }

    detachDrive() {
        this.drive = null;
        this.cpu.trap = null;
    }

    //
    // Connect a cassette deck (datasette.js) to the tape port. A reset of the
    // machine stops it where it is: the KERNAL would otherwise start the
    // motor as soon as it saw PLAY down.
    //
    attachDatasette(datasette) {
        this.datasette = datasette;
    }

    //
    // A pulse from the tape: a falling edge on CIA 1's FLAG pin.
    // @returns {boolean} Whether a program had read the pulse before
    //
    triggerTapeEdge() {
        const heard = (this.cia1.icrData & 0x10) === 0;
        this.cia1.icrData |= 0x10;
        if (this.cia1.icrMask & 0x10) {
            this.cia1.icrData |= 0x80;
            this.updateIRQLine();
        }
        return heard;
    }

    // What the 6510 port reads, latch for outputs and pin level for inputs:
    // all high but bit 3 and bit 5, and bit 4 low while PLAY is down.
    readPort() {
        const pins = this.datasette?.playing ? 0x07 : 0x17;
        return (this.ram[1] & this.ram[0]) | (pins & ~this.ram[0]);
    }

    // True when the CPU fetches addr from the KERNAL ROM, not RAM or a cartridge
    isKernalMapped(addr) {
        return this.readMap[(addr >> 8) & 0xFF] === 2;
    }

    //
    // Reset the machine
    //
    reset() {
        this.ram.fill(0);
        if (this.cartridge || this.datasette?.tape) {
            // Plugging in a cartridge is a power-on, when real RAM holds stripes
            // of $00 and $FF that the KERNAL's memory test keeps. Moondust
            // hangs on RAM that is all zero, and the tape loader of Rick
            // Dangerous wipes itself.
            for (let addr = 0x40; addr < 0x10000; addr += 0x80) this.ram.fill(0xFF, addr, addr + 0x40);
        }
        this.io.fill(0);
        this.sid.reset();
        this.keyboardMatrix.fill(0xFF);
        this.audioSamplesGenerated = 0;
        this.frameCycleStart = 0;

        // Reset CIA1 timer state
        this.cia1.timerALatch = 0x4025;
        this.cia1.timerACounter = 0x4025;
        this.cia1.timerARunning = false;
        this.cia1.timerADelay = 0;
        this.cia1.timerAIrqEnabled = false;
        this.cia1.timerANmiEnabled = false;
        this.cia1.timerBLatch = 0xFFFF;
        this.cia1.timerBCounter = 0xFFFF;
        this.cia1.timerBRunning = false;
        this.cia1.timerBDelay = 0;
        this.cia1.timerBIrqEnabled = false;
        this.cia1.timerBNmiEnabled = false;
        this.cia1.cra = 0;
        this.cia1.crb = 0;
        this.cia1.icrData = 0;
        this.cia1.icrMask = 0;
        this.cia1.nmiLine = true;
        resetTOD(this.cia1);

        // Reset CIA2 timer state
        this.cia2.timerALatch = 0xFFFF;
        this.cia2.timerACounter = 0xFFFF;
        this.cia2.timerARunning = false;
        this.cia2.timerADelay = 0;
        this.cia2.timerAIrqEnabled = false;
        this.cia2.timerANmiEnabled = false;
        this.cia2.timerBLatch = 0xFFFF;
        this.cia2.timerBCounter = 0xFFFF;
        this.cia2.timerBRunning = false;
        this.cia2.timerBDelay = 0;
        this.cia2.timerBIrqEnabled = false;
        this.cia2.timerBNmiEnabled = false;
        this.cia2.cra = 0;
        this.cia2.crb = 0;
        this.cia2.icrData = 0;
        this.cia2.icrMask = 0;
        this.cia2.nmiLine = true;  // High (inactive)
        resetTOD(this.cia2);
        this.mainsCycles = 0;

        // Reset VIC-II state
        this.vic.rasterCompare = 0;
        this.vic.irqEnable = 0;
        this.vic.irqStatus = 0;
        this.vic.lastRasterLine = -1;
        this.vic.drawnLine = -1;
        this.vic.rasterCycle = 0;
        this.vic.badLineStunned = false;
        this.vic.frameBuffer.fill(0);
        this.vic.renderer.resetVideoMatrix();
        // Cycles the last frame ran past its budget; the next frame runs that
        // many fewer, so frames keep ending at raster line 0.
        this.frameOvershoot = 0;

        // Initialize important C64 memory locations
        // Set up some basic system vectors and initial values
        // The 6510 resets its I/O port to all inputs, which float high and map
        // the ROMs, and the KERNAL then makes the banking lines outputs. Only a
        // cartridge runs before that, and some (Galaxian) clear $0001 on the
        // way; without one, start from the state the KERNAL leaves.
        this.ram[0x0000] = this.cartridge ? 0x00 : 0x2F;  // Data direction register
        this.ram[0x0001] = 0x07;  // Memory configuration register (RAM/ROM banking)

        // Keyboard buffer
        this.ram[0x00C6] = 0x00;  // Keyboard buffer length

        // Screen/cursor variables - let ROM initialize these
        this.ram[0x0286] = 0x0E;  // Current color (light blue)

        this.io[0x011] = 0x1B;  // YSCROLL=3, DEN=1, RSEL=1 (25 rows)
        this.io[0x016] = 0x08;  // XSCROLL=0, CSEL=1 (40 columns)
        this.io[0x020] = 0x0E;  // Border color (light blue)
        this.io[0x021] = 0x06;  // Background color (blue)

        // Initialize sprite registers
        for (let i = 0; i < 8; i++) {
            this.io[0x027 + i] = i + 1;
        }

        // Initialize sprite data pointers
        for (let i = 0; i < 8; i++) {
            this.ram[0x07F8 + i] = 0x00;
        }

        // Set up basic system vectors that KERNAL expects
        this.ram[0x0314] = 0x31;  // IRQ low byte
        this.ram[0x0315] = 0xEA;  // IRQ high byte (0xEA31)
        this.ram[0x0316] = 0x66;  // BRK vector
        this.ram[0x0317] = 0xFE;
        this.ram[0x0318] = 0x47;  // NMI vector
        this.ram[0x0319] = 0xFE;

        // Initialize CIA2 Port A ($DD00) for VIC bank selection
        // Bits 0-1 are inverted: 11 = bank 0 ($0000-$3FFF)
        // Default value also sets DDR for serial bus lines
        this.io[0xD00] = 0x03;  // VIC bank 0 (bits 0-1 = 11 inverted = 00 = bank 0)
        this.io[0xD02] = 0x3F;  // CIA2 DDRA - bits 0-5 are outputs

        // Initialize VIC-II memory pointer ($D018)
        // Default: Screen at $0400, Char ROM at $1000
        this.io[0x018] = 0x14;  // Screen at $0400, character ROM at $1000

        // Reset cartridge BEFORE CPU so reset vector comes from cartridge ROM
        if (this.cartridge) {
            this.cartridge.reset();
        }
        this.updateCartridgeMapping();

        // Reset CPU (reads reset vector from ROM or cartridge)
        this.cpu.reset();

        if (this.drive) this.drive.reset();
        if (this.datasette) {
            this.datasette.stop();
            this.datasette.setMotor(false);
        }
    }

    //
    // Load a CRT cartridge from ArrayBuffer data
    // @param {ArrayBuffer} data - Raw CRT file data
    // @returns {boolean} True if loaded successfully
    //
    loadCartridge(data) {
        const cartridge = new Cartridge();
        if (!cartridge.load(data)) {
            return false;
        }

        this.cartridge = cartridge;
        this.cartRomL = null;
        this.cartRomH = null;

        // Reset machine with cartridge installed
        this.reset();
        return true;
    }

    //
    // Eject the current cartridge
    //
    ejectCartridge() {
        this.removeCartridge();
        this.reset();
    }

    //
    // Get cartridge info (if loaded)
    // @returns {Object|null} Cartridge information or null
    //
    getCartridgeInfo() {
        return this.cartridge ? this.cartridge.getInfo() : null;
    }

    // Cartridge I/O can change its lines (/NMI included) or disable it without a CPU-port
    // write. Keep the cached PLA map coherent before the next bus access.
    updateCartridgeMapping() {
        if (this.cartridge) {
            this.cartExrom = !this.cartridge.enabled || this.cartridge.exrom === 1;
            this.cartGame = !this.cartridge.enabled || this.cartridge.game === 1;
        }
        this.updateMemoryMap();
        this.updateNMI();
    }

    //
    // Rebuild the PLA map from effective 6510 pins and cartridge line levels.
    // Reference: https://www.c64-wiki.com/wiki/Bank_Switching#Mode_Table
    //
    updateMemoryMap() {
        const bank = (this.ram[1] & this.ram[0]) | (0x17 & ~this.ram[0]);
        const loram = (bank & 1) !== 0;
        const hiram = (bank & 2) !== 0;
        const charen = (bank & 4) !== 0;
        const mode16K = !this.cartGame && !this.cartExrom;
        const ultimax = !this.cartGame && this.cartExrom;
        this.ultimax = ultimax;  // The VIC-II's memory changes too

        this.isBasicOn = !mode16K && !ultimax && loram && hiram;
        this.isKernalOn = !ultimax && hiram;
        this.isIOOn = ultimax || (charen && (loram || hiram));
        this.isCharOn = !ultimax && !charen && (hiram || (loram && !mode16K));

        this.readMap.fill(0);
        this.writeMap.fill(0);

        if (ultimax) {
            // Only the first 4KB of RAM is selected in Ultimax. Floating bus
            // reads are approximated as $FF; unmapped writes do not reach RAM.
            this.readMap.fill(7, 0x10, 0x80);
            this.readMap.fill(7, 0xA0, 0xD0);
            this.writeMap.fill(2, 0x10);
        }

        if (this.isBasicOn) this.readMap.fill(1, 0xA0, 0xC0);
        if (this.isKernalOn) this.readMap.fill(2, 0xE0, 0x100);

        if (this.isIOOn) {
            this.readMap.fill(4, 0xD0, 0xE0);
            this.writeMap.fill(1, 0xD0, 0xE0);
        } else if (this.isCharOn) {
            this.readMap.fill(3, 0xD0, 0xE0);
        }

        if (ultimax || (!this.cartExrom && loram && hiram)) {
            this.readMap.fill(5, 0x80, 0xA0);
        }
        if (mode16K && hiram) {
            this.readMap.fill(6, 0xA0, 0xC0);
        } else if (ultimax) {
            this.readMap.fill(6, 0xE0, 0x100);
        }

        const ramPage = this.cartridge?.enabled ? this.cartridge.ramBase >> 8 : 0;
        if (ramPage && this.readMap[ramPage] >= 5 && this.readMap[ramPage] <= 6) {
            this.writeMap.fill(3, ramPage, ramPage + 0x20);
        }
    }

    //
    // Read a byte from memory (Bus interface)
    // Implements C64 memory banking and I/O mapping
    //
    read(addr) {
        addr = addr & 0xFFFF;
        const page = addr >> 8;
        const type = this.readMap[page];

        // Optimized path: RAM (0)
        if (type === 0) {
            // Handle Port 1 (0x0001) special case
            if (addr === 1) return this.readPort();
            return this.ram[addr];
        }

        if (type === 1) return rom_basic[addr & 0x1FFF];
        if (type === 2) return rom_kernal[addr & 0x1FFF];
        if (type === 3) return rom_chars[addr & 0x0FFF];

        if (type === 4) return this.readIO(addr);

        if (type === 5) { // CART_LO ($8000-$9FFF)
            // Check CRT cartridge first
            if (this.cartridge && this.cartridge.enabled) {
                const cartByte = this.cartridge.read(addr, true, this.cpu.cycles);
                if (cartByte !== null) return cartByte;
                if (!this.cartridge.enabled) {
                    // The ROM went away by itself (Epyx FastLoad)
                    this.updateCartridgeMapping();
                    return this.read(addr);
                }
            }
            // Legacy cartridge support
            return this.cartRomL ? (this.cartRomL[addr & 0x1FFF] ?? 0xFF) : 0xFF;
        }

        if (type === 6) { // CART_HI ($A000-$BFFF or $E000-$FFFF)
            // Check CRT cartridge first
            if (this.cartridge && this.cartridge.enabled) {
                const cartByte = this.cartridge.read(addr);
                if (cartByte !== null) return cartByte;
            }
            // Legacy cartridge support
            return this.cartRomH ? (this.cartRomH[addr & 0x1FFF] ?? 0xFF) : 0xFF;
        }

        if (type === 7) return 0xFF;
        return this.ram[addr];
    }

    //
    // Read a byte the way the CPU would see it, but without side effects.
    //
    // Use this for anything that inspects memory for display - disassembly, hex
    // dumps, step-over detection. A real read clears the sprite collision
    // latches and the CIA interrupt registers, and can bank-switch a cartridge,
    // so showing memory to the user must not go through read().
    //
    peek(addr) {
        addr = addr & 0xFFFF;
        const type = this.readMap[addr >> 8];

        if (type === 1) return rom_basic[addr & 0x1FFF];
        if (type === 2) return rom_kernal[addr & 0x1FFF];
        if (type === 3) return rom_chars[addr & 0x0FFF];

        if (type === 4) return this.peekIO(addr);

        if (type === 5) {
            if (this.cartridge && this.cartridge.enabled) {
                const cartByte = this.cartridge.read(addr);
                if (cartByte !== null) return cartByte;
            }
            return this.cartRomL ? (this.cartRomL[addr & 0x1FFF] ?? 0xFF) : 0xFF;
        }

        if (type === 6) {
            if (this.cartridge && this.cartridge.enabled) {
                const cartByte = this.cartridge.read(addr);
                if (cartByte !== null) return cartByte;
            }
            return this.cartRomH ? (this.cartRomH[addr & 0x1FFF] ?? 0xFF) : 0xFF;
        }

        if (type === 7) return 0xFF;
        if (addr === 1) return this.readPort();
        return this.ram[addr];
    }

    //
    // Inspect hardware at $D000-$DFFF regardless of the CPU's banking.
    // Unlike read(), this never acknowledges interrupts, clears collision
    // latches, or switches cartridge banks. Register mirrors are decoded.
    //
    peekIO(addr) {
        return this.readIO(addr, false);
    }

    readIO(addr, sideEffects = true) {
        if (addr < 0xD000 || addr > 0xDFFF) throw new RangeError('I/O address out of range');
        if (addr < 0xD400) return this.readVIC(addr, sideEffects);
        if (addr < 0xD800) {
            const reg = addr & 0x1F;
            if (!sideEffects) return this.sid.peek(reg);
            // Catch up SID oscillators/Voice 3 before OSC3 ($D41B) or ENV3 ($D41C)
            // reads so SID-based RNGs work even when muted or polled in a tight loop.
            if (reg === 0x1B || reg === 0x1C) this.syncSidToCpu();
            return this.sid.read(reg);
        }
        if (addr < 0xDC00) return this.io[addr & 0xFFF] & 0x0F;
        if (addr < 0xDD00) return this.readCIA1(addr, sideEffects);
        if (addr < 0xDE00) return this.readCIA2(addr, sideEffects);
        if (this.cartridge) {
            const value = this.cartridge.readIO(addr, sideEffects, this.cpu.cycles);
            if (sideEffects) this.updateCartridgeMapping();
            if (value !== null) return value;
        }
        return this.io[addr & 0xFFF];
    }

    // Bring SID state up to cpu.cycles before reading live Voice 3 registers.
    syncSidToCpu() {
        if (this._audioBuffer && this.audioEnabled) {
            const startCycle = this.frameCycleStart + this._lastSidClockCycles;
            const delta = this.cpu.cycles - startCycle;
            if (delta > 0) {
                const samples = this.sid.clock(delta, this._audioBuffer, startCycle, this._audioBufferIndex);
                this._audioBufferIndex += samples;
                this._lastSidClockCycles += delta;
            }
            return;
        }
        const delta = this.cpu.cycles - this.sid.currentCycle;
        if (delta > 0) {
            this.sid.clockSilent(delta, this.sid.currentCycle);
        } else if (this.sid.writeQueueIndex < this.sid.writeQueue.length) {
            this.sid.applyPendingWrites();
        }
    }

    //
    // Write a byte to memory (Bus interface)
    // Implements C64 memory banking and I/O mapping
    //
    write(addr, val) {
        addr = addr & 0xFFFF;
        val = val & 0xFF;
        const page = addr >> 8;

        // Fast path: RAM write (0)
        if (this.writeMap[page] === 0) {
            if (addr > 1) {
                this.ram[addr] = val;
                return;
            }
            // Both the data latch and DDR can change effective banking pins.
            this.ram[addr] = val;
            this.updateMemoryMap();
            if (this.datasette) this.datasette.setMotor((this.ram[0] & 0x20 & ~this.ram[1]) !== 0);
            return;
        }

        if (this.writeMap[page] === 1) {
            this.writeIO(addr, val);
        } else if (this.writeMap[page] === 3) {
            this.cartridge.writeRAM(addr, val);
            // Outside Ultimax mode the store reaches the C64's RAM as well.
            if (this.cartGame || !this.cartExrom) this.ram[addr] = val;
        }
    }

    //
    // Configure hardware independently of CPU banking (e.g. a SID loader).
    // Emulated CPU stores must use write(), which selects I/O or underlying RAM.
    //
    writeIO(addr, val) {
        if (addr < 0xD000 || addr > 0xDFFF) throw new RangeError('I/O address out of range');
        val &= 0xFF;
        if (addr < 0xD400) {
            const reg = addr & 0x3F;
            switch (reg) {
                case 0x11:
                    this.io[reg] = val;
                    this.setRasterCompare(this.io[0x012] | ((val & 0x80) << 1));
                    return;
                case 0x12:
                    this.io[reg] = val;
                    this.setRasterCompare(((this.io[0x011] & 0x80) << 1) | val);
                    return;
                case 0x19:
                    // Acknowledge interrupts (clear by writing 1s)
                    this.vic.irqStatus &= ~(val & 0x0F);
                    this.updateIRQLine();
                    return;
                case 0x1A:
                    this.vic.irqEnable = val & 0x0F;
                    this.io[reg] = val;
                    this.updateIRQLine();
                    return;
                case 0x1E:
                case 0x1F:
                    // Collision latches are read-only and clear only on a CPU read.
                    return;
                default:
                    this.io[reg] = val;
                    return;
            }
        }

        if (addr < 0xD800) {
            // SID write with cycle timestamp
            this.sid.write(addr & 0x1F, val, this.cpu.cycles);
            return;
        }

        if (addr < 0xDC00) {
            // Color RAM (4-bit)
            this.io[addr & 0xFFF] = val & 0x0F;
            return;
        }

        if (addr < 0xDD00) {
            this.writeCIA1(addr, val);
            return;
        }

        if (addr < 0xDE00) {
            this.writeCIA2(addr, val);
            return;
        }

        // I/O expansion area ($DE00-$DFFF) - cartridges may listen even while disabled
        if (this.cartridge) {
            this.cartridge.write(addr, val);
            this.updateCartridgeMapping();
        }
        this.io[addr & 0xFFF] = val;
    }

    // The VIC compares continuously, so moving the compare onto the line being
    // drawn matches at once. Rewriting a line that already matches does not.
    setRasterCompare(line) {
        const vic = this.vic;
        if (line === vic.rasterCompare) return;
        vic.rasterCompare = line;
        if (line === vic.lastRasterLine) {
            vic.irqStatus |= 0x01;
            this.updateIRQLine();
        }
    }

    //
    // Read from VIC-II registers
    // Unconnected bits read as 1, which is why PEEK(53280) is 254 after boot
    // rather than 14: only the low nibble of a color register exists.
    //
    readVIC(addr, sideEffects = true) {
        // Calculate current raster line from global cycle counter
        const rasterLine = ((this.vic.rasterCycle / this.rasterTiming.cyclesPerLine) | 0);
        const reg = addr & 0x3F;

        switch (reg) {
            case 0x12:
                // Raster line counter (low 8 bits)
                return rasterLine & 0xFF;
            case 0x11:
                // Screen control + raster MSB (bit 7 = raster bit 8)
                return (this.io[reg] & 0x7F) | ((rasterLine & 0x100) >> 1);
            case 0x16:
                return this.io[reg] | 0xC0;
            case 0x18:
                return this.io[reg] | 0x01;
            case 0x19:
                // Return VIC IRQ status (bit 7 set if any enabled IRQ is active)
                return this.vic.irqStatus | 0x70;
            case 0x1A:
                // Interrupt enable register
                return this.vic.irqEnable | 0xF0;
            case 0x1E:
            case 0x1F: {
                // Sprite-sprite / sprite-background collision latches clear on read
                const collisions = this.io[reg];
                if (sideEffects) this.io[reg] = 0;
                return collisions;
            }
            default:
                if (reg >= 0x2F) return 0xFF;
                if (reg >= 0x20) return this.io[reg] | 0xF0;
                return this.io[reg];
        }
    }

    //
    // Read from CIA1 registers
    // CIA1 handles keyboard, joystick, and system timer IRQ
    //
    readCIA1(addr, sideEffects = true) {
        const reg = addr & 0x0F;

        switch (reg) {
            case 0x00: {
                // Port A - keyboard row select (output) / Joystick 2 (input).
                // Pins configured as inputs float high, output pins read their
                // latch; either way a grounded switch pulls the line low.
                const paOut = this.io[0xC00] | ~this.io[0xC02];
                const pbOut = this.io[0xC01] | ~this.io[0xC03];
                let value = paOut & this.joystick2;

                // Reverse scan: a column driven low on port B pulls every row
                // that has a key held in that column low on port A.
                for (let col = 0; col < 8; col++) {
                    if (pbOut & (1 << col)) continue;
                    for (let row = 0; row < 8; row++) {
                        if (!(this.keyboardMatrix[row] & (1 << col))) {
                            value &= ~(1 << row);
                        }
                    }
                }
                return value & 0xFF;
            }

            case 0x01: {
                // Port B - keyboard column read (input) / Joystick 1
                const paOut = this.io[0xC00] | ~this.io[0xC02];
                let value = (this.io[0xC01] | ~this.io[0xC03]) & this.joystick1;

                for (let row = 0; row < 8; row++) {
                    if (paOut & (1 << row)) continue;  // row not selected
                    value &= this.keyboardMatrix[row];
                }
                return value & 0xFF;
            }

            case 0x04: // Timer A Low byte
                return timerAValue(this.cia1) & 0xFF;

            case 0x05: // Timer A High byte
                return (timerAValue(this.cia1) >> 8) & 0xFF;

            case 0x06: // Timer B Low byte
                return timerBValue(this.cia1) & 0xFF;

            case 0x07: // Timer B High byte
                return (timerBValue(this.cia1) >> 8) & 0xFF;

            case 0x0D: { // Interrupt Control Register (ICR)
                // Reading ICR returns the interrupt flags and clears them
                // Bit 7: Set if any enabled interrupt occurred
                // Bit 0: Timer A underflow
                // Bit 1: Timer B underflow
                // Bit 4: a pulse from the tape
                const icrValue = this.cia1.icrData;
                if (sideEffects) {
                    this.cia1.icrData = 0;
                    this.updateIRQLine();
                }
                return icrValue;
            }

            case 0x0E: // Control Register A
                return this.cia1.cra;

            case 0x0F: // Control Register B
                return this.cia1.crb;

            case 0x08: // Time-of-day clock: tenths, seconds, minutes, hours
            case 0x09:
            case 0x0A:
            case 0x0B:
                return this.readTOD(this.cia1, reg, sideEffects);

            default:
                return this.io[0xC00 + reg];
        }
    }

    //
    // Write to CIA1 registers
    //
    writeCIA1(addr, val) {
        const reg = addr & 0x0F;

        switch (reg) {
            case 0x04: // Timer A Low latch
                this.cia1.timerALatch = (this.cia1.timerALatch & 0xFF00) | val;
                break;

            case 0x05: // Timer A High latch (also loads counter if timer stopped)
                this.cia1.timerALatch = (this.cia1.timerALatch & 0x00FF) | (val << 8);
                // If timer is stopped, writing high byte loads the counter
                if (!this.cia1.timerARunning) {
                    this.cia1.timerACounter = this.cia1.timerALatch;
                }
                break;

            case 0x06: // Timer B Low latch
                this.cia1.timerBLatch = (this.cia1.timerBLatch & 0xFF00) | val;
                break;

            case 0x07: // Timer B High latch (also loads counter if timer stopped)
                this.cia1.timerBLatch = (this.cia1.timerBLatch & 0x00FF) | (val << 8);
                // If timer is stopped, writing high byte loads the counter
                if (!this.cia1.timerBRunning) {
                    this.cia1.timerBCounter = this.cia1.timerBLatch;
                }
                break;

            case 0x0D: // Interrupt Control Register (ICR)
                // Bit 7: 1 = set bits, 0 = clear bits
                // Bit 0: Timer A interrupt enable
                // Bit 1: Timer B interrupt enable
                // Bit 2: Time-of-day alarm interrupt enable
                // Bit 4: FLAG interrupt enable (a pulse from the tape)
                if (val & 0x80) {
                    // Set bits
                    this.cia1.icrMask |= (val & 0x1F);
                } else {
                    // Clear bits
                    this.cia1.icrMask &= ~(val & 0x1F);
                }
                this.cia1.timerAIrqEnabled = (this.cia1.icrMask & 0x01) !== 0;
                this.cia1.timerBIrqEnabled = (this.cia1.icrMask & 0x02) !== 0;
                if (this.cia1.icrData & this.cia1.icrMask & 0x17) {
                    this.cia1.icrData |= 0x80;
                }
                this.updateIRQLine();
                break;

            case 0x0E: // Control Register A
                // Bit 0: Start/stop timer
                // Bit 3: One-shot (1) or continuous (0) mode
                // Bit 4: Force load
                this.cia1.cra = val & ~0x10; // Store all bits except force-load (strobe)
                this.cia1.timerADelay = startDelay(val, this.cia1.timerARunning, this.cia1.timerADelay);
                this.cia1.timerARunning = (val & 0x01) !== 0;
                if (val & 0x10) {
                    // Force load latch into counter
                    this.cia1.timerACounter = this.cia1.timerALatch;
                }
                break;

            case 0x0F: // Control Register B
                // Bit 0: Start/stop timer
                // Bit 3: One-shot (1) or continuous (0) mode
                // Bit 4: Force load
                // Bits 5-6: Timer B input mode (00=system clock, 01=CNT, 10=Timer A underflow, 11=Timer A underflow while CNT high)
                this.cia1.crb = val & ~0x10; // Store all bits except force-load (strobe)
                this.cia1.timerBDelay = (val & 0x60) ? 0 : startDelay(val, this.cia1.timerBRunning, this.cia1.timerBDelay);
                this.cia1.timerBRunning = (val & 0x01) !== 0;
                if (val & 0x10) {
                    // Force load latch into counter
                    this.cia1.timerBCounter = this.cia1.timerBLatch;
                }
                break;

            case 0x08: // Time-of-day clock or alarm
            case 0x09:
            case 0x0A:
            case 0x0B:
                this.writeTOD(this.cia1, reg, val);
                break;

            default:
                this.io[0xC00 + reg] = val;
        }
    }

    //
    // Read from CIA2 registers
    // CIA2 handles VIC bank selection and NMI timer
    //
    readCIA2(addr, sideEffects = true) {
        const reg = addr & 0x0F;

        switch (reg) {
            case 0x00: // Port A - VIC bank selection
                return (this.io[0xD00] | ~this.io[0xD02]) & 0xFF;

            case 0x04: // Timer A Low byte
                return timerAValue(this.cia2) & 0xFF;

            case 0x05: // Timer A High byte
                return (timerAValue(this.cia2) >> 8) & 0xFF;

            case 0x06: // Timer B Low byte
                return timerBValue(this.cia2) & 0xFF;

            case 0x07: // Timer B High byte
                return (timerBValue(this.cia2) >> 8) & 0xFF;

            case 0x0D: { // Interrupt Control Register (ICR)
                // Reading ICR returns the interrupt flags and clears them
                // Bit 7: Set if any enabled interrupt occurred
                // Bit 0: Timer A underflow
                // Bit 1: Timer B underflow
                const icrValue = this.cia2.icrData;
                if (sideEffects) {
                    this.cia2.icrData = 0;
                    this.updateNMI();
                }
                return icrValue;
            }

            case 0x0E: // Control Register A
                return this.cia2.cra;

            case 0x0F: // Control Register B
                return this.cia2.crb;

            case 0x08: // Time-of-day clock: tenths, seconds, minutes, hours
            case 0x09:
            case 0x0A:
            case 0x0B:
                return this.readTOD(this.cia2, reg, sideEffects);

            default:
                return this.io[0xD00 + reg];
        }
    }

    //
    // Write to CIA2 registers
    //
    writeCIA2(addr, val) {
        const reg = addr & 0x0F;

        switch (reg) {
            case 0x00: // Port A - VIC bank selection
                this.io[0xD00] = val;
                break;

            case 0x04: // Timer A Low latch
                this.cia2.timerALatch = (this.cia2.timerALatch & 0xFF00) | val;
                break;

            case 0x05: // Timer A High latch (also loads counter if timer stopped)
                this.cia2.timerALatch = (this.cia2.timerALatch & 0x00FF) | (val << 8);
                // If timer is stopped, writing high byte loads the counter
                if (!this.cia2.timerARunning) {
                    this.cia2.timerACounter = this.cia2.timerALatch;
                }
                break;

            case 0x06: // Timer B Low latch
                this.cia2.timerBLatch = (this.cia2.timerBLatch & 0xFF00) | val;
                break;

            case 0x07: // Timer B High latch (also loads counter if timer stopped)
                this.cia2.timerBLatch = (this.cia2.timerBLatch & 0x00FF) | (val << 8);
                // If timer is stopped, writing high byte loads the counter
                if (!this.cia2.timerBRunning) {
                    this.cia2.timerBCounter = this.cia2.timerBLatch;
                }
                break;

            case 0x0D: // Interrupt Control Register (ICR)
                // Bit 7: 1 = set bits, 0 = clear bits
                // Bit 0: Timer A NMI enable
                // Bit 1: Timer B NMI enable
                // Bit 2: Time-of-day alarm NMI enable
                if (val & 0x80) {
                    // Set bits
                    this.cia2.icrMask |= (val & 0x1F);
                } else {
                    // Clear bits
                    this.cia2.icrMask &= ~(val & 0x1F);
                }
                this.cia2.timerANmiEnabled = (this.cia2.icrMask & 0x01) !== 0;
                this.cia2.timerBNmiEnabled = (this.cia2.icrMask & 0x02) !== 0;
                this.cia2.timerAIrqEnabled = this.cia2.timerANmiEnabled;
                this.cia2.timerBIrqEnabled = this.cia2.timerBNmiEnabled;
                // Update NMI line state immediately
                this.updateNMI();
                break;

            case 0x0E: // Control Register A
                // Bit 0: Start/stop timer
                // Bit 3: One-shot (1) or continuous (0) mode
                // Bit 4: Force load
                this.cia2.cra = val & ~0x10; // Store all bits except force-load (strobe)
                this.cia2.timerADelay = startDelay(val, this.cia2.timerARunning, this.cia2.timerADelay);
                this.cia2.timerARunning = (val & 0x01) !== 0;
                if (val & 0x10) {
                    // Force load latch into counter
                    this.cia2.timerACounter = this.cia2.timerALatch;
                }
                break;

            case 0x0F: // Control Register B
                // Bit 0: Start/stop timer
                // Bit 3: One-shot (1) or continuous (0) mode
                // Bit 4: Force load
                // Bits 5-6: Timer B input mode (00=system clock, 01=CNT, 10=Timer A underflow, 11=Timer A underflow while CNT high)
                this.cia2.crb = val & ~0x10; // Store all bits except force-load (strobe)
                this.cia2.timerBDelay = (val & 0x60) ? 0 : startDelay(val, this.cia2.timerBRunning, this.cia2.timerBDelay);
                this.cia2.timerBRunning = (val & 0x01) !== 0;
                if (val & 0x10) {
                    // Force load latch into counter
                    this.cia2.timerBCounter = this.cia2.timerBLatch;
                }
                break;

            case 0x08: // Time-of-day clock or alarm
            case 0x09:
            case 0x0A:
            case 0x0B:
                this.writeTOD(this.cia2, reg, val);
                break;

            default:
                this.io[0xD00 + reg] = val;
        }
    }

    //
    // Update NMI line state and trigger NMI on falling edge.
    // NMI is edge-triggered (high-to-low transition), and bit 7 of CIA2 ICR
    // keeps the line low until $DD0D is read even if the mask is cleared.
    // A cartridge can hold the same line low.
    //
    updateNMI() {
        if ((this.cia2.icrData & this.cia2.icrMask & 0x07) !== 0) {
            this.cia2.icrData |= 0x80;
        }
        const nmiActive = (this.cia2.icrData & 0x80) !== 0 || !!this.cartridge?.nmiLow;

        if (nmiActive && this.cia2.nmiLine) {
            // High to low transition - trigger NMI
            this.cia2.nmiLine = false;
            this.cpu.triggerNMI();
        } else if (!nmiActive) {
            // Release NMI line
            this.cia2.nmiLine = true;
        }
    }

    //
    // Update IRQ line state based on all IRQ sources
    // IRQ is level-triggered - CPU sees IRQ as long as any source is active
    //
    updateIRQLine() {
        const vicIRQ = (this.vic.irqStatus & this.vic.irqEnable & 0x0F) !== 0;
        this.vic.irqStatus = (this.vic.irqStatus & 0x0F) | (vicIRQ ? 0x80 : 0);
        const ciaIRQ = (this.cia1.icrData & 0x80) !== 0;

        if (vicIRQ || ciaIRQ) {
            this.cpu.triggerIRQ();
        } else {
            this.cpu.clearIRQ();
        }
    }

    //
    // Time-of-day clocks. Mains cycles advance both CIAs' clocks, each dividing
    // by 5 or 6 (CRA bit 7) to count tenths of a second.
    //
    tickMains() {
        while (this.mainsCycles >= this._cyclesPerMainsTick) {
            this.mainsCycles -= this._cyclesPerMainsTick;
            if (!this.cia1.todStopped) this.tickTOD(this.cia1);
            if (!this.cia2.todStopped) this.tickTOD(this.cia2);
        }
    }

    tickTOD(cia) {
        if (++cia.todMainsTicks < ((cia.cra & 0x80) ? 5 : 6)) return;
        cia.todMainsTicks = 0;
        cia.todTenths = cia.todTenths === 9 ? 0 : (cia.todTenths + 1) & 0x0F;
        if (cia.todTenths === 0) {
            cia.todSeconds = nextBCD60(cia.todSeconds);
            if (cia.todSeconds === 0) {
                cia.todMinutes = nextBCD60(cia.todMinutes);
                if (cia.todMinutes === 0) cia.todHours = nextTODHour(cia.todHours);
            }
        }
        this.checkTODAlarm(cia);
    }

    checkTODAlarm(cia) {
        if (cia.todTenths !== cia.alarmTenths || cia.todSeconds !== cia.alarmSeconds
            || cia.todMinutes !== cia.alarmMinutes || cia.todHours !== cia.alarmHours) return;
        cia.icrData |= 0x04;
        if (cia.isCIA2) {
            this.updateNMI();
        } else if (cia.icrMask & 0x04) {
            cia.icrData |= 0x80;
            this.updateIRQLine();
        }
    }

    // Reading the hours freezes what reads show, so that all four registers
    // belong to one moment. Reading the tenths releases them.
    readTOD(cia, reg, sideEffects) {
        if (sideEffects && reg === 0x0B && !cia.todLatched) {
            cia.latchTenths = cia.todTenths;
            cia.latchSeconds = cia.todSeconds;
            cia.latchMinutes = cia.todMinutes;
            cia.latchHours = cia.todHours;
            cia.todLatched = true;
        }
        const latched = cia.todLatched;
        switch (reg) {
            case 0x08:
                if (sideEffects) cia.todLatched = false;
                return latched ? cia.latchTenths : cia.todTenths;
            case 0x09: return latched ? cia.latchSeconds : cia.todSeconds;
            case 0x0A: return latched ? cia.latchMinutes : cia.todMinutes;
            default: return latched ? cia.latchHours : cia.todHours;
        }
    }

    // CRB bit 7 points writes at the alarm. Otherwise writing the hours stops
    // the clock and writing the tenths starts it.
    writeTOD(cia, reg, val) {
        const toAlarm = (cia.crb & 0x80) !== 0;
        val &= reg === 0x08 ? 0x0F : reg === 0x0B ? 0x9F : 0x7F;
        if (!toAlarm) {
            if (reg === 0x0B) {
                cia.todStopped = true;
                // The 6526 inverts AM/PM when the clock is set to 12.
                if ((val & 0x1F) === 0x12) val ^= 0x80;
            } else if (reg === 0x08 && cia.todStopped) {
                cia.todStopped = false;
                cia.todMainsTicks = 0;
            }
        }
        let previous;
        switch (reg) {
            case 0x08:
                if (toAlarm) { previous = cia.alarmTenths; cia.alarmTenths = val; }
                else { previous = cia.todTenths; cia.todTenths = val; }
                break;
            case 0x09:
                if (toAlarm) { previous = cia.alarmSeconds; cia.alarmSeconds = val; }
                else { previous = cia.todSeconds; cia.todSeconds = val; }
                break;
            case 0x0A:
                if (toAlarm) { previous = cia.alarmMinutes; cia.alarmMinutes = val; }
                else { previous = cia.todMinutes; cia.todMinutes = val; }
                break;
            default:
                if (toAlarm) { previous = cia.alarmHours; cia.alarmHours = val; }
                else { previous = cia.todHours; cia.todHours = val; }
        }
        if (previous !== val) this.checkTODAlarm(cia);
    }

    //
    // Monomorphic hot-path CIA timer ticks (no dynamic bracket property lookups).
    //
    tickTimerA(cia, cycles, triggerInterrupt = null) {
        if (cia.timerADelay > 0) {
            const waited = Math.min(cia.timerADelay, cycles);
            cia.timerADelay -= waited;
            cycles -= waited;
        }
        let counter = cia.timerACounter - cycles;
        if (counter >= 0) {
            cia.timerACounter = counter;
            return 0;
        }
        // A timer counts through zero. Account for every reload when a
        // whole instruction or Bad Line stall crosses several periods.
        const period = cia.timerALatch + 1;
        let underflows = Math.ceil(-counter / period);
        counter += underflows * period;
        cia.icrData |= 0x01;

        // One-shot mode: stop timer after underflow (CR bit 3)
        if (cia.cra & 0x08) {
            underflows = 1;
            counter = cia.timerALatch;
            cia.timerARunning = false;
            cia.cra &= ~0x01;
        }
        cia.timerACounter = counter;

        if (cia.timerAIrqEnabled) {
            cia.icrData |= 0x80;
            if (triggerInterrupt) triggerInterrupt();
            else if (cia.isCIA2) this.updateNMI();
            else this.updateIRQLine();
        }
        return underflows;
    }

    tickTimerB(cia, cycles, triggerInterrupt = null) {
        if (cia.timerBDelay > 0) {
            const waited = Math.min(cia.timerBDelay, cycles);
            cia.timerBDelay -= waited;
            cycles -= waited;
        }
        let counter = cia.timerBCounter - cycles;
        if (counter >= 0) {
            cia.timerBCounter = counter;
            return 0;
        }
        const period = cia.timerBLatch + 1;
        let underflows = Math.ceil(-counter / period);
        counter += underflows * period;
        cia.icrData |= 0x02;

        if (cia.crb & 0x08) {
            underflows = 1;
            counter = cia.timerBLatch;
            cia.timerBRunning = false;
            cia.crb &= ~0x01;
        }
        cia.timerBCounter = counter;

        if (cia.timerBIrqEnabled) {
            cia.icrData |= 0x80;
            if (triggerInterrupt) triggerInterrupt();
            else if (cia.isCIA2) this.updateNMI();
            else this.updateIRQLine();
        }
        return underflows;
    }

    //
    // Tick a CIA timer and handle underflow (retained for callers and tests)
    // @param {Object} cia - CIA state object (this.cia1 or this.cia2)
    // @param {string} timer - 'A' or 'B'
    // @param {number} cycles - Number of cycles to tick
    // @param {Function} triggerInterrupt - Function to call when interrupt fires
    // @returns {number} Underflow count (Timer B may count these rather than phi2)
    //
    tickCIATimer(cia, timer, cycles, triggerInterrupt) {
        return timer === 'A'
            ? this.tickTimerA(cia, cycles, triggerInterrupt)
            : this.tickTimerB(cia, cycles, triggerInterrupt);
    }

    //
    // Tick Timer B when it's counting Timer A underflows
    // @param {Object} cia - CIA state object
    // @param {Function} triggerInterrupt - Function to call when interrupt fires
    //
    tickCIATimerBFromA(cia, triggerInterrupt, underflows = 1) {
        return this.tickTimerB(cia, underflows, triggerInterrupt);
    }

    //
    // Add a key to the keyboard buffer
    //
    addKey(petscii) {
        const len = this.ram[KEYBUF_LEN_ADDR];
        if (len < 10) {
            this.ram[KEYBUF_ADDR + len] = petscii & 0xFF;
            this.ram[KEYBUF_LEN_ADDR] = len + 1;
        }
    }

    //
    // Press or release a key in the C64 keyboard matrix
    //
    // This is the physical-key path: the KERNAL's scan routine sees the matrix
    // and converts it to PETSCII itself, so shifted characters, key repeat and
    // direct matrix reads by games all behave as they do on real hardware.
    // For synthetic typing that should bypass the scan, use addKey() instead.
    //
    // @param {number} row - Matrix row 0-7 (CIA1 port A line)
    // @param {number} col - Matrix column 0-7 (CIA1 port B line)
    // @param {boolean} pressed - True to press, false to release
    //
    setKey(row, col, pressed) {
        if (row < 0 || row > 7 || col < 0 || col > 7) return;
        if (pressed) {
            this.keyboardMatrix[row] &= ~(1 << col);
        } else {
            this.keyboardMatrix[row] |= (1 << col);
        }
    }

    //
    // Release every key in the matrix. Used when the page loses focus, so keys
    // held at that moment do not stick down.
    //
    releaseAllKeys() {
        this.keyboardMatrix.fill(0xFF);
    }

    //
    // Press the RUN/STOP key (matrix row 7, column 7) for a short moment
    //
    pressStop() {
        this.setKey(7, 7, true);
        setTimeout(() => this.setKey(7, 7, false), 150);
    }

    //
    // Press RESTORE. It is not in the keyboard matrix: it pulls the NMI line
    // through a 556 timer, wire-ORed with CIA2's interrupt output. NMI is
    // edge-triggered, so while CIA2 (or a cartridge) holds the line low RESTORE does nothing.
    // With RUN/STOP held in the matrix, the KERNAL's NMI handler warm-starts
    // BASIC.
    //
    pressRestore() {
        if (this.cia2.nmiLine) this.cpu.triggerNMI();
    }

    //
    // Set joystick state
    // @param {number} port - Joystick port (1 or 2)
    // @param {Object} state - Joystick state { up, down, left, right, fire }
    //
    // Each direction/button is a boolean (true = pressed)
    // Joystick bits are active LOW in the hardware
    //
    setJoystick(port, state) {
        // Build the joystick byte (active LOW)
        // Bit 0: Up
        // Bit 1: Down
        // Bit 2: Left
        // Bit 3: Right
        // Bit 4: Fire
        let value = 0xFF;
        if (state.up) value &= ~0x01;
        if (state.down) value &= ~0x02;
        if (state.left) value &= ~0x04;
        if (state.right) value &= ~0x08;
        if (state.fire) value &= ~0x10;

        if (port === 1) {
            this.joystick1 = value;
        } else if (port === 2) {
            this.joystick2 = value;
        }
    }

    //
    // Press a single joystick direction or fire button
    // @param {number} port - Joystick port (1 or 2)
    // @param {string} button - Button name: 'up', 'down', 'left', 'right', 'fire'
    // @param {boolean} pressed - True if pressed, false if released
    //
    setJoystickButton(port, button, pressed) {
        const bitMask = {
            up: 0x01,
            down: 0x02,
            left: 0x04,
            right: 0x08,
            fire: 0x10
        };

        const mask = bitMask[button];
        if (!mask) return;

        const joy = port === 1 ? 'joystick1' : 'joystick2';
        if (pressed) {
            this[joy] &= ~mask;  // Active LOW: clear bit to press
        } else {
            this[joy] |= mask;   // Set bit to release
        }
    }

    //
    // Draw a raster line and advance the VIC's text row counters past it.
    // Every line is drawn exactly once, in order. Headless machines skip pixel
    // output while keeping Bad Line / DEN latching intact.
    //
    drawRasterLine(line, lastLineOfFrame) {
        const vic = this.vic;
        if (!this.headless) {
            const badLine = vic.badLineStunned || vic.renderer.checkBadLine(this, line);
            vic.renderer.renderScanline(vic.frameBuffer, this, line, badLine);
            if (line === lastLineOfFrame) {
                vic.renderer.fillBelowLastLine(vic.frameBuffer, this, lastLineOfFrame);
            }
        } else {
            if (line === 0) vic.renderer.badLinesEnabled = false;
            else if (line === 0x30 && (this.io[0x011] & 0x10)) vic.renderer.badLinesEnabled = true;
        }
        vic.drawnLine = line;
    }

    //
    // Advance CIAs, VIC-II raster line, raster IRQs, scanline rendering and
    // (when buffered audio is active) interleaved SID audio by `cycles`.
    //
    advanceHardware(cycles, clockAudio = true) {
        const cia1 = this.cia1;
        const cia2 = this.cia2;
        const vic = this.vic;
        const cyclesPerRasterLine = this._cyclesPerLine;
        const cyclesPerFullFrame = this._cyclesPerFullFrame;
        const lastLineOfFrame = this._linesPerFrame - 1;

        this._frameCyclesExecuted += cycles;

        if (cycles > 0) {
            // Tick CIA1 Timer A
            if (cia1.timerARunning && !(cia1.cra & 0x20)) {
                const underflows = this.tickTimerA(cia1, cycles);
                if (underflows && cia1.timerBRunning && ((cia1.crb & 0x60) >= 0x40)) {
                    this.tickTimerB(cia1, underflows);
                }
            }

            // Tick CIA1 Timer B (when counting system clock - CRB bits 5-6 = 00)
            if (cia1.timerBRunning && ((cia1.crb & 0x60) === 0x00)) {
                this.tickTimerB(cia1, cycles);
            }

            // Tick CIA2 Timer A (NMI timer for sample playback)
            if (cia2.timerARunning && !(cia2.cra & 0x20)) {
                const underflows = this.tickTimerA(cia2, cycles);
                if (underflows && cia2.timerBRunning && ((cia2.crb & 0x60) >= 0x40)) {
                    this.tickTimerB(cia2, underflows);
                }
            }

            // Tick CIA2 Timer B (when counting system clock - CRB bits 5-6 = 00)
            if (cia2.timerBRunning && ((cia2.crb & 0x60) === 0x00)) {
                this.tickTimerB(cia2, cycles);
            }

            const datasette = this.datasette;
            if (datasette !== null && datasette.running) datasette.clock(cycles);

            this.mainsCycles += cycles;
            if (this.mainsCycles >= this._cyclesPerMainsTick) this.tickMains();

            vic.rasterCycle += cycles;
            if (vic.rasterCycle >= cyclesPerFullFrame) {
                vic.rasterCycle -= cyclesPerFullFrame;
            }
        }

        const currentRasterLine = (vic.rasterCycle / cyclesPerRasterLine) | 0;

        // Detect raster line change and check for match
        if (currentRasterLine !== vic.lastRasterLine) {
            // A step that went past a line's draw cycle without stopping inside
            // the line leaves it to be drawn now.
            if (vic.lastRasterLine >= 0 && vic.drawnLine !== vic.lastRasterLine) {
                this.drawRasterLine(vic.lastRasterLine, lastLineOfFrame);
            }

            // Reset Bad Line stun flag for new line
            vic.badLineStunned = false;

            // Trigger raster IRQ for the NEW line
            if (currentRasterLine === vic.rasterCompare) {
                vic.irqStatus |= 0x01;
                if (vic.irqEnable & 0x01) {
                    vic.irqStatus |= 0x80;
                }
                this.updateIRQLine();
            }

            vic.lastRasterLine = currentRasterLine;

            // Interleave SID clocking (every scanline) without subarray allocations
            if (clockAudio && this._audioBuffer && this.audioEnabled) {
                const currentCycles = this._frameCyclesExecuted;
                const cyclesSinceLast = currentCycles - this._lastSidClockCycles;
                if (cyclesSinceLast > 0) {
                    const samples = this.sid.clock(
                        cyclesSinceLast,
                        this._audioBuffer,
                        this.frameCycleStart + this._lastSidClockCycles,
                        this._audioBufferIndex
                    );
                    this._audioBufferIndex += samples;
                    this._lastSidClockCycles = currentCycles;
                }
            }
        }

        if (vic.drawnLine !== currentRasterLine
            && vic.rasterCycle - currentRasterLine * cyclesPerRasterLine >= LINE_DRAW_CYCLE) {
            this.drawRasterLine(currentRasterLine, lastLineOfFrame);
        }
    }

    //
    // Execute a single CPU instruction and keep CIA timers, VIC-II raster
    // timing, raster IRQs and scanline state in sync.
    // Returns the number of cycles executed.
    //
    step() {
        // Keep _cyclesPerLine/_cyclesPerFullFrame synced if clockFrequency was poked directly
        const timing = this.rasterTiming;
        this._cyclesPerLine = timing.cyclesPerLine;
        this._linesPerFrame = timing.linesPerFrame;
        this._cyclesPerFullFrame = timing.cyclesPerFrame;
        this._cyclesPerMainsTick = this.clockFrequency / this.mainsFrequency;

        const stepCycles = this.cpu.step();
        this.advanceHardware(stepCycles, false);
        return stepCycles;
    }

    //
    // Execute CPU cycles and generate audio samples
    // Returns the number of cycles executed
    //
    runFrame(audioBuffer = null) {
        const startCycles = this.cpu.cycles;
        this.frameCycleStart = startCycles;

        // Keep cached raster constants in sync if clockFrequency was mutated directly
        const timing = this.rasterTiming;
        const cyclesPerRasterLine = timing.cyclesPerLine;
        this._cyclesPerLine = cyclesPerRasterLine;
        this._linesPerFrame = timing.linesPerFrame;
        this._cyclesPerFullFrame = timing.cyclesPerFrame;
        this._cyclesPerMainsTick = this.clockFrequency / this.mainsFrequency;

        const wantAudio = audioBuffer !== null && this.audioEnabled;
        if (wantAudio) {
            this.sid.beginFrame();
        } else if (this.sid.writeQueueIndex < this.sid.writeQueue.length) {
            // Retire any queued writes from before this frame so the queue stays bounded.
            this.sid.beginFrame();
        }

        this._audioBuffer = wantAudio ? audioBuffer : null;
        this._audioBufferIndex = 0;
        this._lastSidClockCycles = 0;
        this._frameCyclesExecuted = 0;

        const vic = this.vic;
        const cpu = this.cpu;

        // Retain raster position and partial-line state across frame budgets.
        // The last instruction of a frame runs past its budget; taking those
        // cycles off this budget keeps every frame ending at raster line 0,
        // so the frame shown is one whole picture, never the top of one and
        // the bottom of the last.
        const budget = this.cyclesPerFrame - this.frameOvershoot;
        this.advanceHardware(0, wantAudio);
        while (this._frameCyclesExecuted < budget) {
            if (cpu.halted) break;
            const rasterLine = (vic.rasterCycle / cyclesPerRasterLine) | 0;
            if (rasterLine >= 0x30 && rasterLine <= 0xF7 && !vic.badLineStunned) {
                if (rasterLine === 0x30 && (this.io[0x011] & 0x10)) {
                    vic.renderer.badLinesEnabled = true;
                }
                const lineCycle = vic.rasterCycle - rasterLine * cyclesPerRasterLine;
                if (lineCycle >= 14 && vic.renderer.checkBadLine(this, rasterLine)) {
                    const stunCycles = 40;
                    vic.badLineStunned = true;
                    cpu.cycles += stunCycles;
                    this.advanceHardware(stunCycles, wantAudio);
                    continue;
                }
            }
            this.advanceHardware(cpu.step(), wantAudio);
        }
        const cyclesExecuted = this._frameCyclesExecuted;
        this.frameOvershoot = Math.max(0, cyclesExecuted - budget);

        // Generate remaining audio samples (or silently advance Voice 3 when muted)
        if (wantAudio) {
            const cyclesSinceLast = cyclesExecuted - this._lastSidClockCycles;
            if (cyclesSinceLast > 0) {
                this._audioBufferIndex += this.sid.clock(
                    cyclesSinceLast,
                    audioBuffer,
                    this.frameCycleStart + this._lastSidClockCycles,
                    this._audioBufferIndex
                );
            }
        } else {
            const delta = this.cpu.cycles - this.sid.currentCycle;
            if (delta > 0) {
                this.sid.clockSilent(delta, this.sid.currentCycle);
            } else {
                this.sid.applyPendingWrites();
            }
        }

        this._audioBuffer = null;

        // Number of audio samples written into audioBuffer by this frame.
        this.audioSamplesGenerated = this._audioBufferIndex;

        return cyclesExecuted;
    }

    //
    // Clock the SID and generate audio samples (Int16 output)
    // Uses the correct start cycle from the last frame for proper write timing
    //
    generateAudio(buffer) {
        if (!this.audioEnabled) {
            buffer.fill(0);
            return buffer.length;
        }
        return this.sid.clock(this.cyclesPerFrame, buffer, this.frameCycleStart);
    }

    //
    // Load code into RAM at specified address
    // This is a generic method for loading PRG files, PSID drivers, or any binary data.
    // It writes physical RAM, including beneath ROM/I/O, without touching chips.
    //
    // @param {Uint8Array|Array} data - The binary data to load
    // @param {number} address - The starting address in RAM
    //
    loadCode(data, address) {
        if (address >= 0 && address + data.length <= this.ram.length) {
            this.ram.set(data, address);
            return;
        }
        for (let i = 0; i < data.length; i++) {
            const dst = address + i;
            if (dst >= 0 && dst < this.ram.length) this.ram[dst] = data[i];
        }
    }

    //
    // Load a PRG file (first 2 bytes are load address, little-endian)
    //
    // @param {Uint8Array|Array} data - The PRG file data including the 2-byte header
    // @returns {number} The load address
    //
    loadPrg(data) {
        if (!data || data.length < 2) {
            throw new RangeError('PRG data must contain a 2-byte load address');
        }
        const loadAddress = data[0] | (data[1] << 8);
        const payload = data instanceof Uint8Array ? data.subarray(2) : data.slice(2);
        this.loadCode(payload, loadAddress);
        return loadAddress;
    }

    //
    // Load a PRG the way LOAD leaves memory. A program loaded at the start of
    // BASIC text also moves the variable, array and string pointers past its
    // end; without that, the first variable RUN creates overwrites the program.
    //
    // @param {Uint8Array|Array} data - The PRG file data including the 2-byte header
    // @returns {{loadAddress: number, endAddress: number, basic: boolean}}
    //   endAddress is the first byte after the program
    //
    loadProgram(data) {
        const loadAddress = this.loadPrg(data);
        const endAddress = loadAddress + data.length - 2;
        const basicStart = this.ram[0x2b] | (this.ram[0x2c] << 8);
        const basic = loadAddress === basicStart;
        if (basic) {
            for (const pointer of [0x2d, 0x2f, 0x31]) {
                this.ram[pointer] = endAddress & 0xff;
                this.ram[pointer + 1] = (endAddress >> 8) & 0xff;
            }
        }
        return { loadAddress, endAddress, basic };
    }

    //
    // Legacy typed-array loader: install without resetting the running machine.
    // Use the same parser and mapping as loadCartridge(), which also cold-boots.
    //
    // @param {Uint8Array} data - The CRT file data
    // @returns {object} Cartridge info (name, type, chips loaded)
    //
    loadCrt(data) {
        const bytes = data instanceof Uint8Array ? data : new Uint8Array(data);
        const cartridge = new Cartridge();
        const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
        if (!cartridge.load(buffer)) {
            throw new Error('Invalid CRT file');
        }
        this.cartridge = cartridge;
        this.cartRomL = null;
        this.cartRomH = null;
        this.updateCartridgeMapping();
        return {
            name: cartridge.name,
            type: cartridge.hardwareType,
            exrom: cartridge.exrom,
            game: cartridge.game,
            chips: cartridge.banks.map(bank => ({
                type: bank.type, bank: bank.bankNumber, loadAddr: bank.loadAddress, size: bank.size
            }))
        };
    }

    //
    // Remove the currently loaded cartridge
    //
    removeCartridge() {
        if (this.cartridge) this.cartridge.eject();
        this.cartridge = null;
        this.cartRomL = null;
        this.cartRomH = null;
        this.cartGame = true;
        this.cartExrom = true;
        this.updateMemoryMap();
        this.updateNMI();
    }
}
