//
// @fileoverview CRT Cartridge Support for Turbo8bit
// @module emulator/cartridge
//
// This module provides C64 cartridge (.CRT) file format support:
// - CRT header parsing (64-byte header with signature, type, EXROM/GAME lines)
// - CHIP packet parsing (ROM banks with type, bank number, load address)
// - Bank switching for various cartridge types
// - Memory mapping based on EXROM/GAME line states
//
// Supported cartridge types:
// - Type 0: Normal cartridge (8K/16K)
// - Type 1: Action Replay
// - Type 3: Final Cartridge III
// - Type 5: Ocean type 1
// - Type 15: C64 Game System (System 3)
// - Type 17: Dinamic
// - Type 19: Magic Desk, Domark, HES Australia
// - And more...
//
// @see https://ist.uwaterloo.ca/~schepers/formats/CRT.TXT
// @see https://www.turbo8bit.com/
//

// ============================================================================
// CRT HEADER CONSTANTS
// ============================================================================

// CRT file signature
export const CRT_SIGNATURE = 'C64 CARTRIDGE   ';

// Header offsets
export const CRT_HEADER = {
    SIGNATURE: 0x0000,      // 16 bytes: "C64 CARTRIDGE   "
    HEADER_LENGTH: 0x0010,  // 4 bytes: Header length (usually 0x40)
    VERSION: 0x0014,        // 2 bytes: Version (high/low, usually 01.00)
    HARDWARE_TYPE: 0x0016,  // 2 bytes: Cartridge hardware type
    EXROM: 0x0018,          // 1 byte: EXROM line status
    GAME: 0x0019,           // 1 byte: GAME line status
    RESERVED: 0x001A,       // 6 bytes: Reserved
    NAME: 0x0020,           // 32 bytes: Cartridge name (null-padded)
    CHIPS_START: 0x0040     // CHIP packets start here
};

// CHIP packet header offsets (relative to packet start)
export const CHIP_HEADER = {
    SIGNATURE: 0x0000,      // 4 bytes: "CHIP"
    PACKET_LENGTH: 0x0004,  // 4 bytes: Total packet length (header + ROM data)
    CHIP_TYPE: 0x0008,      // 2 bytes: Chip type (0=ROM, 1=RAM, 2=Flash)
    BANK_NUMBER: 0x000A,    // 2 bytes: Bank number
    LOAD_ADDRESS: 0x000C,   // 2 bytes: Starting load address
    ROM_SIZE: 0x000E,       // 2 bytes: ROM image size
    ROM_DATA: 0x0010        // ROM data starts here
};

// Chip types
export const CHIP_TYPE = {
    ROM: 0,
    RAM: 1,
    FLASH: 2
};

// ============================================================================
// CARTRIDGE HARDWARE TYPES
// ============================================================================

export const CARTRIDGE_TYPE = {
    NORMAL: 0,
    ACTION_REPLAY: 1,
    KCS_POWER: 2,
    FINAL_CARTRIDGE_III: 3,
    SIMONS_BASIC: 4,
    OCEAN_TYPE_1: 5,
    EXPERT: 6,
    FUN_PLAY: 7,
    SUPER_GAMES: 8,
    ATOMIC_POWER: 9,
    EPYX_FASTLOAD: 10,
    WESTERMANN: 11,
    REX_UTILITY: 12,
    FINAL_CARTRIDGE_I: 13,
    MAGIC_FORMEL: 14,
    C64_GAME_SYSTEM: 15,
    WARPSPEED: 16,
    DINAMIC: 17,
    ZAXXON: 18,
    MAGIC_DESK: 19,
    SUPER_SNAPSHOT_5: 20,
    COMAL_80: 21,
    STRUCTURED_BASIC: 22,
    ROSS: 23,
    DELA_EP64: 24,
    DELA_EP7X8: 25,
    DELA_EP256: 26,
    REX_EP256: 27,
    EASYFLASH: 32
};

// Cartridge type names for display
export const CARTRIDGE_TYPE_NAMES = {
    [CARTRIDGE_TYPE.NORMAL]: 'Normal cartridge',
    [CARTRIDGE_TYPE.ACTION_REPLAY]: 'Action Replay',
    [CARTRIDGE_TYPE.KCS_POWER]: 'KCS Power Cartridge',
    [CARTRIDGE_TYPE.FINAL_CARTRIDGE_III]: 'Final Cartridge III',
    [CARTRIDGE_TYPE.SIMONS_BASIC]: 'Simons Basic',
    [CARTRIDGE_TYPE.OCEAN_TYPE_1]: 'Ocean type 1',
    [CARTRIDGE_TYPE.EXPERT]: 'Expert Cartridge',
    [CARTRIDGE_TYPE.FUN_PLAY]: 'Fun Play / Power Play',
    [CARTRIDGE_TYPE.SUPER_GAMES]: 'Super Games',
    [CARTRIDGE_TYPE.ATOMIC_POWER]: 'Atomic Power',
    [CARTRIDGE_TYPE.EPYX_FASTLOAD]: 'Epyx Fastload',
    [CARTRIDGE_TYPE.WESTERMANN]: 'Westermann Learning',
    [CARTRIDGE_TYPE.REX_UTILITY]: 'Rex Utility',
    [CARTRIDGE_TYPE.FINAL_CARTRIDGE_I]: 'Final Cartridge I',
    [CARTRIDGE_TYPE.MAGIC_FORMEL]: 'Magic Formel',
    [CARTRIDGE_TYPE.C64_GAME_SYSTEM]: 'C64 Game System',
    [CARTRIDGE_TYPE.EASYFLASH]: 'EasyFlash',
    [CARTRIDGE_TYPE.WARPSPEED]: 'WarpSpeed',
    [CARTRIDGE_TYPE.DINAMIC]: 'Dinamic',
    [CARTRIDGE_TYPE.ZAXXON]: 'Zaxxon / Super Zaxxon',
    [CARTRIDGE_TYPE.MAGIC_DESK]: 'Magic Desk / Domark / HES',
    [CARTRIDGE_TYPE.SUPER_SNAPSHOT_5]: 'Super Snapshot 5',
    [CARTRIDGE_TYPE.COMAL_80]: 'Comal-80',
    [CARTRIDGE_TYPE.STRUCTURED_BASIC]: 'Structured Basic',
    [CARTRIDGE_TYPE.ROSS]: 'Ross',
    [CARTRIDGE_TYPE.DELA_EP64]: 'Dela EP64',
    [CARTRIDGE_TYPE.DELA_EP7X8]: 'Dela EP7x8',
    [CARTRIDGE_TYPE.DELA_EP256]: 'Dela EP256',
    [CARTRIDGE_TYPE.REX_EP256]: 'Rex EP256'
};

