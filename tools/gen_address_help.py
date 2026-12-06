#!/usr/bin/env python3
"""
Build the code editor's address index, web/static/js/lab/address-help.json.

Each row is [start, end, label, summary]: a documented memory location or
range and one sentence about it, sorted by start. lab/code-help.js answers
with the narrowest row that contains an address, so a register's own row
wins over its chip's range, which wins over the memory region around it.

The rows come from two places:
- The book's locations in memmap-data.json (tools/parse_memmap.py), each
  summed up by its title, with a few OCR slips repaired.
- LEARNER_NOTES below, written by hand for the hardware and KERNAL entry
  points that beginners' programs touch. The parsed book misses many of
  them (the OCR moved their labels away from their headings, and the jump
  table is a table) and describes registers as bit lists, so a note
  replaces the book's row for the same range. A note also stands in for
  the odd heading the scan lost.

Run it after regenerating memmap-data.json or editing a note; the tests
check that the published file matches:
    python tools/gen_address_help.py
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MEMMAP_DATA = ROOT / "web" / "static" / "js" / "memmap-data.json"
ADDRESS_HELP = ROOT / "web" / "static" / "js" / "lab" / "address-help.json"

# The editor shows a summary on one line.
SUMMARY_LIMIT = 140

# OCR slips in the book's titles, repaired for display only.
OCR_REPAIRS = [
    (re.compile(r"\bKemal\b"), "Kernal"),
    (re.compile(r"\bFACl\b"), "FAC1"),
    (re.compile(r"\b(PRINT|INPUT)\*"), r"\1#"),
    (re.compile(r"\b(LEFT|RIGHT)S\b"), r"\1$"),
    (re.compile(r"\bBASIC'S\b"), "BASIC's"),
    (re.compile(r"\bCurrnetly\b"), "Currently"),
    (re.compile(r"\bKeypresss\b"), "Keypress"),
    # The scan lost these zeros.
    (re.compile(r"\bBetween and\b"), "Between 0 and"),
    (re.compile(r"\(Set to for\b"), "(Set to 0 for"),
    (re.compile(r"\bGreater Than Is\b"), "Greater Than 0 Is"),
    # Margin marks from the scan.
    (re.compile(r"\^"), " "),
]


# ============================================================================
# LEARNER NOTES
#
# Hand-written, in British spelling. A note replaces the book's row for the
# same range; every other book row is kept.
# ============================================================================


def _sprite_notes():
    for n in range(8):
        yield (
            0xD000 + 2 * n,
            0xD000 + 2 * n,
            f"SP{n}X",
            f"Sprite {n} X position, low 8 bits: 24 is the left edge of the text,"
            f" and bit {n} of $D010 adds 256.",
        )
        yield (
            0xD001 + 2 * n,
            0xD001 + 2 * n,
            f"SP{n}Y",
            f"Sprite {n} Y position: 50 puts its top on the first row of text.",
        )


def _sprite_colour_notes():
    for n in range(8):
        yield (
            0xD027 + n,
            0xD027 + n,
            f"SP{n}COL",
            f"Sprite {n} colour (0-15); in a multicolour sprite, the colour of"
            " bit pair 10.",
        )


def _sprite_pointer_notes():
    for n in range(8):
        yield (
            0x07F8 + n,
            0x07F8 + n,
            f"SPRITE {n} PTR",
            f"Sprite {n} shape pointer (screen at $0400): the shape is at 64 times"
            " this value, so 13 means $0340.",
        )


def _voice_notes():
    for voice, base in ((1, 0xD400), (2, 0xD407), (3, 0xD40E)):
        registers = [
            (f"FRELO{voice}", "frequency, low byte: the fine part of the pitch."),
            (
                f"FREHI{voice}",
                "frequency, high byte: the coarse part of the pitch;"
                " a bigger number plays higher.",
            ),
            (f"PWLO{voice}", "pulse width, low byte, for the pulse waveform."),
            (
                f"PWHI{voice}",
                "pulse width, high 4 bits: 8 here and 0 in the low byte"
                " make a square wave.",
            ),
            (
                f"VCREG{voice}",
                "control: bit 0 starts a note (clear it to release), bits 4-7"
                " pick triangle, sawtooth, pulse or noise.",
            ),
            (
                f"ATDCY{voice}",
                "attack (bits 4-7) and decay (bits 0-3) times, from 0 fastest"
                " to 15 slowest.",
            ),
            (
                f"SUREL{voice}",
                "sustain volume (bits 4-7) and release time (bits 0-3), each 0-15.",
            ),
        ]
        for offset, (label, text) in enumerate(registers):
            yield (base + offset, base + offset, label, f"Voice {voice} {text}")


# One row per line reads best for these tables, so Black leaves them alone.
# fmt: off

# The KERNAL's jump table: (address, routine, what it does and how to call it).
KERNAL_JUMP_TABLE = [
    (0xFF81, "CINT", "Initialises the screen editor and the VIC-II, and clears the screen."),
    (0xFF84, "IOINIT", "Initialises the CIAs, SID volume and CPU port, and starts the 60 Hz IRQ timer."),
    (0xFF87, "RAMTAS", "Clears zero page and pages 2-3, measures RAM, and sets up the tape buffer and the screen at $0400."),
    (0xFF8A, "RESTOR", "Puts back the KERNAL's default vectors at $0314-$0333."),
    (0xFF8D, "VECTOR", "Copies the vectors at $0314-$0333 to (carry set) or from (carry clear) the table at X/Y."),
    (0xFF90, "SETMSG", "Chooses which KERNAL messages appear: bit 7 of A for control messages, bit 6 for errors."),
    (0xFF93, "SECOND", "Sends a secondary address (A) to a serial bus device after LISTEN."),
    (0xFF96, "TKSA", "Sends a secondary address (A) to a serial bus device after TALK."),
    (0xFF99, "MEMTOP", "Reads (carry set) or sets (carry clear) the top of BASIC's RAM in X/Y."),
    (0xFF9C, "MEMBOT", "Reads (carry set) or sets (carry clear) the bottom of BASIC's RAM in X/Y."),
    (0xFF9F, "SCNKEY", "Scans the keyboard and queues any key pressed; the IRQ handler calls it for you."),
    (0xFFA2, "SETTMO", "Sets the time-out flag (A) for an IEEE-488 interface cartridge."),
    (0xFFA5, "ACPTR", "Reads a byte from the serial bus into A, after TALK and TKSA."),
    (0xFFA8, "CIOUT", "Sends the byte in A over the serial bus, after LISTEN and SECOND."),
    (0xFFAB, "UNTLK", "Tells the talking serial bus device to stop."),
    (0xFFAE, "UNLSN", "Tells the listening serial bus devices to stop."),
    (0xFFB1, "LISTEN", "Tells the serial bus device numbered in A to listen."),
    (0xFFB4, "TALK", "Tells the serial bus device numbered in A to talk."),
    (0xFFB7, "READST", "Returns the I/O status in A, the same as BASIC's ST: 64 means end of file."),
    (0xFFBA, "SETLFS", "Sets the file number (A), device (X, 8 for disk) and secondary address (Y) for OPEN, LOAD or SAVE."),
    (0xFFBD, "SETNAM", "Sets the file name for OPEN, LOAD or SAVE: A = its length, X/Y = its address (low, high)."),
    (0xFFC0, "OPEN", "Opens the file set up by SETLFS and SETNAM."),
    (0xFFC3, "CLOSE", "Closes the file whose number is in A."),
    (0xFFC6, "CHKIN", "Makes file X the input for CHRIN and GETIN."),
    (0xFFC9, "CHKOUT", "Makes file X the output for CHROUT."),
    (0xFFCC, "CLRCHN", "Returns input to the keyboard and output to the screen."),
    (0xFFCF, "CHRIN", "Reads a character into A; from the keyboard it waits for RETURN, then hands over the line a character at a time."),
    (0xFFD2, "CHROUT", "Prints the PETSCII character in A at the cursor, or to the current output: LDA #65, JSR $FFD2 prints an A."),
    (0xFFD5, "LOAD", "Loads the file set up by SETLFS and SETNAM: A = 0 (1 verifies), X/Y = where, if the secondary address is 0."),
    (0xFFD8, "SAVE", "Saves memory to the file set up by SETLFS and SETNAM: A = zero-page pointer to the start, X/Y = end + 1."),
    (0xFFDB, "SETTIM", "Sets the jiffy clock (TI) from A (low byte), X and Y (high byte)."),
    (0xFFDE, "RDTIM", "Reads the jiffy clock (TI) into A (low byte), X and Y (high byte)."),
    (0xFFE1, "STOP", "Checks the RUN/STOP key: the Z flag is set if it is pressed."),
    (0xFFE4, "GETIN", "Takes a key from the keyboard buffer into A without waiting: 0 if none was pressed."),
    (0xFFE7, "CLALL", "Forgets every open file and returns input and output to the keyboard and screen."),
    (0xFFEA, "UDTIM", "Advances the jiffy clock and checks RUN/STOP; the IRQ handler calls it 60 times a second."),
    (0xFFED, "SCREEN", "Returns the screen size: X = 40 columns, Y = 25 rows."),
    (0xFFF0, "PLOT", "Reads (carry set) or moves (carry clear) the cursor: X = row, Y = column."),
    (0xFFF3, "IOBASE", "Returns the address of the I/O chips in X/Y: $DC00, CIA 1."),
]

LEARNER_NOTES = [
    # Memory regions: the answer when no single location is documented.
    (0x0000, 0x00FF, "ZERO PAGE", "BASIC and KERNAL workspace, reached with shorter, faster one-byte addresses."),
    (0x0100, 0x01FF, "STACK", "The 6502 stack: JSR, PHA and interrupts push from $01FF downwards, and RTS, PLA and RTI pull back."),
    (0x0200, 0x03FF, "WORKSPACE", "BASIC and KERNAL working storage: buffers, tables and the RAM vectors."),
    (0x0400, 0x07FF, "VICSCN", "Screen memory: 1000 screen codes, 40 to a row from the top left; POKE 1024,1 puts an A in the corner."),
    (0x0800, 0x9FFF, "BASIC RAM", "Programs start at $0801 (2049), with their variables, arrays and strings above them."),
    (0xA000, 0xBFFF, "BASIC ROM", "The BASIC V2 interpreter; clear bit 0 of $0001 (LORAM) and the RAM underneath shows instead."),
    (0xC000, 0xCFFF, "FREE RAM", "4 KB that BASIC never uses: the usual home for machine code, started with SYS 49152."),
    (0xD000, 0xDFFF, "I/O", "The VIC-II, SID, colour RAM and CIAs; clear bit 2 of $0001 and the character ROM shows instead."),
    (0xE000, 0xFFFF, "KERNAL ROM", "The operating system; clear bit 1 of $0001 (HIRAM) and the RAM underneath shows instead."),
    # The CPU port and the system area.
    (0x0000, 0x0000, "D6510", "CPU port direction: a 1 bit makes the matching bit of $0001 an output. The KERNAL sets $2F."),
    (0x0001, 0x0001, "R6510", "CPU port: bits 0-2 switch BASIC, the KERNAL and I/O or character ROM in and out; bits 3-5 run the cassette. Normally $37."),
    (0x00FB, 0x00FE, "FREKZP", "Four zero-page bytes that BASIC and the KERNAL leave alone: the place for your own ($FB),Y pointers."),
    (0x0200, 0x0258, "BUF", "BASIC's input buffer: a line typed at READY. or for INPUT is kept here while it is read."),
    (0x02A7, 0x02FF, "UNUSED", "89 free bytes, a handy home for a short routine; 704-767 ($02C0) can hold sprite shape 11."),
    (0x0314, 0x0315, "CINV", "IRQ vector, normally $EA31: the KERNAL jumps through it 60 times a second, so point it at your own routine."),
    (0x0316, 0x0317, "CBINV", "BRK vector, normally $FE66, which restores the vectors and I/O and goes back to READY."),
    (0x0318, 0x0319, "NMINV", "NMI vector, normally $FE47: RUN/STOP with RESTORE and CIA 2's interrupts come through here."),
    (0x0328, 0x0329, "ISTOP", "Vector to the RUN/STOP key test, normally $F6ED; POKE 808,239 disables the key."),
    (0x0334, 0x033B, "UNUSED", "Eight free bytes for your own vectors or data."),
    (0x033C, 0x03FB, "TBUFFR", "Cassette buffer: 192 bytes, free while the tape is idle, often used for sprite shape 13 at $0340."),
    (0x03FC, 0x03FF, "UNUSED", "Four more free bytes."),
    (0x07E8, 0x07F7, "UNUSED", "Sixteen free bytes between the screen and the sprite pointers."),
    *_sprite_pointer_notes(),
    # The scan swapped this heading for a stray word.
    (0xA052, 0xA07F, "FUNDSP", "Function dispatch table: the address of the routine behind each BASIC function, in token order."),
    # VIC-II video chip.
    (0xD000, 0xD3FF, "VIC-II", "The video chip: 47 registers at $D000-$D02E, repeated every 64 bytes up to $D3FF."),
    *_sprite_notes(),
    (0xD010, 0xD010, "MSIGX", "Bit 8 of every sprite's X position: set bit n to move sprite n past X=255, to the right of the screen."),
    (0xD011, 0xD011, "SCROLY", "Vertical scroll (bits 0-2), 25/24 rows (bit 3), screen on (bit 4), bitmap (bit 5), extended colour (bit 6), raster bit 8."),
    (0xD012, 0xD012, "RASTER", "Raster line: reading gives the line being drawn; writing sets the line for a raster interrupt. Bit 8 is in $D011."),
    (0xD013, 0xD013, "LPENX", "Light pen X position, in steps of two pixels."),
    (0xD014, 0xD014, "LPENY", "Light pen Y position."),
    (0xD015, 0xD015, "SPENA", "Sprite enable: set bit n to show sprite n; POKE 53269,255 turns on all eight."),
    (0xD016, 0xD016, "SCROLX", "Horizontal scroll (bits 0-2), 40/38 columns (bit 3) and multicolour mode (bit 4)."),
    (0xD017, 0xD017, "YXPAND", "Sprite double height: set bit n to stretch sprite n vertically."),
    (0xD018, 0xD018, "VMCSB", "Where the VIC-II reads: bits 4-7 pick screen memory, bits 1-3 the character set or bitmap, within its bank."),
    (0xD019, 0xD019, "VICIRQ", "Interrupt flags: bit 0 raster, bit 1 sprite-background, bit 2 sprite-sprite; write a 1 to a bit to acknowledge it."),
    (0xD01A, 0xD01A, "IRQMSK", "Interrupt enable: bit 0 raster, bit 1 sprite-background and bit 2 sprite-sprite collisions."),
    (0xD01B, 0xD01B, "SPBGPR", "Sprite priority: set bit n to put sprite n behind the text and graphics."),
    (0xD01C, 0xD01C, "SPMC", "Sprite multicolour: set bit n to give sprite n three colours at half the horizontal detail."),
    (0xD01D, 0xD01D, "XXPAND", "Sprite double width: set bit n to stretch sprite n horizontally."),
    (0xD01E, 0xD01E, "SPSPCL", "Sprite-sprite collisions: bit n is set when sprite n touches another; reading clears it."),
    (0xD01F, 0xD01F, "SPBGCL", "Sprite-background collisions: bit n is set when sprite n touches text or graphics; reading clears it."),
    (0xD020, 0xD020, "EXTCOL", "Border colour (0-15): POKE 53280,0 makes it black. Only bits 0-3 exist; the others read as 1."),
    (0xD021, 0xD021, "BGCOL0", "Background colour (0-15) behind the text: POKE 53281,0 makes it black."),
    (0xD022, 0xD022, "BGCOL1", "Background colour 1, used by multicolour and extended-colour text."),
    (0xD023, 0xD023, "BGCOL2", "Background colour 2, used by multicolour and extended-colour text."),
    (0xD024, 0xD024, "BGCOL3", "Background colour 3, used by extended-colour text."),
    (0xD025, 0xD025, "SPMC0", "Sprite multicolour 0: the colour of bit pair 01 in every multicolour sprite."),
    (0xD026, 0xD026, "SPMC1", "Sprite multicolour 1: the colour of bit pair 11 in every multicolour sprite."),
    *_sprite_colour_notes(),
    (0xD02F, 0xD03F, "UNUSED", "Not connected: these VIC-II addresses read 255, and writes do nothing."),
    # SID sound chip.
    (0xD400, 0xD7FF, "SID", "The sound chip: 29 registers at $D400-$D41C, repeated every 32 bytes up to $D7FF."),
    *_voice_notes(),
    (0xD415, 0xD415, "CUTLO", "Filter cutoff frequency, low 3 bits."),
    (0xD416, 0xD416, "CUTHI", "Filter cutoff frequency, high 8 bits."),
    (0xD417, 0xD417, "RESON", "Filter resonance (bits 4-7) and which voices go through the filter (bits 0-2 for voices 1-3)."),
    (0xD418, 0xD418, "SIGVOL", "Volume (bits 0-3; POKE 54296,15 is loudest), filter mode (bits 4-6) and voice 3 off (bit 7)."),
    (0xD419, 0xD419, "POTX", "Paddle X position (0-255) from a paddle or mouse on a joystick port."),
    (0xD41A, 0xD41A, "POTY", "Paddle Y position (0-255) from a paddle or mouse on a joystick port."),
    (0xD41B, 0xD41B, "RANDOM", "Voice 3's waveform output; with voice 3 playing noise it gives random numbers."),
    (0xD41C, 0xD41C, "ENV3", "Voice 3's envelope level (0-255), for effects that follow its volume."),
    (0xD41D, 0xD41F, "UNUSED", "Not connected: the SID has no registers here."),
    # Colour RAM.
    (0xD800, 0xDBFF, "COLOUR RAM", "The colour (0-15) of each character on screen, in screen order; POKE 55296,2 makes the top-left one red."),
    # CIA 1: keyboard, joysticks and the IRQ timer.
    (0xDC00, 0xDCFF, "CIA 1", "Keyboard, joysticks, timers and the 60 Hz IRQ; the 16 registers repeat every 16 bytes."),
    (0xDC00, 0xDC00, "CIAPRA", "Joystick 2 in bits 0-4 (up, down, left, right, fire; 0 when pressed); writes select keyboard columns."),
    (0xDC01, 0xDC01, "CIAPRB", "Keyboard rows of the selected columns, and joystick 1 in bits 0-4 (up, down, left, right, fire; 0 when pressed)."),
    (0xDC02, 0xDC02, "CIDDRA", "Data direction for $DC00: a 1 bit is an output. The KERNAL sets $FF."),
    (0xDC03, 0xDC03, "CIDDRB", "Data direction for $DC01: a 1 bit is an output. The KERNAL sets $00."),
    (0xDC04, 0xDC04, "TIMALO", "Timer A, low byte: reads give the count, writes set the start value. The KERNAL's 60 Hz IRQ uses it."),
    (0xDC05, 0xDC05, "TIMAHI", "Timer A, high byte: reads give the count, writes set the start value."),
    (0xDC06, 0xDC06, "TIMBLO", "Timer B, low byte: reads give the count, writes set the start value."),
    (0xDC07, 0xDC07, "TIMBHI", "Timer B, high byte: reads give the count, writes set the start value."),
    (0xDC08, 0xDC08, "TODTEN", "Time-of-day clock, tenths of a second (BCD); reading it releases the time held by reading $DC0B."),
    (0xDC09, 0xDC09, "TODSEC", "Time-of-day clock, seconds (BCD)."),
    (0xDC0A, 0xDC0A, "TODMIN", "Time-of-day clock, minutes (BCD)."),
    (0xDC0B, 0xDC0B, "TODHRS", "Time-of-day clock, hours (BCD, bit 7 set for PM); reading it holds the time until $DC08 is read."),
    (0xDC0C, 0xDC0C, "CIASDR", "Serial shift register: shifts 8 bits in or out on the user port's SP line."),
    (0xDC0D, 0xDC0D, "CIAICR", "Interrupt control: reading tells which timer fired and clears it; write $7F to stop CIA 1's IRQs, $81 for timer A."),
    (0xDC0E, 0xDC0E, "CIACRA", "Timer A control: bit 0 starts it, bit 3 makes it run once, bit 4 reloads the start value."),
    (0xDC0F, 0xDC0F, "CIACRB", "Timer B control: bit 0 starts it, bit 3 makes it run once, bits 5-6 choose what it counts."),
    # CIA 2: VIC-II bank, serial bus, user port and NMIs.
    (0xDD00, 0xDDFF, "CIA 2", "VIC-II bank, serial bus, user port and the NMI timers; the 16 registers repeat every 16 bytes."),
    (0xDD00, 0xDD00, "CI2PRA", "Bits 0-1 pick the VIC-II's 16 KB bank, inverted (3 = $0000, 0 = $C000); bits 3-7 run the serial bus."),
    (0xDD01, 0xDD01, "CI2PRB", "User port data lines, also used for RS-232."),
    (0xDD02, 0xDD02, "C2DDRA", "Data direction for $DD00: a 1 bit is an output. The KERNAL sets $3F."),
    (0xDD03, 0xDD03, "C2DDRB", "Data direction for $DD01, the user port: a 1 bit is an output."),
    (0xDD04, 0xDD04, "TI2ALO", "CIA 2 timer A, low byte; CIA 2's interrupts arrive as NMIs, used for RS-232."),
    (0xDD05, 0xDD05, "TI2AHI", "CIA 2 timer A, high byte."),
    (0xDD06, 0xDD06, "TI2BLO", "CIA 2 timer B, low byte."),
    (0xDD07, 0xDD07, "TI2BHI", "CIA 2 timer B, high byte."),
    (0xDD08, 0xDD08, "TO2TEN", "CIA 2 time-of-day clock, tenths of a second (BCD)."),
    (0xDD09, 0xDD09, "TO2SEC", "CIA 2 time-of-day clock, seconds (BCD)."),
    (0xDD0A, 0xDD0A, "TO2MIN", "CIA 2 time-of-day clock, minutes (BCD)."),
    (0xDD0B, 0xDD0B, "TO2HRS", "CIA 2 time-of-day clock, hours (BCD, bit 7 set for PM)."),
    (0xDD0C, 0xDD0C, "CI2SDR", "CIA 2 serial shift register."),
    (0xDD0D, 0xDD0D, "CI2ICR", "CIA 2 interrupt control; its interrupts are NMIs. Reading tells which fired and clears it."),
    (0xDD0E, 0xDD0E, "CI2CRA", "CIA 2 timer A control: bit 0 starts it, bit 3 makes it run once."),
    (0xDD0F, 0xDD0F, "CI2CRB", "CIA 2 timer B control: bit 0 starts it, bit 3 makes it run once."),
    (0xDE00, 0xDEFF, "I/O 1", "Free for cartridge hardware on the expansion port."),
    (0xDF00, 0xDFFF, "I/O 2", "Free for cartridge hardware on the expansion port."),
    # KERNAL routines that programs call or hook.
    (0xE544, 0xE544, "CLEAR SCREEN", "Clears the screen and homes the cursor, as PRINT CHR$(147) does."),
    (0xE566, 0xE566, "HOME CURSOR", "Moves the cursor to the top-left corner without clearing the screen."),
    (0xEA31, 0xEA31, "IRQ HANDLER", "Updates the clock, blinks the cursor and scans the keyboard, 60 times a second; end your own IRQ routine with JMP $EA31."),
    (0xEA81, 0xEA81, "IRQ EXIT", "Pulls Y, X and A off the stack and returns with RTI; ending your IRQ routine with JMP $EA81 skips the KERNAL's work."),
    (0xFCE2, 0xFCE2, "RESET", "Where the C64 starts at power-on: sets up memory, I/O and the vectors, then starts a cartridge or BASIC."),
    (0xFE43, 0xFE43, "NMI ENTRY", "Where the CPU goes on an NMI: it sets the interrupt flag and jumps through the vector at $0318."),
    (0xFE47, 0xFE47, "NMI HANDLER", "Handles RUN/STOP with RESTORE, which goes back to READY, and the RS-232 timing."),
    (0xFE66, 0xFE66, "BRK HANDLER", "Where BRK goes by default: restores the vectors and I/O and warm-starts BASIC at READY."),
    (0xFF48, 0xFF48, "IRQ ENTRY", "Where the CPU goes on an IRQ or BRK: saves A, X and Y, then jumps through $0314 (or $0316 for BRK)."),
    (0xFF81, 0xFFF5, "JUMP TABLE", "Entry points that stay put in every KERNAL version, so call these rather than the ROM routines themselves."),
    *((address, address, name, text) for address, name, text in KERNAL_JUMP_TABLE),
    (0xFFFA, 0xFFFB, "NMI VECTOR", "The CPU fetches the address of its NMI handler from here: $FE43 in the KERNAL."),
    (0xFFFC, 0xFFFD, "RESET VECTOR", "The CPU starts at the address stored here after a reset: $FCE2 in the KERNAL."),
    (0xFFFE, 0xFFFF, "IRQ VECTOR", "The address of the IRQ and BRK handler, $FF48 in the KERNAL; with the KERNAL banked out, store your own here."),
]

# fmt: on


# ============================================================================
# BUILDING THE INDEX
# ============================================================================


def readable(text):
    """Rejoin words hyphenated across the book's line breaks, on one line."""
    text = re.sub(r"(\w)-\n(?=[a-z])", r"\1", text or "")
    return re.sub(r"\s+", " ", text).strip()


