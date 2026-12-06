//
// @fileoverview VIC-II Graphics - Video rendering for Turbo8bit
// @module emulator/vic_ii
//
// This module provides VIC-II video chip emulation and rendering:
// - C64 color palette (VICE default)
// - All VIC-II graphics modes:
//   - Standard Character Mode (text mode)
//   - Multicolor Character Mode
//   - Standard Bitmap Mode (hires)
//   - Multicolor Bitmap Mode
//   - Extended Background Color Mode (ECM)
// - Sprite rendering with multicolor and expansion support
//
// For the visual emulator UI, see emulator.js (C64Emulator).
// For the core machine emulation, see machine.js (C64Machine).
//
// @see https://www.turbo8bit.com/
//

import { rom_chars } from './roms.js';

// ============================================================================
// VIC-II CONTROL REGISTERS
// ============================================================================

// Control Register 1 ($D011)
// Bit 7: Raster compare bit 8
// Bit 6: ECM - Extended Color Mode
// Bit 5: BMM - Bitmap Mode
// Bit 4: DEN - Display Enable
// Bit 3: RSEL - Row Select (24/25 rows)
// Bits 0-2: YSCROLL
export const VIC_CTRL1 = 0xD011;

// Control Register 2 ($D016)
// Bit 5: RES - Reset (unused)
// Bit 4: MCM - Multicolor Mode
// Bit 3: CSEL - Column Select (38/40 columns)
// Bits 0-2: XSCROLL
export const VIC_CTRL2 = 0xD016;

// Memory Control Register ($D018)
// Bits 4-7: Video matrix base address (VM13-VM10)
// Bits 1-3: Character generator base address (CB13-CB11)
// Bit 0: Unused
export const VIC_MEMORY = 0xD018;

// Background color registers
export const VIC_BGCOLOR0 = 0xD021;  // Background color 0
export const VIC_BGCOLOR1 = 0xD022;  // Background color 1 (multicolor/ECM)
export const VIC_BGCOLOR2 = 0xD023;  // Background color 2 (multicolor/ECM)
export const VIC_BGCOLOR3 = 0xD024;  // Background color 3 (ECM only)

// Border color register
export const VIC_BORDER = 0xD020;

// ============================================================================
// VIC-II GRAPHICS MODE BITS
// ============================================================================

// Mode control bits from D011/D016
export const ECM_BIT = 0x40;  // Extended Color Mode (D011 bit 6)
export const BMM_BIT = 0x20;  // Bitmap Mode (D011 bit 5)
export const MCM_BIT = 0x10;  // Multicolor Mode (D016 bit 4)

// ============================================================================
// VIC-II GRAPHICS MODE CONSTANTS
// ============================================================================

// Graphics mode numerical constants (more efficient than strings)
export const MODE_STANDARD_CHARACTER = 0;
export const MODE_MULTICOLOR_CHARACTER = 1;
export const MODE_STANDARD_BITMAP = 2;
export const MODE_MULTICOLOR_BITMAP = 3;
export const MODE_EXTENDED_BACKGROUND = 4;
export const MODE_INVALID = 5;

// ============================================================================
// VIC-II MEMORY ADDRESSES
// ============================================================================

// Default screen memory address ($0400)
export const SCREEN_ADDR = 0x0400;

// Color RAM address ($D800)
export const COLOR_RAM = 0xD800;

// Sprite enable register ($D015)
export const SPRITE_ENABLE = 0xD015;

// Sprite X expand register ($D01D)
export const SPRITE_X_EXPAND = 0xD01D;

// Sprite Y expand register ($D017)
export const SPRITE_Y_EXPAND = 0xD017;

// Sprite multicolor mode register ($D01C)
export const SPRITE_MULTICOLOR = 0xD01C;

// Sprite data priority register ($D01B)
// Bit = 0: Sprite is in front of background
// Bit = 1: Sprite is behind background
export const SPRITE_PRIORITY = 0xD01B;

// Sprite data pointer base address ($07F8)
export const SPRITE_DATA_PTR = 0x07F8;

// ============================================================================
// VIC-II COORDINATE SYSTEM
// ============================================================================
// Sprites use absolute VIC-II coordinates where:
// - X=24 is the first visible column of the display window
// - Y=50 is the first visible row of the display window
// These offsets convert between VIC coordinates and our canvas coordinates
export const SPRITE_X_OFFSET = 24;
export const SPRITE_Y_OFFSET = 50;

// ============================================================================
// C64 COLOR PALETTE
// ============================================================================

//
// C64 Color Palette (VICE default)
// 16 colors indexed 0-15: black, white, red, cyan, purple, green, blue, yellow,
// orange, brown, light red, dark grey, grey, light green, light blue, light grey
//
export const PALETTE = [
    0x000000, 0xFFFFFF, 0x68372B, 0x70A4B2,
    0x6F3D86, 0x588D43, 0x352879, 0xB8C76F,
    0x6F4F25, 0x433900, 0x9A6759, 0x444444,
    0x6C6C6C, 0x9AD284, 0x6C5EB5, 0x959595
];

// ============================================================================
// CHARACTER ROM
// ============================================================================
// VIC-II RENDERER
// ============================================================================