// ============================================================================
// MEMORY CONFIGURATION TABLE
// ============================================================================
//
// Based on EXROM/GAME line states, the C64 memory map changes.
// This table shows what appears at each memory range.
//
// Legend: L=ROML, H=ROMH, G=GAME, E=EXROM
//
// LHGE   Memory Configuration
// ----   --------------------
// 1111   Default (no cartridge)
// 101X   8K cartridge (ROML at $8000-$9FFF)
// 1000   16K cartridge (ROML at $8000, ROMH at $A000)
// XX01   Ultimax mode (ROML at $8000, ROMH at $E000)
//

export const MEMORY_CONFIG = {
    // EXROM=0, GAME=1: 8K cartridge mode
    // ROML mapped at $8000-$9FFF
    MODE_8K: { exrom: 0, game: 1, romlAddr: 0x8000, romhAddr: null },

    // EXROM=0, GAME=0: 16K cartridge mode
    // ROML at $8000-$9FFF, ROMH at $A000-$BFFF
    MODE_16K: { exrom: 0, game: 0, romlAddr: 0x8000, romhAddr: 0xA000 },

    // EXROM=1, GAME=0: Ultimax mode
    // ROML at $8000-$9FFF, ROMH at $E000-$FFFF
    MODE_ULTIMAX: { exrom: 1, game: 0, romlAddr: 0x8000, romhAddr: 0xE000 },

    // EXROM=1, GAME=1: No cartridge (default)
    MODE_OFF: { exrom: 1, game: 1, romlAddr: null, romhAddr: null }
};

// The Epyx FastLoad's capacitor hides the ROM this long after its last use
const EPYX_CAPACITOR_CYCLES = 512;

// ============================================================================
// RAW ROM DUMPS
// ============================================================================

// "CBM80" in PETSCII, which the KERNAL looks for at $8004 before starting a
// cartridge
const AUTOSTART_MARK = [0xC3, 0xC2, 0xCD, 0x38, 0x30];

//
// Some .crt files are a bare ROM dump. A 4KB, 8KB or 16KB one that starts
// with the autostart mark can only be a generic cartridge at $8000; anything
// larger needs bank switching that nothing in the file describes.
//
function isRawCartridge(bytes) {
    return [0x1000, 0x2000, 0x4000].includes(bytes.length)
        && AUTOSTART_MARK.every((byte, i) => bytes[4 + i] === byte);
}

// A bare ROM dump as the CRT file it should have been.
function wrapRawCartridge(rom) {
    const file = new Uint8Array(CRT_HEADER.CHIPS_START + CHIP_HEADER.ROM_DATA + rom.length);
    const view = new DataView(file.buffer);
    const chip = CRT_HEADER.CHIPS_START;
    file.set([...CRT_SIGNATURE].map(ch => ch.charCodeAt(0)));
    view.setUint32(CRT_HEADER.HEADER_LENGTH, CRT_HEADER.CHIPS_START);
    file[CRT_HEADER.VERSION] = 1;
    file[CRT_HEADER.GAME] = rom.length === 0x4000 ? 0 : 1;
    file.set([0x43, 0x48, 0x49, 0x50], chip);  // "CHIP"
    view.setUint32(chip + CHIP_HEADER.PACKET_LENGTH, CHIP_HEADER.ROM_DATA + rom.length);
    view.setUint16(chip + CHIP_HEADER.LOAD_ADDRESS, 0x8000);
    view.setUint16(chip + CHIP_HEADER.ROM_SIZE, rom.length);
    file.set(rom, chip + CHIP_HEADER.ROM_DATA);
    return file.buffer;
}

// ============================================================================
// CHIP BANK CLASS
// ============================================================================

//
// Represents a single ROM/RAM chip bank from a CRT file
//
export class ChipBank {
    constructor() {
        this.type = CHIP_TYPE.ROM;    // Chip type (ROM/RAM/Flash)
        this.bankNumber = 0;           // Bank number
        this.loadAddress = 0x8000;     // Starting load address
        this.size = 0;                 // ROM size in bytes
        this.data = null;              // Uint8Array of ROM data
    }
}