def first_sentence(text, limit=SUMMARY_LIMIT):
    """The text up to its first full stop, cut at a word if still too long."""
    end = re.search(r"\.(?=\s+[A-Z(\"']|$)", text)
    sentence = text[: end.end()] if end else text
    if len(sentence) > limit:
        cut = sentence.rfind(" ", 0, limit - 1)
        sentence = sentence[: cut if cut > 0 else limit - 1].rstrip(",;:") + "…"
    return sentence


def book_summary(entry):
    """One sentence for a book location: its title, else its description."""
    text = readable(entry["title"]) or readable(entry["description"])
    for pattern, replacement in OCR_REPAIRS:
        text = pattern.sub(replacement, text)
    text = re.sub(r"\s+", " ", text).strip()
    if not text:
        return None
    sentence = first_sentence(text[0].upper() + text[1:])
    return sentence if sentence.endswith((".", "?", "!", "…")) else sentence + "."


def build_address_help(entries):
    """Rows for address-help.json from memmap-data.json's entries and the notes."""
    noted = [(start, end) for start, end, _, _ in LEARNER_NOTES]
    repeated = sorted({key for key in noted if noted.count(key) > 1})
    if repeated:
        raise ValueError(f"Learner notes repeat a range: {repeated}")

    rows = {}
    for entry in entries:
        start = entry["address"]
        end = start if entry["address_end"] is None else entry["address_end"]
        summary = book_summary(entry)
        if summary:
            # The book lists each range once; should it ever repeat one,
            # the first entry stands.
            rows.setdefault((start, end), [start, end, entry["name"], summary])
    for start, end, label, summary in LEARNER_NOTES:
        rows[(start, end)] = [start, end, label, summary]
    return sorted(rows.values(), key=lambda row: (row[0], row[1]))


def main():
    entries = json.loads(MEMMAP_DATA.read_text(encoding="utf-8"))["entries"]
    rows = build_address_help(entries)
    lines = [json.dumps(row, ensure_ascii=False, separators=(",", ":")) for row in rows]
    ADDRESS_HELP.write_text(
        "[\n" + ",\n".join(lines) + "\n]\n", encoding="utf-8", newline="\n"
    )
    size = ADDRESS_HELP.stat().st_size
    print(f"Wrote {len(rows)} locations to {ADDRESS_HELP} ({size:,} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