//
// VIC-II Renderer - Handles all C64 graphics rendering
//
// Renders the C64 screen including:
// - Border and background colors
// - All VIC-II graphics modes:
//   - Standard Character Mode (text mode)
//   - Multicolor Character Mode
//   - Standard Bitmap Mode (hires)
//   - Multicolor Bitmap Mode
//   - Extended Background Color Mode (ECM)
// - Sprites (8 hardware sprites with multicolor and expansion)
//
// Frame buffer dimensions for scanline rendering
// We render to a frame buffer during CPU execution, then blit to canvas
export const FRAME_BUFFER_WIDTH = 384;   // Canvas width including border
export const FRAME_BUFFER_HEIGHT = 272;  // Canvas height including border
// VIC-II raster line that corresponds to the top of our visible canvas (including border)
// Screen content starts at raster 51, but we show 36 pixels of border above it
export const FIRST_VISIBLE_RASTER = 51 - 36;  // = 15
export const VISIBLE_RASTER_LINES = 272; // Number of visible raster lines

export class VICIIRenderer {
    //
    // Create a VIC-II renderer
    // @param {number} width - Canvas width (default 384 for border)
    // @param {number} height - Canvas height (default 272 for border)
    //
    constructor(width = 384, height = 272) {
        this.width = width;
        this.height = height;
        this.screenWidth = 320;
        this.screenHeight = 200;
        this.borderX = (width - this.screenWidth) >> 1;
        this.borderY = (height - this.screenHeight) >> 1;

        // Lazily allocate ImageData on first canvas render so headless
        // machines (SIDPlayer, bus traces) do not reserve 417 KB unused.
        this.imageData = null;
        this.imageDataArray = null;
        this.imageDataU32 = null;

        // 512 entries cover the full 9-bit VIC-II X coordinate range (0-511)
        // for sprite-sprite collisions, including off-screen and wrapped sprites.
        this.spriteCollisionBuffer = new Int8Array(512);
        // Reusable scratch containers to avoid per-scanline allocations.
        this._memAddrs = { vicBank: 0, screenAddr: 0, charAddr: 0, bitmapAddr: 0, useCharROM: false };
        this._ecmBgColors = new Uint32Array(4);
        // Graphics foreground is a pixel-bit property, not an RGB comparison.
        // Sprites must never change this mask when painting over the graphics.
        // With MCM set, 00/01 are background and 10/11 are foreground, even
        // for hires character cells. Sprites themselves treat only 00 as clear.
        // https://www.cebix.net/VIC-Article.txt, section 3.8.2.
        this.graphicsForeground = new Uint8Array(width);

        // Vertical border flip-flop: cleared at the top of the display window
        // only when DEN is set, so a blanked screen stays border-colored.
        this.verticalBorderOpen = true;

        // The 40 screen codes and colour nybbles the c-accesses of the last
        // Bad Line fetched: a text row shows these for all its pixel rows,
        // whatever the CPU writes to screen or colour RAM meanwhile.
        this.matrixLine = new Uint8Array(40);
        this.colorLine = new Uint8Array(40);
        this.resetVideoMatrix();
    }

    //
    // The row counters as they stand after a frame's last text row: idle,
    // with row 0 next. Bad Lines start out enabled, so a line rendered on its
    // own (as the tests do) behaves as in a frame whose DEN was set.
    //
    resetVideoMatrix() {
        // VCBASE (Bauer, VIC-Article.txt 3.7.2): where the current text row
        // starts in the video matrix. RC: its pixel row, 0-7.
        this.vcBase = 0;
        this.rc = 7;
        // Display state draws the latched row; idle state draws the byte at
        // $3FFF. Only a Bad Line enters display state.
        this.displayState = false;
        // A frame has Bad Lines only if DEN was set during raster line $30.
        this.badLinesEnabled = true;
    }

    //
    // Get the current graphics mode from VIC-II registers
    // @param {Object} memory - { ram: physical RAM, io: latches/color RAM at $D000-relative offsets }
    // @returns {number} Graphics mode constant (MODE_*)
    //
    getGraphicsMode(memory) {
        const ctrl1 = memory.io[0x011];
        const ctrl2 = memory.io[0x016];

        const ecm = ctrl1 & ECM_BIT;  // Extended Color Mode
        const bmm = ctrl1 & BMM_BIT;  // Bitmap Mode
        const mcm = ctrl2 & MCM_BIT;  // Multicolor Mode

        // Determine the graphics mode (some combinations are invalid)
        // ECM + BMM or ECM + BMM + MCM produce invalid modes (black screen)
        if (ecm && bmm) {
            return MODE_INVALID;
        } else if (bmm && mcm) {
            return MODE_MULTICOLOR_BITMAP;
        } else if (bmm) {
            return MODE_STANDARD_BITMAP;
        } else if (ecm) {
            return MODE_EXTENDED_BACKGROUND;
        } else if (mcm) {
            return MODE_MULTICOLOR_CHARACTER;
        } else {
            return MODE_STANDARD_CHARACTER;
        }
    }

    //
    // Get scroll values from VIC-II registers
    // @param {Object} memory - Physical RAM and I/O views, independent of CPU banking
    // @returns {Object} { xscroll, yscroll }
    //
    getScrollValues(memory) {
        const ctrl1 = memory.io[0x011];
        const ctrl2 = memory.io[0x016];

        // XSCROLL: bits 0-2 of $D016 (0-7 pixels horizontal scroll)
        // YSCROLL: bits 0-2 of $D011 (0-7 pixels vertical scroll)
        const xscroll = ctrl2 & 0x07;
        const yscroll = ctrl1 & 0x07;

        return { xscroll, yscroll };
    }