// ============================================================================
// CARTRIDGE CLASS
// ============================================================================

//
// C64 Cartridge - Handles CRT file loading and bank switching
//
// Manages:
// - CRT file parsing
// - Multiple ROM banks
// - Bank switching logic per cartridge type
// - EXROM/GAME line control
// - Memory mapping
//
export class Cartridge {
    constructor() {
        // Header info
        this.name = '';
        this.version = { major: 1, minor: 0 };
        this.hardwareType = CARTRIDGE_TYPE.NORMAL;

        // Control lines
        this.exrom = 1;  // EXROM line (active low: 0 = active)
        this.game = 1;   // GAME line (active low: 0 = active)

        // Original header values (for reset)
        this.headerExrom = 1;
        this.headerGame = 1;

        // ROM banks
        this.banks = [];          // Array of ChipBank objects
        this.currentBank = 0;     // Currently selected bank
        this.romlBank = null;     // Current ROML bank (if any)
        this.romhBank = null;     // Current ROMH bank (if any)

        // Cartridge state
        this.enabled = false;
        this.ultimaxMode = false;
        this.registerLocked = false;  // Control register ignores writes until reset

        // Freezer cartridges (Action Replay, Atomic Power, Final Cartridge III)
        this.ram = null;       // Cartridge RAM, in 8KB banks
        this.ramBank = 0;      // Which of them is mapped
        this.ramBase = 0;      // Where that RAM is mapped: $8000, $A000 or 0 (nowhere)
        this.nmiLow = false;   // Cartridge is holding the C64's /NMI line low

        // EasyFlash-specific state
        this.easyFlashRAM = null;     // 256 bytes RAM at I/O-2 ($DF00-$DFFF)
        this.easyFlashJumper = false; // EasyFlash jumper (active = boot mode)
        this.easyFlashControl = 0;    // Control register at $DE02

        // Epyx FastLoad: the cycle its capacitor charges and hides the ROM,
        // or null until the first access after a reset
        this.epyxOffCycle = null;
    }

    //
    // Load a CRT file from an ArrayBuffer
    // @param {ArrayBuffer} data - Raw CRT file data
    // @returns {boolean} True if loaded successfully
    //
    load(data) {
        if (!data || data.byteLength < CRT_HEADER.CHIPS_START) {
            console.error('CRT file too short for header');
            return false;
        }
        if (isRawCartridge(new Uint8Array(data))) data = wrapRawCartridge(new Uint8Array(data));
        const view = new DataView(data);
        const bytes = new Uint8Array(data);

        // Verify signature
        let signature = '';
        for (let i = 0; i < 16; i++) {
            signature += String.fromCharCode(bytes[i]);
        }
        if (signature !== CRT_SIGNATURE) {
            console.error('Invalid CRT signature:', signature);
            return false;
        }

        // Parse header
        // Some old tools wrote $20 here, but still put the first CHIP at $40.
        let headerLength = view.getUint32(CRT_HEADER.HEADER_LENGTH, false);
        if (headerLength === 0x20) headerLength = CRT_HEADER.CHIPS_START;
        if (headerLength < CRT_HEADER.CHIPS_START || headerLength > data.byteLength) {
            console.error('Invalid CRT header length:', headerLength);
            return false;
        }
        this.version.major = bytes[CRT_HEADER.VERSION];
        this.version.minor = bytes[CRT_HEADER.VERSION + 1];
        this.hardwareType = view.getUint16(CRT_HEADER.HARDWARE_TYPE, false);
        this.exrom = bytes[CRT_HEADER.EXROM];
        this.game = bytes[CRT_HEADER.GAME];

        // Store original header values for reset
        this.headerExrom = this.exrom;
        this.headerGame = this.game;

        // Parse name (32 bytes, null-terminated)
        this.name = '';
        for (let i = 0; i < 32; i++) {
            const c = bytes[CRT_HEADER.NAME + i];
            if (c === 0) break;
            this.name += String.fromCharCode(c);
        }

        // Parse CHIP packets
        this.banks = [];
        let offset = headerLength;

        while (offset < data.byteLength) {
            if (offset + CHIP_HEADER.ROM_DATA > data.byteLength) {
                console.error(`Truncated CHIP header at offset ${offset}`);
                break;
            }
            // Check for CHIP signature
            const chipSig = String.fromCharCode(
                bytes[offset], bytes[offset + 1],
                bytes[offset + 2], bytes[offset + 3]
            );
            if (chipSig !== 'CHIP') {
                console.warn(`Expected CHIP signature at offset ${offset}, got "${chipSig}"`);
                break;
            }

            const packetLength = view.getUint32(offset + CHIP_HEADER.PACKET_LENGTH, false);
            const chipType = view.getUint16(offset + CHIP_HEADER.CHIP_TYPE, false);
            const bankNumber = view.getUint16(offset + CHIP_HEADER.BANK_NUMBER, false);
            const loadAddress = view.getUint16(offset + CHIP_HEADER.LOAD_ADDRESS, false);
            const romSize = view.getUint16(offset + CHIP_HEADER.ROM_SIZE, false);

            // Sanity-check the size from the (potentially malformed) file
            // before we slice. A 16KB ROM bank is the C64 maximum.
            if (romSize === 0 || romSize > 0x4000) {
                console.error(`Invalid CHIP ROM size ${romSize} at offset ${offset}`);
                break;
            }
            // Dumps in circulation get the packet length wrong, or declare
            // 16KB and hold 8KB. The packet length counts only where another
            // packet or the end of the file follows it; a last ROM cut short
            // at a whole 4KB is kept as the smaller ROM it is.
            const dataStart = offset + CHIP_HEADER.ROM_DATA;
            const size = Math.min(romSize, data.byteLength - dataStart);
            if (size === 0 || (size < romSize && size % 0x1000 !== 0)) {
                console.error(`Truncated CHIP ROM at offset ${offset}`);
                break;
            }
            const packetEnd = offset + packetLength;
            const packetFits = packetEnd >= dataStart + size && (packetEnd === data.byteLength ||
                String.fromCharCode(...bytes.subarray(packetEnd, packetEnd + 4)) === 'CHIP');

            const bank = new ChipBank();
            bank.type = chipType;
            bank.bankNumber = bankNumber;
            bank.loadAddress = loadAddress;
            bank.size = size;
            bank.data = bytes.slice(dataStart, dataStart + size);

            this.banks.push(bank);

            offset = packetFits ? packetEnd : dataStart + size;
        }

        if (this.banks.length === 0) {
            console.error('No CHIP packets found in CRT file');
            return false;
        }

        const totalBytes = this.banks.reduce((sum, bank) => sum + bank.size, 0);
        console.log(
            `Loaded CRT: "${this.name}" (${CARTRIDGE_TYPE_NAMES[this.hardwareType] || 'Unknown'}, ` +
            `${this.banks.length} bank${this.banks.length === 1 ? '' : 's'}, ${totalBytes} bytes)`
        );

        // Initialize cartridge state
        this.enabled = true;
        this.currentBank = 0;
        this.ultimaxMode = (this.exrom === 1 && this.game === 0);
        this.resetControlRegister();

        // Initialize EasyFlash-specific state
        if (this.hardwareType === CARTRIDGE_TYPE.EASYFLASH) {
            this.easyFlashRAM = new Uint8Array(256);  // 256 bytes RAM at I/O-2 ($DF00-$DFFF)
            this.easyFlashJumper = true;  // Boot jumper enabled (directly start cart)
            this.easyFlashControl = 0;    // Control register at $DE02
            // Respect the CRT header's mode - Ultimax carts use EXROM=1, GAME=0
            // The jumper controls whether cart boots immediately, not the mode
            // Keep ultimaxMode from header settings
        }

        // Set initial bank mapping
        this.updateBankMapping();

        return true;
    }