    //
    // Get video matrix (screen) and character/bitmap memory addresses
    // Based on VIC-II bank and memory control register ($D018)
    //
    // VIC-II bank is controlled by CIA2 Port A ($DD00) bits 0-1 (inverted):
    //   %11 = bank 0: $0000-$3FFF
    //   %10 = bank 1: $4000-$7FFF
    //   %01 = bank 2: $8000-$BFFF
    //   %00 = bank 3: $C000-$FFFF
    //
    // Character ROM is visible to VIC-II at:
    //   Bank 0: $1000-$1FFF and $1800-$1FFF
    //   Bank 2: $9000-$9FFF and $9800-$9FFF
    //   (Not visible in banks 1 and 3)
    //
    // @param {Object} memory - Physical RAM and I/O views, independent of CPU banking
    // @returns {Object} { vicBank, screenAddr, charAddr, bitmapAddr, useCharROM }
    //
    getMemoryAddresses(memory) {
        return this.fillMemoryAddresses(memory, {
            vicBank: 0, screenAddr: 0, charAddr: 0, bitmapAddr: 0, useCharROM: false
        });
    }

    // Populate an existing memory-address record without allocating on hot scanlines.
    fillMemoryAddresses(memory, out = this._memAddrs) {
        const io = memory.io;
        // Get VIC bank from CIA2 $DD00 (bits 0-1, inverted)
        const cia2PortA = io[0xD00] | ~io[0xD02];
        const vicBankNum = (~cia2PortA) & 0x03;  // Invert bits 0-1
        const vicBank = vicBankNum * 0x4000;     // Bank base address: 0, $4000, $8000, $C000

        const memCtrl = io[0x018];

        // Screen memory: bits 4-7 of $D018 * 0x0400 + VIC bank
        const screenAddr = vicBank + ((memCtrl >> 4) & 0x0F) * 0x0400;

        // Character memory: bits 1-3 of $D018 * 0x0800 + VIC bank
        // In bitmap mode, this becomes bitmap base (bit 3 only matters: 0 = $0000, 1 = $2000)
        const charOffset = ((memCtrl >> 1) & 0x07) * 0x0800;
        const charAddr = vicBank + charOffset;
        const bitmapAddr = vicBank + ((memCtrl & 0x08) ? 0x2000 : 0x0000);

        // Character ROM is visible to VIC-II at $1000-$1FFF within banks 0 and 2
        // (i.e., at absolute addresses $1000-$1FFF and $9000-$9FFF)
        // In banks 1 and 3, character ROM is NOT visible (VIC sees RAM instead)
        const useCharROM = (vicBankNum === 0 || vicBankNum === 2) &&
            (charOffset === 0x1000 || charOffset === 0x1800);

        out.vicBank = vicBank;
        out.screenAddr = screenAddr;
        out.charAddr = charAddr;
        out.bitmapAddr = bitmapAddr;
        out.useCharROM = useCharROM;
        return out;
    }

    //
    // Check if the current raster line is a "Bad Line"
    // A Bad Line occurs when the VIC-II needs to fetch character pointers,
    // stunning the CPU for ~40 cycles.
    // Conditions:
    // 1. DEN was set during some cycle of raster line $30 this frame
    // 2. Raster line is within the text display area ($30-$F7)
    // 3. Lower 3 bits of raster line match YSCROLL
    //
    // @param {Object} memory - Physical RAM and I/O views, independent of CPU banking
    // @param {number} rasterLine - Current raster line
    // @returns {boolean} True if Bad Line
    //
    checkBadLine(memory, rasterLine) {
        // Within the text display area ($30-$F7), PAL and NTSC alike
        if (rasterLine < 0x30 || rasterLine > 0xF7) return false;

        const ctrl1 = memory.io[0x011];
        // The machine asks before every instruction of a line, so this sees
        // DEN at any point of line $30.
        if (rasterLine === 0x30 && (ctrl1 & 0x10)) this.badLinesEnabled = true;
        if (!this.badLinesEnabled) return false;

        // Raster line bits 0-2 match YSCROLL
        return (rasterLine & 0x07) === (ctrl1 & 0x07);
    }

    //
    // Render a single scanline to a frame buffer (Uint32Array), and advance
    // the row counters past it. Called once for every raster line, visible or
    // not, in order: the machine calls it partway through each line.
    //
    // The VIC-II does not work its text rows out from the raster line: a Bad
    // Line starts a row, which then lasts eight lines (Bauer, VIC-Article.txt
    // 3.7.2). Games that change YSCROLL partway down the screen, such as
    // River Raid's status panel or an FLD effect, depend on that.
    //
    // @param {Uint32Array} frameBuffer - Frame buffer (width * height pixels, RGBA packed)
    // @param {Object} memory - { ram: Uint8Array(65536), io: Uint8Array(4096) }
    // @param {number} rasterLine - VIC-II raster line number (0-311)
    // @param {boolean} [badLine] - Whether this line is a Bad Line; worked
    //   out from the registers when not given
    //
    renderScanline(frameBuffer, memory, rasterLine, badLine = this.checkBadLine(memory, rasterLine)) {
        // Cycle 14: a new frame restarts the video matrix in line 0, and a
        // Bad Line starts a text row with its 40 c-accesses.
        if (rasterLine === 0) {
            this.vcBase = 0;
            this.badLinesEnabled = false;
        }
        if (badLine) {
            this.rc = 0;
            this.displayState = true;
            this.fetchMatrixLine(memory, this.vcBase);
        }

        const canvasY = rasterLine - FIRST_VISIBLE_RASTER;
        if (canvasY >= 0 && canvasY < this.height) this.drawScanline(frameBuffer, memory, canvasY, rasterLine);

        // Cycle 58: the row ends after its eighth line, and the VIC goes
        // idle unless another Bad Line follows at once.
        if (this.rc === 7) {
            if (this.displayState) this.vcBase = (this.vcBase + 40) & 0x3FF;
            this.displayState = false;
        }
        if (badLine) this.displayState = true;
        if (this.displayState) this.rc = (this.rc + 1) & 7;
    }

    //
    // The c-accesses: the 40 screen codes and colour nybbles of a text row,
    // from video matrix offset vc (a 10-bit counter, so it wraps at 1024).
    //
    fetchMatrixLine(memory, vc) {
        const { ram, io } = memory;
        const memAddrs = this.fillMemoryAddresses(memory);
        const screenAddr = memAddrs.screenAddr;
        const vicHasCharRom = ((memAddrs.vicBank >> 14) & 1) === 0;
        const screenInCharRom = vicHasCharRom && ((screenAddr & 0x3000) === 0x1000);
        const matrixLine = this.matrixLine;
        const colorLine = this.colorLine;
        for (let c = 0; c < 40; c++) {
            const offset = (vc + c) & 0x3FF;
            const addr = screenAddr + offset;
            matrixLine[c] = screenInCharRom ? rom_chars[addr & 0x0FFF] : ram[addr];
            colorLine[c] = io[0x800 + offset] & 0x0F;
        }
    }

    //
    // Draw one visible scanline from the registers as they stand now
    // @private
    //
    drawScanline(frameBuffer, memory, canvasY, rasterLine, recordCollisions = true) {
        const w = this.width;
        const io = memory.io;
        this.graphicsForeground.fill(0);

        // Get colors for this scanline
        const mode = this.getGraphicsMode(memory);
        const borderColor = PALETTE[io[0x020] & 0x0F];
        const bgColor = mode === MODE_INVALID
            ? PALETTE[0]
            : PALETTE[io[0x021] & 0x0F];

        // RSEL=0 (24 rows) moves both vertical border edges 4 lines inward.
        // The border only opens at the top edge if DEN is set at that moment,
        // which is how clearing DEN blanks the whole screen to border color.
        const rsel = (io[0x011] & 0x08) !== 0;
        const windowTop = this.borderY + (rsel ? 0 : 4);
        const windowBottom = this.borderY + this.screenHeight - (rsel ? 0 : 4);
        if (canvasY === windowTop) this.verticalBorderOpen = (io[0x011] & 0x10) !== 0;

        const rowOffset = canvasY * w;
        if (canvasY < windowTop || canvasY >= windowBottom || !this.verticalBorderOpen) {
            frameBuffer.fill(borderColor, rowOffset, rowOffset + w);
            // Sprites hidden behind top/bottom borders still trigger sprite-sprite collisions.
            if (recordCollisions && io[0x015] !== 0) {
                const memAddrs = this.fillMemoryAddresses(memory);
                this.renderSpriteScanline(frameBuffer, memory, canvasY, rasterLine, memAddrs, false, true);
            }
            return;
        }

        // Fill left border and display background before drawing graphics
        const screenStart = rowOffset + this.borderX;
        const screenEnd = screenStart + this.screenWidth;
        frameBuffer.fill(borderColor, rowOffset, screenStart);
        frameBuffer.fill(bgColor, screenStart, screenEnd);

        this.renderDisplayWindow(frameBuffer, memory, canvasY, rasterLine, mode, recordCollisions);

        // XSCROLL can push the last column up to 7 pixels past the window;
        // the border covers anything that lands beyond its right edge.
        frameBuffer.fill(borderColor, screenEnd, rowOffset + w);

        // CSEL (bit 3 of $D016) narrows the display window to 38 columns: the
        // border unit covers 7 pixels on the left and 9 on the right. It paints
        // over the graphics and sprites, so it has to run last.
        if ((io[0x016] & 0x08) === 0) {
            frameBuffer.fill(borderColor, screenStart, screenStart + 7);
            frameBuffer.fill(borderColor, screenEnd - 9, screenEnd);
        }
    }

    //
    // Paint the canvas rows below a frame's last raster line in the border
    // colour. An NTSC frame ends at raster line 262, 24 lines short of the
    // bottom of this PAL-sized canvas; without this those rows stay black.
    //
    fillBelowLastLine(frameBuffer, memory, lastRasterLine) {
        const firstRow = Math.max(0, lastRasterLine + 1 - FIRST_VISIBLE_RASTER);
        if (firstRow >= this.height) return;
        frameBuffer.fill(PALETTE[memory.io[0x020] & 0x0F], firstRow * this.width, this.height * this.width);
    }

    //
    // Render the graphics and sprites inside the display window for one scanline
    // @private
    //
    renderDisplayWindow(frameBuffer, memory, canvasY, rasterLine,
        mode = this.getGraphicsMode(memory), recordCollisions = true) {
        const memAddrs = this.fillMemoryAddresses(memory);
        const xscroll = memory.io[0x016] & 0x07;

        // Between text rows the VIC is idle and shows the idle byte instead.
        // Invalid modes are black; sprites still appear in all these cases.
        if (mode !== MODE_INVALID) {
            if (this.displayState) {
                this.renderGraphicsScanline(
                    frameBuffer, memory, canvasY, this.vcBase, this.rc, memAddrs, xscroll, mode);
            } else {
                this.renderIdleScanline(frameBuffer, memory, canvasY, memAddrs, xscroll, mode);
            }
        }

        this.renderSpriteScanline(frameBuffer, memory, canvasY, rasterLine, memAddrs, true, recordCollisions);
    }