    //
    // The reset line clears a cartridge's control register, whatever lines
    // the CRT header asks for (many say both are inactive), and unlocks every
    // kind of register.
    // @private
    //
    resetControlRegister() {
        this.registerLocked = false;
        this.ram = null;
        this.ramBank = 0;
        this.ramBase = 0;
        this.nmiLow = false;
        this.epyxOffCycle = null;
        switch (this.hardwareType) {
            case CARTRIDGE_TYPE.ACTION_REPLAY:
            case CARTRIDGE_TYPE.ATOMIC_POWER:
                this.ram = new Uint8Array(0x2000);
                this.setLines(0, 1);
                break;
            case CARTRIDGE_TYPE.KCS_POWER:
                this.ram = new Uint8Array(0x80);
                this.setLines(0, 0);
                break;
            case CARTRIDGE_TYPE.SUPER_SNAPSHOT_5:
                this.ram = new Uint8Array(0x8000);
                this.ramBase = 0x8000;
                this.setLines(1, 0);
                break;
            case CARTRIDGE_TYPE.FINAL_CARTRIDGE_I:
            case CARTRIDGE_TYPE.FINAL_CARTRIDGE_III:
            case CARTRIDGE_TYPE.WESTERMANN:
            case CARTRIDGE_TYPE.COMAL_80:
                this.setLines(0, 0);
                break;
        }
    }

    // Drive the /EXROM and /GAME lines (0 = active).
    setLines(exrom, game) {
        this.exrom = exrom;
        this.game = game;
        this.ultimaxMode = exrom === 1 && game === 0;
    }

    // Atomic Power is an Action Replay with one more memory mode.
    isActionReplay() {
        return this.hardwareType === CARTRIDGE_TYPE.ACTION_REPLAY
            || this.hardwareType === CARTRIDGE_TYPE.ATOMIC_POWER;
    }

    //
    // Update ROML/ROMH bank mapping based on current bank selection
    // @private
    //
    updateBankMapping() {
        this.romlBank = null;
        this.romhBank = null;

        for (const bank of this.banks) {
            // Zaxxon switches its ROMH only
            const fixed = this.hardwareType === CARTRIDGE_TYPE.ZAXXON && bank.loadAddress === 0x8000;
            if (fixed || bank.bankNumber === this.currentBank) {
                if (bank.loadAddress === 0x8000) {
                    this.romlBank = bank;
                    // For 16KB banks (size 16384), the same bank also provides ROMH
                    // at offset $2000 into the bank data
                    if (bank.size === 16384) {
                        this.romhBank = bank;
                    }
                } else if (bank.loadAddress === 0xA000) {
                    this.romhBank = bank;
                } else if (bank.loadAddress === 0xE000 || bank.loadAddress === 0xF000) {
                    // Ultimax mode - ROMH at $E000 or $F000
                    this.romhBank = bank;
                }
            }
        }
        // An Action Replay's or Ocean's one ROM answers both chip selects.
        if (this.isActionReplay() || this.hardwareType === CARTRIDGE_TYPE.OCEAN_TYPE_1) {
            this.romhBank ??= this.romlBank;
            this.romlBank ??= this.romhBank;
        }
    }