    //
    // Render one scanline of character or bitmap graphics in the given mode:
    // the text row starting at video matrix offset vc, pixel row rc
    // @private
    //
    renderGraphicsScanline(frameBuffer, memory, canvasY, vc, rc, memAddrs, xscroll, mode) {
        switch (mode) {
            case MODE_STANDARD_CHARACTER:
                this.renderScanlineStandardCharacter(frameBuffer, memory, canvasY, vc, rc, memAddrs, xscroll);
                break;
            case MODE_MULTICOLOR_CHARACTER:
                this.renderScanlineMulticolorCharacter(frameBuffer, memory, canvasY, vc, rc, memAddrs, xscroll);
                break;
            case MODE_STANDARD_BITMAP:
                this.renderScanlineStandardBitmap(frameBuffer, memory, canvasY, vc, rc, memAddrs, xscroll);
                break;
            case MODE_MULTICOLOR_BITMAP:
                this.renderScanlineMulticolorBitmap(frameBuffer, memory, canvasY, vc, rc, memAddrs, xscroll);
                break;
            case MODE_EXTENDED_BACKGROUND:
                this.renderScanlineExtendedBackground(frameBuffer, memory, canvasY, vc, rc, memAddrs, xscroll);
                break;
        }
    }

    //
    // Render one idle-state scanline. The VIC reads the byte at $3FFF of its
    // bank ($39FF with ECM) for every column and shows it as if the video
    // matrix held zeros: set bits black (as are clear bits in hires
    // bitmap mode), clear bits in the background colour (Bauer,
    // VIC-Article.txt 3.7.3).
    // @private
    //
    renderIdleScanline(frameBuffer, memory, canvasY, memAddrs, scrollX, mode) {
        const idle = memory.ram[memAddrs.vicBank + (mode === MODE_EXTENDED_BACKGROUND ? 0x39FF : 0x3FFF)];
        const hiresBitmap = mode === MODE_STANDARD_BITMAP;
        if (idle === 0 && !hiresBitmap) return;

        const w = this.width;
        const rowOffset = canvasY * w;
        const black = PALETTE[0];
        // With MCM set, priority comes from bit pairs: 10 and 11 are foreground
        const pairs = mode === MODE_MULTICOLOR_CHARACTER || mode === MODE_MULTICOLOR_BITMAP;
        for (let c = 0; c < 40; c++) {
            for (let cx = 0; cx < 8; cx++) {
                const px = this.borderX + c * 8 + cx + scrollX;
                if (px < 0 || px >= w) continue;
                const pixelBits = mode === MODE_MULTICOLOR_BITMAP
                    ? (idle >> (6 - (cx & ~1))) & 3
                    : (idle >> (7 - cx)) & 1;
                if (pixelBits || hiresBitmap) frameBuffer[rowOffset + px] = black;
                this.graphicsForeground[px] = pairs ? (idle >> (7 - (cx & ~1))) & 1 : pixelBits;
            }
        }
    }

    ensureImageData() {
        if (!this.imageData && typeof ImageData !== 'undefined') {
            this.imageData = new ImageData(this.width, this.height);
            this.imageDataArray = this.imageData.data;
        }
        return this.imageDataArray !== null;
    }

    //
    // Render a complete frame by blitting the frame buffer to the canvas
    // The frame buffer is populated by renderScanline() during CPU execution
    // @param {CanvasRenderingContext2D} ctx - Canvas context
    // @param {Object} vic - VIC-II state with frame buffer
    //
    render(ctx, vic) {
        if (this.ensureImageData()) {
            this.blitFrameBuffer(this.imageDataArray, vic.frameBuffer);
            ctx.putImageData(this.imageData, 0, 0);
        }
    }

    //
    // Render a snapshot of current VIC-II registers and RAM directly to the
    // canvas without mutating row counters, border latches or collision state.
    // Used while single-stepping so writes to $D020/$0400 appear immediately.
    //
    renderSnapshot(ctx, memory) {
        if (!this.ensureImageData()) return;
        const preview = this._previewBuffer ??= new Uint32Array(this.width * this.height);
        const savedVcBase = this.vcBase;
        const savedRc = this.rc;
        const savedDisplayState = this.displayState;
        const savedBadLinesEnabled = this.badLinesEnabled;
        const savedVerticalBorderOpen = this.verticalBorderOpen;
        const savedMatrix = this.matrixLine.slice();
        const savedColor = this.colorLine.slice();
        try {
            const linesPerFrame = memory.rasterTiming?.linesPerFrame ?? 312;
            const lastLine = linesPerFrame - 1;
            for (let line = 0; line < linesPerFrame; line++) {
                const badLine = this.checkBadLine(memory, line);
                if (line === 0) {
                    this.vcBase = 0;
                    this.badLinesEnabled = false;
                }
                if (badLine) {
                    this.rc = 0;
                    this.displayState = true;
                    this.fetchMatrixLine(memory, this.vcBase);
                }
                const canvasY = line - FIRST_VISIBLE_RASTER;
                if (canvasY >= 0 && canvasY < this.height) {
                    this.drawScanline(preview, memory, canvasY, line, false);
                }
                if (this.rc === 7) {
                    if (this.displayState) this.vcBase = (this.vcBase + 40) & 0x3FF;
                    this.displayState = false;
                }
                if (badLine) this.displayState = true;
                if (this.displayState) this.rc = (this.rc + 1) & 7;
            }
            this.fillBelowLastLine(preview, memory, lastLine);
            this.blitFrameBuffer(this.imageDataArray, preview);
            ctx.putImageData(this.imageData, 0, 0);
        } finally {
            this.vcBase = savedVcBase;
            this.rc = savedRc;
            this.displayState = savedDisplayState;
            this.badLinesEnabled = savedBadLinesEnabled;
            this.verticalBorderOpen = savedVerticalBorderOpen;
            this.matrixLine.set(savedMatrix);
            this.colorLine.set(savedColor);
        }
    }