    //
    // Get the current memory configuration based on EXROM/GAME lines
    // @returns {Object} Memory configuration
    //
    getMemoryConfig() {
        if (this.exrom === 0 && this.game === 1) {
            return MEMORY_CONFIG.MODE_8K;
        } else if (this.exrom === 0 && this.game === 0) {
            return MEMORY_CONFIG.MODE_16K;
        } else if (this.exrom === 1 && this.game === 0) {
            return MEMORY_CONFIG.MODE_ULTIMAX;
        }
        return MEMORY_CONFIG.MODE_OFF;
    }

    //
    // Read a byte from cartridge ROM
    // @param {number} addr - Address to read (0x0000-0xFFFF)
    // @param {boolean} [sideEffects] - A CPU read, which some cartridges
    //   watch, rather than one for display or by the VIC-II
    // @param {number} [cycle] - The CPU cycle of that read
    // @returns {number|null} Byte value or null if not mapped
    //
    read(addr, sideEffects = false, cycle = 0) {
        if (!this.enabled) return null;

        if (sideEffects && addr < 0xA000) {
            if (this.hardwareType === CARTRIDGE_TYPE.ZAXXON) {
                // Where the CPU reads ROML ($8000 or $9000) selects the ROMH bank
                this.currentBank = (addr >> 12) & 1;
                this.updateBankMapping();
            } else if (this.hardwareType === CARTRIDGE_TYPE.EPYX_FASTLOAD) {
                if (this.epyxOffCycle !== null && cycle > this.epyxOffCycle) {
                    this.enabled = false;
                    return null;
                }
                this.epyxOffCycle = cycle + EPYX_CAPACITOR_CYCLES;
            }
        }

        if (this.ramBase && (addr & 0xE000) === this.ramBase && this.isMapped(addr)) {
            return this.ram[(this.ramBank << 13) | (addr & 0x1FFF)];
        }

        // ROML ($8000-$9FFF): mapped whenever EXROM=0 or GAME=0. A ROM smaller
        // than its window repeats through it.
        if ((this.exrom === 0 || this.game === 0) && this.romlBank && addr >= 0x8000 && addr <= 0x9FFF) {
            return this.romlBank.data[(addr - 0x8000) % this.romlBank.size];
        }

        // ROMH ($A000-$BFFF in 16K mode, $E000-$FFFF in Ultimax mode)
        if (this.romhBank && this.game === 0) {
            // A 16KB bank holds ROMH in its second half
            const half = this.romhBank.size === 16384 ? 0x2000 : 0;
            if (this.exrom === 0 && addr >= 0xA000 && addr <= 0xBFFF) {
                return this.romhBank.data[half + (addr - 0xA000) % this.romhBank.size];
            }
            if (this.exrom === 1 && addr >= 0xE000 && addr <= 0xFFFF) {
                // 8KB ROMH sits at $E000-$FFFF (including EasyFlash banks
                // tagged $A000); 4KB ROMs loaded at $F000 sit at $F000-$FFFF.
                const base = this.romhBank.loadAddress === 0xF000 ? 0xF000 : 0xE000;
                if (addr >= base) return this.romhBank.data[half + (addr - base) % this.romhBank.size];
            }
        }

        return null;
    }