    //
    // Blit frame buffer (Uint32Array of 0xRRGGBB values) to ImageData
    // @param {Uint8ClampedArray} imageData - Canvas ImageData array
    // @param {Uint32Array} frameBuffer - Frame buffer with packed RGB values
    //
    blitFrameBuffer(imageData, frameBuffer) {
        const len = this.width * this.height;

        // ImageData is little-endian RGBA, so one 32-bit store per pixel beats
        // four byte stores. Reuse the view across frames.
        if (!this.imageDataU32 || this.imageDataU32.buffer !== imageData.buffer) {
            this.imageDataU32 = new Uint32Array(imageData.buffer);
        }
        const out = this.imageDataU32;

        for (let i = 0; i < len; i++) {
            const c = frameBuffer[i];
            out[i] = 0xFF000000 | ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);
        }
    }

    // ========================================================================
    // SCANLINE RENDERING METHODS (for frame buffer rendering)
    // ========================================================================

    //
    // Render one scanline of standard character mode to frame buffer
    // @private
    //
    renderScanlineStandardCharacter(frameBuffer, memory, canvasY, vc, rc, memAddrs, scrollX) {
        const { ram } = memory;
        const { charAddr, useCharROM } = memAddrs;
        const w = this.width;
        const rowOffset = canvasY * w;
        const chars = useCharROM ? rom_chars : null;
        const charBase = useCharROM ? (charAddr & 0x0800) + rc : charAddr + rc;
        const matrixLine = this.matrixLine;
        const colorLine = this.colorLine;
        const fg = this.graphicsForeground;
        const baseX = this.borderX + scrollX;
        const inBounds = baseX >= 0 && baseX + 320 <= w;

        for (let c = 0; c < 40; c++) {
            const glyphOffset = (matrixLine[c] << 3) + charBase;
            const line = useCharROM ? chars[glyphOffset] : ram[glyphOffset];
            if (line === 0) continue;

            const color = PALETTE[colorLine[c]];
            const cellX = baseX + (c << 3);

            if (inBounds) {
                for (let cx = 0; cx < 8; cx++) {
                    if (line & (0x80 >> cx)) {
                        const px = cellX + cx;
                        frameBuffer[rowOffset + px] = color;
                        fg[px] = 1;
                    }
                }
            } else {
                for (let cx = 0; cx < 8; cx++) {
                    if (line & (0x80 >> cx)) {
                        const px = cellX + cx;
                        if (px >= 0 && px < w) {
                            frameBuffer[rowOffset + px] = color;
                            fg[px] = 1;
                        }
                    }
                }
            }
        }
    }

    //
    // Render one scanline of multicolor character mode to frame buffer
    // @private
    //
    renderScanlineMulticolorCharacter(frameBuffer, memory, canvasY, vc, rc, memAddrs, scrollX) {
        const { ram, io } = memory;
        const { charAddr, useCharROM } = memAddrs;
        const w = this.width;
        const rowOffset = canvasY * w;

        const bgColor0 = PALETTE[io[0x021] & 0x0F];
        const bgColor1 = PALETTE[io[0x022] & 0x0F];
        const bgColor2 = PALETTE[io[0x023] & 0x0F];
        const chars = useCharROM ? rom_chars : null;

        for (let c = 0; c < 40; c++) {
            const charCode = this.matrixLine[c];
            const colorRAM = this.colorLine[c];
            const isMulticolor = (colorRAM & 0x08) !== 0;
            const fgColor = colorRAM & 0x07;
            const glyphAddr = charCode * 8;

            const line = useCharROM
                ? chars[(charAddr & 0x0800) + glyphAddr + rc]
                : ram[charAddr + glyphAddr + rc];

            if (isMulticolor) {
                for (let cx = 0; cx < 4; cx++) {
                    const bitPair = (line >> (6 - cx * 2)) & 0x03;
                    let color;
                    switch (bitPair) {
                        case 0: color = bgColor0; break;
                        case 1: color = bgColor1; break;
                        case 2: color = bgColor2; break;
                        case 3: color = PALETTE[fgColor]; break;
                    }
                    const px = this.borderX + c * 8 + cx * 2 + scrollX;
                    if (px >= 0 && px + 1 < w) {
                        frameBuffer[rowOffset + px] = color;
                        frameBuffer[rowOffset + px + 1] = color;
                        this.graphicsForeground[px] = bitPair >> 1;
                        this.graphicsForeground[px + 1] = bitPair >> 1;
                    }
                }
            } else {
                const color = PALETTE[colorRAM & 0x0F];
                for (let cx = 0; cx < 8; cx++) {
                    const px = this.borderX + c * 8 + cx + scrollX;
                    if (px >= 0 && px < w) {
                        if (line & (0x80 >> cx)) {
                            frameBuffer[rowOffset + px] = color;
                        }
                        // The cell renders hires, but MCM still pairs priority bits.
                        this.graphicsForeground[px] = (line >> (7 - (cx & ~1))) & 1;
                    }
                }
            }
        }
    }

    //
    // Render one scanline of standard bitmap mode to frame buffer
    // @private
    //
    renderScanlineStandardBitmap(frameBuffer, memory, canvasY, vc, rc, memAddrs, scrollX) {
        const ram = memory.ram;
        const { vicBank, bitmapAddr } = memAddrs;
        const vicHasCharRom = ((vicBank >> 14) & 1) === 0;
        const w = this.width;
        const rowOffset = canvasY * w;

        for (let charCol = 0; charCol < 40; charCol++) {
            const colorByte = this.matrixLine[charCol];
            const fgColor = PALETTE[(colorByte >> 4) & 0x0F];
            const bgColor = PALETTE[colorByte & 0x0F];

            const addr = bitmapAddr + ((vc + charCol) & 0x3FF) * 8 + rc;
            const line = (vicHasCharRom && (addr & 0x3000) === 0x1000)
                ? rom_chars[addr & 0x0FFF]
                : ram[addr];

            for (let cx = 0; cx < 8; cx++) {
                const bit = (line >> (7 - cx)) & 1;
                const color = bit ? fgColor : bgColor;
                const px = this.borderX + charCol * 8 + cx + scrollX;
                if (px >= 0 && px < w) {
                    frameBuffer[rowOffset + px] = color;
                    this.graphicsForeground[px] = bit;
                }
            }
        }
    }

    //
    // Render one scanline of multicolor bitmap mode to frame buffer
    // @private
    //
    renderScanlineMulticolorBitmap(frameBuffer, memory, canvasY, vc, rc, memAddrs, scrollX) {
        const { ram, io } = memory;
        const { vicBank, bitmapAddr } = memAddrs;
        const vicHasCharRom = ((vicBank >> 14) & 1) === 0;
        const w = this.width;
        const rowOffset = canvasY * w;
        const bgColor0 = PALETTE[io[0x021] & 0x0F];

        for (let charCol = 0; charCol < 40; charCol++) {
            const screenByte = this.matrixLine[charCol];
            const colorRAMByte = this.colorLine[charCol];

            const color1 = PALETTE[(screenByte >> 4) & 0x0F];
            const color2 = PALETTE[screenByte & 0x0F];
            const color3 = PALETTE[colorRAMByte];

            const addr = bitmapAddr + ((vc + charCol) & 0x3FF) * 8 + rc;
            const line = (vicHasCharRom && (addr & 0x3000) === 0x1000)
                ? rom_chars[addr & 0x0FFF]
                : ram[addr];

            for (let cx = 0; cx < 4; cx++) {
                const bitPair = (line >> (6 - cx * 2)) & 0x03;
                let color;
                switch (bitPair) {
                    case 0: color = bgColor0; break;
                    case 1: color = color1; break;
                    case 2: color = color2; break;
                    case 3: color = color3; break;
                }
                const px = this.borderX + charCol * 8 + cx * 2 + scrollX;
                if (px >= 0 && px + 1 < w) {
                    frameBuffer[rowOffset + px] = color;
                    frameBuffer[rowOffset + px + 1] = color;
                    this.graphicsForeground[px] = bitPair >> 1;
                    this.graphicsForeground[px + 1] = bitPair >> 1;
                }
            }
        }
    }

    //
    // Render one scanline of extended background color mode to frame buffer
    // @private
    //
    renderScanlineExtendedBackground(frameBuffer, memory, canvasY, vc, rc, memAddrs, scrollX) {
        const { ram, io } = memory;
        const { charAddr, useCharROM } = memAddrs;
        const w = this.width;
        const rowOffset = canvasY * w;
        const chars = useCharROM ? rom_chars : null;

        const bgColors = this._ecmBgColors;
        bgColors[0] = PALETTE[io[0x021] & 0x0F];
        bgColors[1] = PALETTE[io[0x022] & 0x0F];
        bgColors[2] = PALETTE[io[0x023] & 0x0F];
        bgColors[3] = PALETTE[io[0x024] & 0x0F];

        for (let c = 0; c < 40; c++) {
            const charCode = this.matrixLine[c];
            const actualCharCode = charCode & 0x3F;
            const bgSelect = (charCode >> 6) & 0x03;
            const bgColor = bgColors[bgSelect];
            const fgColor = PALETTE[this.colorLine[c]];
            const glyphAddr = actualCharCode * 8;

            const line = useCharROM
                ? chars[(charAddr & 0x0800) + glyphAddr + rc]
                : ram[charAddr + glyphAddr + rc];

            for (let cx = 0; cx < 8; cx++) {
                const px = this.borderX + c * 8 + cx + scrollX;
                if (px >= 0 && px < w) {
                    if (line & (0x80 >> cx)) {
                        frameBuffer[rowOffset + px] = fgColor;
                        this.graphicsForeground[px] = 1;
                    } else {
                        frameBuffer[rowOffset + px] = bgColor;
                        this.graphicsForeground[px] = 0;
                    }
                }
            }
        }
    }

    //
    // Render sprites for a single scanline to frame buffer
    // @private
    //
    renderSpriteScanline(frameBuffer, memory, canvasY, rasterLine, memAddrs,
        visible = true, recordCollisions = true) {
        const { ram, io } = memory;
        const spriteEnable = io[0x015];
        if (spriteEnable === 0) return;

        const spriteYExpand = io[0x017];
        // Quick reject: skip clearing the collision buffer on lines no sprite touches.
        let activeMask = 0;
        for (let sprite = 0; sprite < 8; sprite++) {
            const bit = 1 << sprite;
            if (!(spriteEnable & bit)) continue;
            const spriteY = io[0x001 + sprite * 2] - SPRITE_Y_OFFSET + this.borderY;
            const spriteHeight = (spriteYExpand & bit) ? 42 : 21;
            if (canvasY >= spriteY && canvasY < spriteY + spriteHeight) activeMask |= bit;
        }
        if (activeMask === 0) return;

        const collision = this.spriteCollisionBuffer;
        if (recordCollisions) collision.fill(-1);

        const prevSpriteColl = io[0x01E];
        const prevBgColl = io[0x01F];

        const spriteXExpand = io[0x01D];
        const spriteMulticolor = io[0x01C];
        const spritePriority = io[0x01B];

        const spriteMulticolor0 = PALETTE[io[0x025] & 0x0F];
        const spriteMulticolor1 = PALETTE[io[0x026] & 0x0F];

        const { vicBank, screenAddr } = memAddrs;
        const vicHasCharRom = ((vicBank >> 14) & 1) === 0;
        const spritePtrBase = screenAddr + 0x03F8;
        const ptrInCharRom = vicHasCharRom && ((spritePtrBase & 0x3000) === 0x1000);
        const w = this.width;
        const rowOffset = canvasY * w;
        // Sprites still collide under the side border, but it hides them.
        const windowLeft = this.borderX;
        const windowRight = this.borderX + this.screenWidth;
        const xToCanvas = this.borderX - SPRITE_X_OFFSET;
        // PAL lines are 504 pixels wide (63 cycles * 8), NTSC 512 (64 * 8).
        const lineWidth = memory.clockFrequency === 1022727 ? 512 : 504;

        // Render sprites in reverse order (7 to 0) so lower-numbered sprites appear on top
        for (let sprite = 7; sprite >= 0; sprite--) {
            const spriteBit = 1 << sprite;
            if (!(activeMask & spriteBit)) continue;

            const vicX = io[sprite * 2] | ((io[0x010] & spriteBit) ? 0x100 : 0);
            const vicY = io[0x001 + sprite * 2];
            const spriteY = vicY - SPRITE_Y_OFFSET + this.borderY;
            const yExpand = spriteYExpand & spriteBit;
            const spriteRow = yExpand ? ((canvasY - spriteY) >> 1) : (canvasY - spriteY);

            const ptrAddr = spritePtrBase + sprite;
            const spritePtr = ptrInCharRom ? rom_chars[ptrAddr & 0x0FFF] : ram[ptrAddr];
            const spriteDataAddr = vicBank + spritePtr * 64;
            const dataInCharRom = vicHasCharRom && ((spriteDataAddr & 0x3000) === 0x1000);
            const spriteColor = PALETTE[io[0x027 + sprite] & 0x0F];

            const isMulticolor = spriteMulticolor & spriteBit;
            // X expansion doubles the width of every pixel, so both the pixel
            // offset within the sprite and the pixel width scale by 2.
            const xScale = (spriteXExpand & spriteBit) ? 2 : 1;
            const isBehindBackground = spritePriority & spriteBit;

            // Render this row of the sprite (3 bytes = 24 pixels)
            for (let byteCol = 0; byteCol < 3; byteCol++) {
                const byteAddr = spriteDataAddr + spriteRow * 3 + byteCol;
                const spriteDataByte = dataInCharRom ? rom_chars[byteAddr & 0x0FFF] : ram[byteAddr];
                if (spriteDataByte === 0) continue;

                if (isMulticolor) {
                    // Multicolor mode: pixels are 2 (or 4 when expanded) wide
                    for (let bitPairIdx = 0; bitPairIdx < 4; bitPairIdx++) {
                        const colorBits = (spriteDataByte >> (6 - bitPairIdx * 2)) & 0x03;
                        if (colorBits === 0) continue; // Transparent

                        let pixelColor;
                        switch (colorBits) {
                            case 1: pixelColor = spriteMulticolor0; break;
                            case 2: pixelColor = spriteColor; break;
                            case 3: pixelColor = spriteMulticolor1; break;
                        }

                        const baseVicX = vicX + (byteCol * 8 + bitPairIdx * 2) * xScale;
                        const xWidth = 2 * xScale;

                        for (let dx = 0; dx < xWidth; dx++) {
                            let vicPx = baseVicX + dx;
                            if (vicPx >= lineWidth) vicPx -= lineWidth;
                            const px = vicPx + xToCanvas;

                            if (recordCollisions) {
                                const otherSprite = collision[vicPx];
                                if (otherSprite !== -1) {
                                    io[0x01E] |= spriteBit | (1 << otherSprite);
                                }
                                collision[vicPx] = sprite;
                            }

                            const hitBg = px >= 0 && px < w && this.graphicsForeground[px];
                            if (hitBg) {
                                if (recordCollisions) io[0x01F] |= spriteBit;
                                // Behind-background sprites only show on background pixels
                                if (isBehindBackground) continue;
                            }
                            if (visible && px >= windowLeft && px < windowRight) {
                                frameBuffer[rowOffset + px] = pixelColor;
                            }
                        }
                    }
                } else {
                    // Single color mode
                    for (let bit = 0; bit < 8; bit++) {
                        if (!(spriteDataByte & (0x80 >> bit))) continue;

                        const baseVicX = vicX + (byteCol * 8 + bit) * xScale;

                        for (let dx = 0; dx < xScale; dx++) {
                            let vicPx = baseVicX + dx;
                            if (vicPx >= lineWidth) vicPx -= lineWidth;
                            const px = vicPx + xToCanvas;

                            if (recordCollisions) {
                                const otherSprite = collision[vicPx];
                                if (otherSprite !== -1) {
                                    io[0x01E] |= spriteBit | (1 << otherSprite);
                                }
                                collision[vicPx] = sprite;
                            }

                            const hitBg = px >= 0 && px < w && this.graphicsForeground[px];
                            if (hitBg) {
                                if (recordCollisions) io[0x01F] |= spriteBit;
                                if (isBehindBackground) continue;
                            }
                            if (visible && px >= windowLeft && px < windowRight) {
                                frameBuffer[rowOffset + px] = spriteColor;
                            }
                        }
                    }
                }
            }
        }

        if (recordCollisions && memory.vic) {
            let irqBits = 0;
            if (prevBgColl === 0 && io[0x01F] !== 0) irqBits |= 0x02;
            if (prevSpriteColl === 0 && io[0x01E] !== 0) irqBits |= 0x04;
            if (irqBits) {
                memory.vic.irqStatus |= irqBits;
                if (typeof memory.updateIRQLine === 'function') memory.updateIRQLine();
            }
        }
    }
}