    //
    // Write to cartridge I/O space (bank switching)
    // @param {number} addr - Address written to
    // @param {number} value - Value written
    //
    write(addr, value) {
        if (this.banks.length === 0) return;
        // Most control registers still listen while the ROM is switched off, so
        // software can switch it back on. The rest lock until the next reset.
        if (this.registerLocked) return;

        // Handle bank switching based on cartridge type
        switch (this.hardwareType) {
            case CARTRIDGE_TYPE.NORMAL:
                // Normal cartridges don't have bank switching
                break;

            case CARTRIDGE_TYPE.OCEAN_TYPE_1:
                // Ocean: Write to $DE00, lower 6 bits = bank number
                if (addr === 0xDE00) {
                    this.currentBank = value & 0x3F;
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.FUN_PLAY:
                // Fun Play: write to $DE00. The bank is in bits 5-3 and 0, and
                // the CRT file numbers its banks by those register values.
                if (addr === 0xDE00) {
                    if (value === 0x86) {
                        // Disable cartridge
                        this.enabled = false;
                    } else {
                        this.enabled = true;
                        this.currentBank = value & 0x39;
                        this.updateBankMapping();
                    }
                }
                break;

            case CARTRIDGE_TYPE.SUPER_GAMES:
                // Super Games: Write to $DF00
                if (addr === 0xDF00) {
                    this.currentBank = value & 0x03;
                    // Bit 2 = cartridge off, bit 3 = lock the register
                    this.enabled = (value & 0x04) === 0;
                    this.registerLocked = (value & 0x08) !== 0;
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.C64_GAME_SYSTEM:
                // C64GS: Read from $DE00+X selects bank X
                // Write handling not typically used, but we handle the address
                if (addr >= 0xDE00 && addr <= 0xDEFF) {
                    this.currentBank = addr & 0x3F;
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.DINAMIC:
                // Dinamic: Read from $DE00+X selects bank X (similar to C64GS)
                if (addr >= 0xDE00 && addr <= 0xDEFF) {
                    this.currentBank = addr & 0x0F;
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.MAGIC_DESK:
                // Magic Desk: Write to $DE00, bit 7 set = disable ROM
                if (addr === 0xDE00) {
                    if (value & 0x80) {
                        this.enabled = false;
                    } else {
                        this.enabled = true;
                        this.currentBank = value & 0x3F;
                        this.updateBankMapping();
                    }
                }
                break;

            case CARTRIDGE_TYPE.FINAL_CARTRIDGE_III:
                // Final Cartridge III: $DFFF. Bits 0-1 = bank, 4 = /EXROM,
                // 5 = /GAME, 6 = /NMI, 7 = hide the register. Hiding it leaves
                // the bank and lines as this write set them.
                if (addr === 0xDFFF) {
                    this.currentBank = value & 0x03;
                    this.exrom = (value >> 4) & 1;
                    this.game = (value >> 5) & 1;
                    this.nmiLow = (value & 0x40) === 0;
                    this.registerLocked = (value & 0x80) !== 0;
                    this.ultimaxMode = this.exrom === 1 && this.game === 0;
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.ACTION_REPLAY:
            case CARTRIDGE_TYPE.ATOMIC_POWER:
                // Action Replay / Atomic Power: anywhere in $DE00-$DEFF.
                // Bit 0 = /GAME low, 1 = /EXROM high, 2 = cartridge off until
                // reset, 3-4 = bank, 5 = RAM in place of ROML, 6 = leave freeze
                // mode (there is no freeze button here to enter it).
                if (addr <= 0xDEFF) {
                    this.currentBank = (value >> 3) & 0x03;
                    if (this.hardwareType === CARTRIDGE_TYPE.ATOMIC_POWER && (value & 0xE7) === 0x22) {
                        // 16K mode with the RAM in place of ROMH
                        this.exrom = 0;
                        this.game = 0;
                        this.ramBase = 0xA000;
                    } else {
                        this.exrom = (value >> 1) & 1;
                        this.game = (value & 1) ^ 1;
                        this.ramBase = (value & 0x20) ? 0x8000 : 0;
                    }
                    if (value & 0x04) {
                        this.enabled = false;
                        this.registerLocked = true;
                    }
                    this.ultimaxMode = this.exrom === 1 && this.game === 0;
                    this.updateBankMapping();
                } else if (this.enabled && this.ramBase) {
                    this.ram[0x1F00 | (addr & 0xFF)] = value;
                }
                break;

            case CARTRIDGE_TYPE.SIMONS_BASIC:
                // Simons Basic: $DE00 = ROM on, $DE00 with 0 = ROM off
                if (addr === 0xDE00) {
                    if (value === 0x01) {
                        this.enabled = true;
                        this.game = 0;  // Enable 16K mode
                    } else {
                        this.game = 1;  // Back to 8K mode
                    }
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.COMAL_80:
                // Comal-80: anywhere in $DE00-$DEFF. Bits 0-1 = bank, bit 6 =
                // ROM off
                if (addr <= 0xDEFF) {
                    this.currentBank = value & 0x03;
                    this.setLines((value >> 6) & 1, (value >> 6) & 1);
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.WARPSPEED:
                // WarpSpeed: Write to $DF00 disables ROM, $DE00 enables
                if (addr >= 0xDF00 && addr <= 0xDFFF) {
                    this.enabled = false;
                } else if (addr >= 0xDE00 && addr <= 0xDEFF) {
                    this.enabled = true;
                }
                break;

            case CARTRIDGE_TYPE.KCS_POWER:
                // KCS Power: $DE00 = 16K mode, $DE02 = Ultimax; RAM at $DF00
                if (addr <= 0xDEFF) this.setLines((addr >> 1) & 1, 0);
                else this.ram[addr & 0x7F] = value;
                break;

            case CARTRIDGE_TYPE.FINAL_CARTRIDGE_I:
            case CARTRIDGE_TYPE.STRUCTURED_BASIC:
                this.accessSwitch(addr);
                break;

            case CARTRIDGE_TYPE.SUPER_SNAPSHOT_5:
                // Super Snapshot 5: anywhere in $DE00-$DEFF. Bit 0 = /GAME,
                // 1 = /EXROM low and RAM off, 2, 4 and 5 = bank, 3 = cartridge
                // off until reset.
                if (addr <= 0xDEFF) {
                    this.currentBank = ((value >> 2) & 1) | ((value >> 3) & 6);
                    this.ramBank = this.currentBank & 3;
                    this.ramBase = (value & 0x02) ? 0 : 0x8000;
                    this.setLines(((value >> 1) & 1) ^ 1, value & 1);
                    if (value & 0x08) {
                        this.enabled = false;
                        this.registerLocked = true;
                    }
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.ROSS:
                // Ross: Read $DE00 = bank 1, Read $DF00 = disable
                if (addr >= 0xDF00 && addr <= 0xDFFF) {
                    this.enabled = false;
                } else if (addr >= 0xDE00 && addr <= 0xDEFF) {
                    this.currentBank = 1;
                    this.updateBankMapping();
                }
                break;

            case CARTRIDGE_TYPE.EASYFLASH:
                // EasyFlash: $DE00 = bank select, $DE02 = control register
                // $DF00-$DFFF = 256 bytes RAM
                if (addr === 0xDE00) {
                    // Bank register: bits 0-5 select bank (0-63)
                    this.currentBank = value & 0x3F;
                    this.updateBankMapping();
                } else if (addr === 0xDE02) {
                    // Bits 0/1 assert GAME/EXROM when set. Bit 2 selects
                    // software GAME control instead of the boot jumper.
                    this.easyFlashControl = value;
                    this.game = (value & 0x04)
                        ? ((value & 0x01) ? 0 : 1)
                        : (this.easyFlashJumper ? 0 : 1);
                    this.exrom = (value & 0x02) ? 0 : 1;
                    this.ultimaxMode = this.exrom === 1 && this.game === 0;
                    this.updateBankMapping();
                } else if (addr >= 0xDF00 && addr <= 0xDFFF) {
                    // EasyFlash RAM write
                    if (this.easyFlashRAM) {
                        this.easyFlashRAM[addr & 0xFF] = value;
                    }
                }
                break;

            default:
                // Unknown cartridge type - no bank switching
                break;
        }
    }

    //
    // Cartridges switched by any access to an I/O address, read or write.
    // @private
    //
    accessSwitch(addr) {
        if (this.hardwareType === CARTRIDGE_TYPE.FINAL_CARTRIDGE_I) {
            // $DE00-$DEFF = ROM off, $DF00-$DFFF = ROM on
            this.enabled = addr >= 0xDF00;
        } else if (addr <= 0xDEFF) {
            // Structured Basic: $DE00/$DE01 = bank 0, $DE02 = bank 1, $DE03 = off
            const select = addr & 0x03;
            this.enabled = select !== 3;
            if (this.enabled) this.currentBank = select >> 1;
            this.updateBankMapping();
        }
    }

    //
    // Write to the cartridge's RAM where it appears in place of its ROM.
    // @param {number} addr - Address written to, within the 8KB at ramBase
    //
    writeRAM(addr, value) {
        this.ram[(this.ramBank << 13) | (addr & 0x1FFF)] = value;
    }

    //
    // Handle reads from I/O space (some cartridges use read for bank switching)
    // @param {number} addr - Address being read
    // @param {boolean} [sideEffects] - False to look without switching anything
    // @param {number} [cycle] - The CPU cycle of the read
    // @returns {number|null} Value to return, or null for normal read
    //
    readIO(addr, sideEffects = true, cycle = 0) {
        if (this.banks.length === 0) return null;

        // These still answer, or switch back on, while their ROM is off.
        switch (this.hardwareType) {
            case CARTRIDGE_TYPE.FINAL_CARTRIDGE_I:
                if (sideEffects) this.accessSwitch(addr);
                return this.romlBank.data[0x1E00 + (addr & 0x1FF)];

            case CARTRIDGE_TYPE.WARPSPEED:
                return this.romlBank.data[0x1E00 + (addr & 0x1FF)];

            case CARTRIDGE_TYPE.STRUCTURED_BASIC:
                if (sideEffects) this.accessSwitch(addr);
                return null;

            case CARTRIDGE_TYPE.REX_UTILITY:
                // $DF00-$DFBF = ROM off, $DFC0-$DFFF = ROM on
                if (sideEffects && addr >= 0xDF00) this.enabled = addr >= 0xDFC0;
                return null;

            case CARTRIDGE_TYPE.EPYX_FASTLOAD:
                // Reading $DE00-$DEFF discharges the capacitor, which brings
                // the ROM back; its last page is always at $DF00-$DFFF.
                if (addr >= 0xDF00) return this.romlBank.data[0x1F00 | (addr & 0xFF)];
                if (sideEffects) {
                    this.enabled = true;
                    this.epyxOffCycle = cycle + EPYX_CAPACITOR_CYCLES;
                }
                return null;
        }
        if (!this.enabled) return null;

        switch (this.hardwareType) {
            case CARTRIDGE_TYPE.C64_GAME_SYSTEM:
            case CARTRIDGE_TYPE.DINAMIC:
                // Bank switching via read access
                if (sideEffects && addr >= 0xDE00 && addr <= 0xDEFF) {
                    this.currentBank = addr & (this.hardwareType === CARTRIDGE_TYPE.DINAMIC ? 0x0F : 0x3F);
                    this.updateBankMapping();
                }
                return 0;  // Return dummy value

            case CARTRIDGE_TYPE.WESTERMANN:
                // Any read of $DF00-$DFFF switches from 16K to 8K mode
                if (sideEffects && addr >= 0xDF00) this.setLines(0, 1);
                return null;

            case CARTRIDGE_TYPE.KCS_POWER:
                // $DE00 = 8K mode, $DE02 = ROM off; RAM at $DF00
                if (addr >= 0xDF00) return this.ram[addr & 0x7F];
                if (sideEffects) this.setLines((addr >> 1) & 1, 1);
                return this.romlBank.data[0x1E00 | (addr & 0xFF)];

            case CARTRIDGE_TYPE.SUPER_SNAPSHOT_5:
                // $DE00-$DEFF shows ROM $9E00-$9EFF of the selected bank
                return addr <= 0xDEFF && this.romlBank ? this.romlBank.data[0x1E00 | (addr & 0xFF)] : null;

            case CARTRIDGE_TYPE.ACTION_REPLAY:
            case CARTRIDGE_TYPE.ATOMIC_POWER:
                // $DF00-$DFFF shows the last page of the RAM or selected bank
                if (addr >= 0xDF00) {
                    const offset = 0x1F00 | (addr & 0xFF);
                    if (this.ramBase) return this.ram[offset];
                    if (this.romlBank && offset < this.romlBank.size) {
                        return this.romlBank.data[offset];
                    }
                }
                break;

            case CARTRIDGE_TYPE.FINAL_CARTRIDGE_III:
                // Mirrors ROM at $DE00-$DFFF
                if (addr >= 0xDE00 && addr <= 0xDFFF) {
                    const offset = 0x1E00 + (addr & 0x1FF);
                    if (this.romlBank && offset < this.romlBank.size) {
                        return this.romlBank.data[offset];
                    }
                }
                break;

            case CARTRIDGE_TYPE.ROSS:
                if (sideEffects) {
                    if (addr >= 0xDE00 && addr <= 0xDEFF) {
                        this.currentBank = 1;
                        this.updateBankMapping();
                    } else if (addr >= 0xDF00 && addr <= 0xDFFF) {
                        this.enabled = false;
                    }
                }
                return 0;

            case CARTRIDGE_TYPE.EASYFLASH:
                // EasyFlash RAM at $DF00-$DFFF
                if (addr >= 0xDF00 && addr <= 0xDFFF) {
                    if (this.easyFlashRAM) {
                        return this.easyFlashRAM[addr & 0xFF];
                    }
                }
                // Reads from $DE00-$DEFF return open bus (not handled here)
                return null;

            default:
                break;
        }

        return null;
    }

    //
    // Reset cartridge to initial state
    //
    reset() {
        this.currentBank = 0;
        this.enabled = this.banks.length > 0;

        // Restore original EXROM/GAME from header for all cartridge types
        this.exrom = this.headerExrom;
        this.game = this.headerGame;
        this.ultimaxMode = (this.exrom === 1 && this.game === 0);
        this.resetControlRegister();

        // Reset EasyFlash-specific state
        if (this.hardwareType === CARTRIDGE_TYPE.EASYFLASH) {
            this.easyFlashControl = 0;
            if (this.easyFlashRAM) {
                this.easyFlashRAM.fill(0);
            }
        }

        this.updateBankMapping();
    }

    //
    // Check if address is mapped to cartridge ROM
    // @param {number} addr - Address to check
    // @returns {boolean} True if mapped to cartridge
    //
    isMapped(addr) {
        if (!this.enabled) return false;

        const config = this.getMemoryConfig();

        // Check ROML range
        if (config.romlAddr !== null && addr >= 0x8000 && addr <= 0x9FFF) {
            return this.romlBank !== null;
        }

        // Check ROMH range
        if (config.romhAddr === 0xA000 && addr >= 0xA000 && addr <= 0xBFFF) {
            return this.romhBank !== null;
        }
        if (config.romhAddr === 0xE000 && addr >= 0xE000 && addr <= 0xFFFF) {
            if (this.romhBank === null) return false;
            return this.romhBank.loadAddress !== 0xF000 || addr >= 0xF000;
        }

        return false;
    }

    //
    // Get cartridge info for display
    // @returns {Object} Cartridge information
    //
    getInfo() {
        return {
            name: this.name,
            type: this.hardwareType,
            typeName: CARTRIDGE_TYPE_NAMES[this.hardwareType] || 'Unknown',
            version: `${this.version.major}.${this.version.minor}`,
            exrom: this.exrom,
            game: this.game,
            bankCount: this.banks.length,
            currentBank: this.currentBank,
            enabled: this.enabled,
            totalSize: this.banks.reduce((sum, b) => sum + b.size, 0)
        };
    }

    //
    // Eject the cartridge
    //
    eject() {
        this.banks = [];
        this.enabled = false;
        this.name = '';
        this.currentBank = 0;
        this.romlBank = null;
        this.romhBank = null;
        this.registerLocked = false;
        this.ram = null;
        this.ramBank = 0;
        this.ramBase = 0;
        this.nmiLow = false;
        this.exrom = 1;
        this.game = 1;
    }
}

// ============================================================================
// HELPER FUNCTIONS
// ============================================================================

//
// Load a CRT file from a URL
// @param {string} url - URL to the CRT file
// @returns {Promise<Cartridge>} Loaded cartridge
//
export async function loadCRTFromURL(url) {
    const response = await fetch(url);
    if (!response.ok) {
        throw new Error(`Failed to load CRT: ${response.statusText}`);
    }

    const data = await response.arrayBuffer();
    const cartridge = new Cartridge();

    if (!cartridge.load(data)) {
        throw new Error('Failed to parse CRT file');
    }

    return cartridge;
}

//
// Load a CRT file from a File object (for file input)
// @param {File} file - File object from input element
// @returns {Promise<Cartridge>} Loaded cartridge
//
export async function loadCRTFromFile(file) {
    return new Promise((resolve, reject) => {
        const reader = new FileReader();

        reader.onload = (e) => {
            const cartridge = new Cartridge();
            if (cartridge.load(e.target.result)) {
                resolve(cartridge);
            } else {
                reject(new Error('Failed to parse CRT file'));
            }
        };

        reader.onerror = () => {
            reject(new Error('Failed to read file'));
        };

        reader.readAsArrayBuffer(file);
    });
}
