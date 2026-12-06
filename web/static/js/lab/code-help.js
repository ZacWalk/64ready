//
// @fileoverview Reference data for the code editors' one-line explanations
// @module lab/code-help
//
// When the pointer or caret rests on something a learner may not know, the
// editor explains it in a line. This module holds what it says:
// - MNEMONIC_HELP: every 6502 mnemonic the assembler accepts, including the
//   undocumented opcodes the CPU runs (marked undocumented: true) and the
//   other names assemblers give them (aliasOf: the name used here).
// - BASIC_HELP: every BASIC V2 token, keyed as the tokenizer spells it (TAB(
//   and SPC( keep their bracket), plus ?, π, <>, <=, >= and the reserved
//   variables TI, TI$ and ST.
// - CONTROL_CODE_HELP and explainControlCode(): the {CLR}-style codes the
//   BASIC editor expands inside strings.
// - parseAddress() and loadAddressHelp(): an address written $D020 or 53280,
//   and the documented location it falls in. tools/gen_address_help.py builds
//   the index, address-help.json, from memmap-data.json and its own notes.
//
// @see https://www.turbo8bit.com/
//

import { parseControlCode } from '../emulator/basic-tokenizer.js';

// ============================================================================
// 6502 MNEMONICS
// ============================================================================

//
// flags lists the status flags an instruction changes, in N V D I Z C order,
// or '-' for none. Examples are separated by ' · '.
//
export const MNEMONIC_HELP = {
    // Load and store
    LDA: { name: 'Load A', summary: 'Copies a value into the accumulator (A), the register that most arithmetic and logic works on.', flags: 'N Z', example: 'LDA #$05 · LDA $D020 · LDA TABLE,X' },
    LDX: { name: 'Load X', summary: 'Copies a value into the X register, often a counter or an index into a table.', flags: 'N Z', example: 'LDX #$00 · LDX $FB · LDX TABLE,Y' },
    LDY: { name: 'Load Y', summary: 'Copies a value into the Y register, often a counter or the index for ($FB),Y.', flags: 'N Z', example: 'LDY #$27 · LDY $FC · LDY TABLE,X' },
    STA: { name: 'Store A', summary: 'Copies A into memory, leaving A and the flags unchanged: STA $D020 sets the border colour.', flags: '-', example: 'STA $D020 · STA $0400,X · STA ($FB),Y' },
    STX: { name: 'Store X', summary: 'Copies X into memory, leaving X and the flags unchanged.', flags: '-', example: 'STX $D021 · STX $FB · STX TABLE' },
    STY: { name: 'Store Y', summary: 'Copies Y into memory, leaving Y and the flags unchanged.', flags: '-', example: 'STY $D012 · STY $FC · STY TABLE' },

    // Transfers between registers
    TAX: { name: 'Transfer A to X', summary: 'Copies A into X; A keeps its value.', flags: 'N Z', example: 'TAX' },
    TAY: { name: 'Transfer A to Y', summary: 'Copies A into Y; A keeps its value.', flags: 'N Z', example: 'TAY' },
    TXA: { name: 'Transfer X to A', summary: 'Copies X into A, so it can be added to or pushed: only A can do those.', flags: 'N Z', example: 'TXA' },
    TYA: { name: 'Transfer Y to A', summary: 'Copies Y into A, so it can be added to or pushed: only A can do those.', flags: 'N Z', example: 'TYA' },
    TSX: { name: 'Transfer stack pointer to X', summary: 'Copies the stack pointer into X, to see how deep the stack is or to read what is on it.', flags: 'N Z', example: 'TSX' },
    TXS: { name: 'Transfer X to stack pointer', summary: 'Copies X into the stack pointer, moving the stack: LDX #$FF then TXS empties it. No flags change.', flags: '-', example: 'LDX #$FF · TXS' },

    // The stack
    PHA: { name: 'Push A', summary: 'Saves A on the stack at $0100-$01FF; PLA brings it back, last in, first out.', flags: '-', example: 'PHA' },
    PHP: { name: 'Push processor status', summary: 'Saves the flags on the stack; PLP brings them back.', flags: '-', example: 'PHP' },
    PLA: { name: 'Pull A', summary: 'Takes the last byte pushed off the stack and puts it in A.', flags: 'N Z', example: 'PLA' },
    PLP: { name: 'Pull processor status', summary: 'Takes the last byte pushed off the stack and puts it in the flags, restoring what PHP saved.', flags: 'N V D I Z C', example: 'PLP' },

    // Arithmetic
    ADC: { name: 'Add with carry', summary: 'Adds a value plus the carry to A: CLC first for a fresh sum, or keep the carry to add bigger numbers. Decimal after SED.', flags: 'N V Z C', example: 'CLC · ADC #$10' },
    SBC: { name: 'Subtract with borrow', summary: 'Subtracts a value and the borrow (the carry, inverted) from A: SEC first for a plain subtraction. Decimal after SED.', flags: 'N V Z C', example: 'SEC · SBC #$01' },
    INC: { name: 'Increment memory', summary: 'Adds 1 to a memory location, going from 255 round to 0; the carry is not touched.', flags: 'N Z', example: 'INC $D020 · INC COUNT' },
    DEC: { name: 'Decrement memory', summary: 'Subtracts 1 from a memory location, going from 0 round to 255; the carry is not touched.', flags: 'N Z', example: 'DEC $D020 · DEC COUNT' },
    INX: { name: 'Increment X', summary: 'Adds 1 to X, going from 255 round to 0: the usual way to step through a table.', flags: 'N Z', example: 'INX' },
    INY: { name: 'Increment Y', summary: 'Adds 1 to Y, going from 255 round to 0.', flags: 'N Z', example: 'INY' },
    DEX: { name: 'Decrement X', summary: 'Subtracts 1 from X; DEX then BNE makes a loop that ends when X reaches 0.', flags: 'N Z', example: 'DEX · BNE LOOP' },
    DEY: { name: 'Decrement Y', summary: 'Subtracts 1 from Y; DEY then BNE makes a loop that ends when Y reaches 0.', flags: 'N Z', example: 'DEY · BNE LOOP' },

    // Compare
    CMP: { name: 'Compare with A', summary: 'Subtracts a value from A without keeping the result: Z set means equal, C set means A is at least the value.', flags: 'N Z C', example: 'CMP #$0D · CMP TABLE,X' },
    CPX: { name: 'Compare with X', summary: 'Compares X with a value as CMP does: Z set means equal, C set means X is at least the value.', flags: 'N Z C', example: 'CPX #40 · CPX COUNT' },
    CPY: { name: 'Compare with Y', summary: 'Compares Y with a value as CMP does: Z set means equal, C set means Y is at least the value.', flags: 'N Z C', example: 'CPY #$00 · CPY $FB' },

    // Logic and bits
    AND: { name: 'Bitwise AND', summary: 'Keeps only the bits of A that are also set in the value: AND #$0F clears the top four bits.', flags: 'N Z', example: 'AND #$0F · AND $DC00' },
    ORA: { name: 'Bitwise OR', summary: 'Sets the bits of A that are set in the value and leaves the rest: ORA #$80 turns on bit 7.', flags: 'N Z', example: 'ORA #$80 · ORA $D011' },
    EOR: { name: 'Bitwise exclusive OR', summary: 'Flips the bits of A that are set in the value: EOR #$FF inverts every bit.', flags: 'N Z', example: 'EOR #$FF · EOR TABLE,X' },
    BIT: { name: 'Test bits', summary: 'Tests memory against A without changing either: Z set means no bits in common; N and V copy bits 7 and 6.', flags: 'N V Z', example: 'BIT $D011 · BIT $FB' },

    // Shifts and rotates
    ASL: { name: 'Arithmetic shift left', summary: 'Moves every bit left one place, doubling the value: bit 7 goes into the carry and bit 0 becomes 0.', flags: 'N Z C', example: 'ASL A · ASL $FB' },
    LSR: { name: 'Logical shift right', summary: 'Moves every bit right one place, halving the value: bit 0 goes into the carry and bit 7 becomes 0.', flags: 'N Z C', example: 'LSR A · LSR $FB' },
    ROL: { name: 'Rotate left', summary: 'Moves every bit left through the carry: the old carry enters bit 0 and bit 7 becomes the new carry.', flags: 'N Z C', example: 'ROL A · ROL $FB' },
    ROR: { name: 'Rotate right', summary: 'Moves every bit right through the carry: the old carry enters bit 7 and bit 0 becomes the new carry.', flags: 'N Z C', example: 'ROR A · ROR $FB' },

    // Branches
    BPL: { name: 'Branch if plus', summary: 'Branches if N is clear: bit 7 of the last result was 0, so as a signed number it was positive.', flags: '-', example: 'BPL LOOP' },
    BMI: { name: 'Branch if minus', summary: 'Branches if N is set: bit 7 of the last result was 1, so as a signed number it was negative.', flags: '-', example: 'BMI DONE' },
    BVC: { name: 'Branch if overflow clear', summary: 'Branches if V is clear: the last signed sum fitted, or BIT found bit 6 clear.', flags: '-', example: 'BVC LOOP' },
    BVS: { name: 'Branch if overflow set', summary: 'Branches if V is set: a signed sum overflowed, or BIT found bit 6 set.', flags: '-', example: 'BVS DONE' },
    BCC: { name: 'Branch if carry clear', summary: 'Branches if C is clear: after a compare, the register was less than the value.', flags: '-', example: 'BCC LOOP' },
    BCS: { name: 'Branch if carry set', summary: 'Branches if C is set: after a compare, the register was greater than or equal to the value.', flags: '-', example: 'BCS DONE' },
    BNE: { name: 'Branch if not equal', summary: 'Branches if Z is clear: the last result was not 0, or a compare found the values different.', flags: '-', example: 'BNE LOOP' },
    BEQ: { name: 'Branch if equal', summary: 'Branches if Z is set: the last result was 0, or a compare found the values equal.', flags: '-', example: 'BEQ DONE' },

    // Jumps, subroutines and interrupts
    JMP: { name: 'Jump', summary: 'Carries on at another address; JMP ($0314) goes to the address stored at $0314-$0315.', flags: '-', example: 'JMP LOOP · JMP ($0314) · JMP $EA31' },
    JSR: { name: 'Jump to subroutine', summary: 'Calls a subroutine: pushes the return address (PC+2) on the stack and jumps; its RTS comes back here.', flags: '-', example: 'JSR $FFD2 · JSR $E544' },
    RTS: { name: 'Return from subroutine', summary: 'Returns from a subroutine: pulls the address JSR saved and carries on after it. Ends a program started by SYS.', flags: '-', example: 'RTS' },
    RTI: { name: 'Return from interrupt', summary: 'Ends an interrupt handler: pulls the flags and the address the interrupt saved, and carries on there.', flags: 'N V D I Z C', example: 'RTI' },
    BRK: { name: 'Break', summary: 'Stops with a software interrupt through the vector at $0316; on the C64 that ends the program at READY.', flags: 'I', example: 'BRK' },
    NOP: { name: 'No operation', summary: 'Does nothing for two cycles: fills a gap or wastes a moment.', flags: '-', example: 'NOP' },

    // Flags
    CLC: { name: 'Clear carry', summary: 'Clears the carry flag, as needed before ADC so that no stray carry is added.', flags: 'C', example: 'CLC · ADC #$01' },
    SEC: { name: 'Set carry', summary: 'Sets the carry flag, as needed before SBC so that no stray borrow is subtracted.', flags: 'C', example: 'SEC · SBC #$01' },
    CLI: { name: 'Clear interrupt disable', summary: 'Clears the I flag so that IRQs are taken again.', flags: 'I', example: 'CLI' },
    SEI: { name: 'Set interrupt disable', summary: 'Sets the I flag so that IRQs wait; use it while changing the IRQ vector at $0314.', flags: 'I', example: 'SEI' },
    CLV: { name: 'Clear overflow', summary: 'Clears the V flag; there is no instruction to set it.', flags: 'V', example: 'CLV' },
    CLD: { name: 'Clear decimal mode', summary: 'Turns decimal mode off, so ADC and SBC work in plain binary again.', flags: 'D', example: 'CLD' },
    SED: { name: 'Set decimal mode', summary: 'Turns decimal mode on: ADC and SBC treat each byte as two BCD digits, so $09 + $01 gives $10.', flags: 'D', example: 'SED · CLC · ADC #$01' },

    // Undocumented opcodes: the NMOS 6510 runs them, and programs that
    // squeeze out bytes and cycles use them.
    LAX: { name: 'Load A and X', summary: 'Loads the same value into both A and X, like LDA and LDX in one instruction.', flags: 'N Z', example: 'LAX $FB · LAX TABLE,Y · LAX ($FB),Y', undocumented: true },
    SAX: { name: 'Store A AND X', summary: 'Stores A AND X into memory, leaving A, X and the flags unchanged.', flags: '-', example: 'SAX $FB · SAX TABLE', undocumented: true },
    DCP: { name: 'Decrement and compare', summary: 'Subtracts 1 from memory, then compares A with the result: DEC and CMP in one instruction.', flags: 'N Z C', example: 'DCP $FB · DCP TABLE,X', undocumented: true },
    ISC: { name: 'Increment and subtract', summary: 'Adds 1 to memory, then subtracts the result from A with borrow: INC and SBC in one instruction.', flags: 'N V Z C', example: 'ISC $FB · ISC TABLE,X', undocumented: true },
    SLO: { name: 'Shift left and OR', summary: 'Shifts memory left one bit, then ORs the result into A: ASL and ORA in one instruction.', flags: 'N Z C', example: 'SLO $FB · SLO TABLE,X', undocumented: true },
    RLA: { name: 'Rotate left and AND', summary: 'Rotates memory left through the carry, then ANDs the result into A: ROL and AND in one instruction.', flags: 'N Z C', example: 'RLA $FB · RLA TABLE,X', undocumented: true },
    SRE: { name: 'Shift right and EOR', summary: 'Shifts memory right one bit, then exclusive-ORs the result into A: LSR and EOR in one instruction.', flags: 'N Z C', example: 'SRE $FB · SRE TABLE,X', undocumented: true },
    RRA: { name: 'Rotate right and add', summary: 'Rotates memory right through the carry, then adds the result to A: ROR and ADC in one instruction.', flags: 'N V Z C', example: 'RRA $FB · RRA TABLE,X', undocumented: true },
    ANC: { name: 'AND, copying bit 7 to carry', summary: 'ANDs A with a value, then copies bit 7 of the result into the carry.', flags: 'N Z C', example: 'ANC #$80', undocumented: true },
    ALR: { name: 'AND, then shift right', summary: 'ANDs A with a value, then shifts A right one bit: AND # and LSR A in one instruction.', flags: 'N Z C', example: 'ALR #$FE', undocumented: true },
    ARR: { name: 'AND, then rotate right', summary: 'ANDs A with a value, then rotates A right; C and V come out oddly, from bits 6 and 5 of the result.', flags: 'N V Z C', example: 'ARR #$7F', undocumented: true },
    SBX: { name: 'Subtract from A AND X', summary: 'Sets X to (A AND X) minus a value, ignoring the carry, and sets C as CMP would: steps X by any amount.', flags: 'N Z C', example: 'SBX #$08', undocumented: true },
    LXA: { name: 'Load A and X, unstable', summary: 'Puts A AND a value into A and X, but on real chips the result varies; only LXA #$00 is reliable.', flags: 'N Z', example: 'LXA #$00', undocumented: true },
    ANE: { name: 'AND X into A, unstable', summary: 'Puts A AND X AND a value into A, but on real chips the result varies, so programs avoid it.', flags: 'N Z', example: 'ANE #$00', undocumented: true },
    LAS: { name: 'Load A, X and stack pointer', summary: 'ANDs memory with the stack pointer and puts the result in A, X and the stack pointer.', flags: 'N Z', example: 'LAS TABLE,Y', undocumented: true },
    SHA: { name: 'Store A AND X AND high byte', summary: 'Stores A AND X AND (the high byte of the address + 1); unreliable when the index crosses a page.', flags: '-', example: 'SHA TABLE,Y · SHA ($FB),Y', undocumented: true },
    SHX: { name: 'Store X AND high byte', summary: 'Stores X AND (the high byte of the address + 1); unreliable when the index crosses a page.', flags: '-', example: 'SHX TABLE,Y', undocumented: true },
    SHY: { name: 'Store Y AND high byte', summary: 'Stores Y AND (the high byte of the address + 1); unreliable when the index crosses a page.', flags: '-', example: 'SHY TABLE,X', undocumented: true },
    TAS: { name: 'A AND X to stack pointer', summary: 'Sets the stack pointer to A AND X, then stores that AND (the high byte of the address + 1), as SHA does.', flags: '-', example: 'TAS TABLE,Y', undocumented: true },
    JAM: { name: 'Jam the CPU', summary: 'Halts the CPU: nothing runs again until the C64 is reset, which the Stop button does.', flags: '-', example: 'JAM', undocumented: true },
};

// Other names that assemblers give the same undocumented opcodes.
const MNEMONIC_ALIASES = {
    ISB: 'ISC', AXS: 'SBX', XAA: 'ANE', KIL: 'JAM',
    ASR: 'ALR', ATX: 'LXA', SHS: 'TAS', AHX: 'SHA',
};

for (const [alias, mnemonic] of Object.entries(MNEMONIC_ALIASES)) {
    const help = MNEMONIC_HELP[mnemonic];
    MNEMONIC_HELP[alias] = {
        ...help,
        example: help.example.replace(new RegExp(`\\b${mnemonic}\\b`, 'g'), alias),
        aliasOf: mnemonic
    };
}

// ============================================================================
// BASIC KEYWORDS
// ============================================================================

export const BASIC_HELP = {
    // Statements and functions, in token order ($80-$CB)
    END: { syntax: 'END', summary: 'Ends the program and returns to the READY prompt; unlike STOP, it prints no BREAK message.', example: '100 END' },
    FOR: { syntax: 'FOR var = start TO end [STEP size]', summary: 'Starts a counted loop that runs down to the matching NEXT; the body always runs at least once.', example: 'FOR I = 1 TO 10' },
    NEXT: { syntax: 'NEXT [var]', summary: 'Ends a FOR loop: adds the STEP to the variable and goes round again until it passes the end value.', example: 'NEXT I' },
    DATA: { syntax: 'DATA item, item, ...', summary: 'Holds numbers and strings for READ to take in order; a running program steps over DATA lines.', example: 'DATA 1, 2, 3, "FOUR"' },
    'INPUT#': { syntax: 'INPUT# file, var[, var]', summary: 'Reads values from a file or device opened with OPEN, like INPUT without the prompt.', example: 'INPUT#1, A$' },
    INPUT: { syntax: 'INPUT ["prompt";] var[, var]', summary: 'Waits for the user to type a value and press RETURN; it only works inside a program.', example: 'INPUT "YOUR NAME"; N$' },
    DIM: { syntax: 'DIM var(size[, size])', summary: 'Makes an array: DIM A(10) gives A(0) to A(10). Without DIM, an array gets indexes up to 10.', example: 'DIM A(20), B$(5, 5)' },
    READ: { syntax: 'READ var[, var]', summary: 'Copies the next DATA item into a variable; ?OUT OF DATA means there were no more.', example: 'READ A, B$' },
    LET: { syntax: '[LET] var = value', summary: 'Gives a variable a value; LET is optional. Only the first two letters of a name count: SCORE and SC are one variable.', example: 'LET A = 5' },
    GOTO: { syntax: 'GOTO line', summary: 'Jumps to a line number and carries on from there.', example: 'GOTO 10' },
    RUN: { syntax: 'RUN [line]', summary: 'Clears all variables, then runs the program from the start, or from the line given.', example: 'RUN 100' },
    IF: { syntax: 'IF condition THEN statements | line', summary: 'Runs the rest of the line only if the condition is true; otherwise BASIC goes on to the next line.', example: 'IF A > 10 THEN PRINT "BIG"' },
    RESTORE: { syntax: 'RESTORE', summary: 'Makes the next READ start again from the first DATA item in the program.', example: 'RESTORE' },
    GOSUB: { syntax: 'GOSUB line', summary: 'Calls the subroutine at a line; its RETURN comes back to the statement after the GOSUB.', example: 'GOSUB 1000' },
    RETURN: { syntax: 'RETURN', summary: 'Ends a subroutine and goes back to the statement after the GOSUB that called it.', example: '1090 RETURN' },
    REM: { syntax: 'REM text', summary: 'A remark: BASIC ignores everything after REM to the end of the line.', example: 'REM DRAW THE MAZE' },
    STOP: { syntax: 'STOP', summary: 'Halts the program with BREAK IN and the line number; CONT carries on from there.', example: '50 STOP' },
    ON: { syntax: 'ON n GOTO | GOSUB line, line, ...', summary: 'Goes to the nth line in the list (1 picks the first); if there is no nth line, it carries on.', example: 'ON K GOSUB 100, 200, 300' },
    WAIT: { syntax: 'WAIT address, mask[, flip]', summary: 'Pauses until the byte at an address has a bit of the mask set (after flipping the flip bits): WAIT 198,1 waits for a key.', example: 'WAIT 198, 1' },
    LOAD: { syntax: 'LOAD ["name"[, device[, 1]]]', summary: 'Loads a program from tape (device 1) or disk (8); with ,1 the file goes back where it was saved from.', example: 'LOAD "GAME", 8' },
    SAVE: { syntax: 'SAVE ["name"[, device]]', summary: 'Saves the program in memory to tape (device 1) or disk (8).', example: 'SAVE "MYPROG", 8' },
    VERIFY: { syntax: 'VERIFY ["name"[, device]]', summary: 'Compares a saved file with the program in memory, to check that the save worked.', example: 'VERIFY "MYPROG", 8' },
    DEF: { syntax: 'DEF FN name(var) = expression', summary: 'Defines a one-line numeric function, used afterwards as FN name(value).', example: 'DEF FN SQ(X) = X * X' },
    POKE: { syntax: 'POKE address, value', summary: 'Writes a value (0-255) into a memory address: POKE 53280,0 turns the border black.', example: 'POKE 53280, 0' },
    'PRINT#': { syntax: 'PRINT# file, items', summary: 'Writes to a file or device opened with OPEN, such as a printer or disk, instead of the screen.', example: 'PRINT#4, "HELLO"' },
    PRINT: { syntax: 'PRINT [items]', summary: 'Shows text and numbers: ; joins items, a comma moves to the next 10-column zone, and a final ; stays on the line.', example: 'PRINT "SCORE:"; S' },
    CONT: { syntax: 'CONT', summary: 'Carries on a program halted by STOP, END or RUN/STOP, as long as it has not been edited since.', example: 'CONT' },
    LIST: { syntax: 'LIST [first][-[last]]', summary: 'Shows the program, or just some of its lines.', example: 'LIST 100-200' },
    CLR: { syntax: 'CLR', summary: 'Erases all variables but keeps the program. It does not clear the screen: PRINT "{CLR}" does.', example: 'CLR' },
    CMD: { syntax: 'CMD file', summary: 'Sends what PRINT and LIST would show to a file opened with OPEN, such as a printer.', example: 'OPEN 4, 4: CMD 4: LIST' },
    SYS: { syntax: 'SYS address', summary: 'Runs machine code at an address until its RTS returns to BASIC: SYS 49152 starts code at $C000.', example: 'SYS 49152' },
    OPEN: { syntax: 'OPEN file, device[, secondary[, "name"]]', summary: 'Opens a channel to a device, such as the printer (4) or disk (8), for PRINT#, INPUT#, GET# and CMD.', example: 'OPEN 4, 4' },
    CLOSE: { syntax: 'CLOSE file', summary: 'Closes a file opened with OPEN, finishing any writing.', example: 'CLOSE 4' },
    GET: { syntax: 'GET var', summary: 'Reads one key without waiting: an empty string if none is pressed, so programs loop until one is.', example: '10 GET K$: IF K$ = "" THEN 10' },
    NEW: { syntax: 'NEW', summary: 'Erases the program and its variables; the screen stays as it is.', example: 'NEW' },
    'TAB(': { syntax: 'TAB(column)', summary: 'Inside PRINT, moves the cursor right to a column of the line.', example: 'PRINT TAB(10) "HI"' },
    TO: { syntax: 'FOR var = start TO end', summary: 'Sets the end value of a FOR loop. BASIC spots keywords even inside names, so a variable TOTAL reads as TO TAL.', example: 'FOR I = 1 TO 10' },
    FN: { syntax: 'FN name(value)', summary: 'Calls a function made with DEF FN.', example: 'PRINT FN SQ(4)' },
    'SPC(': { syntax: 'SPC(count)', summary: 'Inside PRINT, moves the cursor right a number of columns without erasing what it passes.', example: 'PRINT SPC(5) "HI"' },
    THEN: { syntax: 'IF condition THEN statements | line', summary: 'Follows the condition of an IF: statements to run, or a line number to go to.', example: 'IF K$ = "Y" THEN 100' },
    NOT: { syntax: 'NOT value', summary: 'Logical NOT: true (-1) becomes false (0) and back; on other numbers it flips every bit, so NOT 5 is -6.', example: 'IF NOT F THEN 200' },
    STEP: { syntax: 'FOR var = start TO end STEP size', summary: 'Sets how much NEXT adds to the loop variable each time, 1 if left out; it can be negative or a fraction.', example: 'FOR I = 10 TO 1 STEP -1' },
    '+': { syntax: 'a + b', summary: 'Adds two numbers, or joins two strings: "AB" + "C" is "ABC".', example: 'A$ = "HI " + N$' },
    '-': { syntax: 'a - b', summary: 'Subtracts, or makes a number negative.', example: 'X = X - 1' },
    '*': { syntax: 'a * b', summary: 'Multiplies two numbers.', example: 'A = W * H' },
    '/': { syntax: 'a / b', summary: 'Divides; the answer can have a fraction, so INT(A / B) gives a whole number.', example: 'M = INT(T / 60)' },
    '^': { syntax: 'a ^ b', summary: 'Raises a number to a power: 2^8 is 256. On a C64 keyboard it is the up-arrow key.', example: 'PRINT 2 ^ 8' },
    AND: { syntax: 'a AND b', summary: 'True if both conditions are; on numbers it keeps the bits set in both: PEEK(53280) AND 15.', example: 'IF X > 0 AND X < 40 THEN 100' },
    OR: { syntax: 'a OR b', summary: 'True if either condition is; on numbers it sets the bits that are set in either.', example: 'POKE 53265, PEEK(53265) OR 16' },
    '>': { syntax: 'a > b', summary: 'Greater than: true (-1) if the left side is bigger, false (0) if not; >= means greater or equal.', example: 'IF S > 100 THEN 500' },
    '=': { syntax: 'var = value', summary: 'Gives a variable a value (A = 5), or in a condition tests whether two values are equal.', example: 'IF A = 5 THEN 100' },
    '<': { syntax: 'a < b', summary: 'Less than: true (-1) if the left side is smaller, false (0) if not; <= means less or equal.', example: 'IF X < 0 THEN X = 0' },
    SGN: { syntax: 'SGN(number)', summary: 'Gives -1, 0 or 1 for a negative number, zero or a positive number.', example: 'D = SGN(X)' },
    INT: { syntax: 'INT(number)', summary: 'Rounds down to a whole number: INT(3.7) is 3, and INT(-3.7) is -4.', example: 'D = INT(RND(1) * 6) + 1' },
    ABS: { syntax: 'ABS(number)', summary: 'Gives a number without its sign: ABS(-5) is 5.', example: 'D = ABS(X - Y)' },
    USR: { syntax: 'USR(number)', summary: 'Calls machine code at the address stored in 785-786, handing it a number and getting one back.', example: 'X = USR(5)' },
    FRE: { syntax: 'FRE(0)', summary: 'Gives the memory BASIC has free; above 32767 it comes out negative, so add 65536.', example: 'PRINT FRE(0) + 65536' },
    POS: { syntax: 'POS(0)', summary: 'Gives the column the cursor is in, 0 at the left.', example: 'C = POS(0)' },
    SQR: { syntax: 'SQR(number)', summary: 'Square root: SQR(16) is 4.', example: 'D = SQR(X * X + Y * Y)' },
    RND: { syntax: 'RND(number)', summary: 'A random number from 0 up to just under 1: INT(RND(1) * 6) + 1 rolls a die. RND(-TI) reseeds it.', example: 'D = INT(RND(1) * 6) + 1' },
    LOG: { syntax: 'LOG(number)', summary: 'Natural logarithm (base e); LOG(X) / LOG(10) gives base 10.', example: 'PRINT LOG(100) / LOG(10)' },
    EXP: { syntax: 'EXP(number)', summary: 'Raises e (2.71828...) to a power, undoing LOG.', example: 'PRINT EXP(1)' },
    COS: { syntax: 'COS(angle)', summary: 'Cosine of an angle in radians: multiply degrees by π/180 first.', example: 'X = 160 + 80 * COS(A)' },
    SIN: { syntax: 'SIN(angle)', summary: 'Sine of an angle in radians: multiply degrees by π/180 first.', example: 'Y = 100 + 80 * SIN(A)' },
    TAN: { syntax: 'TAN(angle)', summary: 'Tangent of an angle in radians.', example: 'PRINT TAN(π / 4)' },
    ATN: { syntax: 'ATN(number)', summary: 'Arctangent: the angle in radians whose tangent is the number; 4 * ATN(1) is π.', example: 'PRINT 4 * ATN(1)' },
    PEEK: { syntax: 'PEEK(address)', summary: 'Reads a byte (0-255) from memory. PEEK(53280) gives 254 after start-up: its unused bits read as 1.', example: 'C = PEEK(53280) AND 15' },
    LEN: { syntax: 'LEN(string)', summary: 'Gives the number of characters in a string.', example: 'L = LEN(N$)' },
    'STR$': { syntax: 'STR$(number)', summary: 'Turns a number into a string, with a space in front of a positive number.', example: 'S$ = STR$(42)' },
    VAL: { syntax: 'VAL(string)', summary: 'Turns the number at the start of a string into a number: VAL("12AB") is 12, VAL("X") is 0.', example: 'N = VAL(A$)' },
    ASC: { syntax: 'ASC(string)', summary: 'Gives the PETSCII code of the first character: ASC("A") is 65.', example: 'C = ASC(K$)' },
    'CHR$': { syntax: 'CHR$(code)', summary: 'Gives the character with a PETSCII code: PRINT CHR$(147) clears the screen.', example: 'PRINT CHR$(147)' },
    'LEFT$': { syntax: 'LEFT$(string, count)', summary: 'The first characters of a string: LEFT$("HELLO", 2) is "HE".', example: 'A$ = LEFT$(N$, 3)' },
    'RIGHT$': { syntax: 'RIGHT$(string, count)', summary: 'The last characters of a string: RIGHT$("HELLO", 2) is "LO".', example: 'A$ = RIGHT$(N$, 3)' },
    'MID$': { syntax: 'MID$(string, start[, count])', summary: 'Characters from the middle of a string, counting from 1: MID$("HELLO", 2, 3) is "ELL".', example: 'C$ = MID$(N$, I, 1)' },
    GO: { syntax: 'GO TO line', summary: 'Lets GOTO be written as two words, GO TO.', example: 'GO TO 100' },

    // Shorthands and operators the editor shows as one word
    '?': { syntax: '? [items]', summary: 'Shorthand for PRINT: ?"HI" is stored, and listed, as PRINT "HI".', example: '? 2 + 2' },
    'π': { syntax: 'π', summary: 'The number pi, 3.14159265; on a C64 keyboard it is SHIFT and the up-arrow key.', example: 'A = π * R * R' },
    '<>': { syntax: 'a <> b', summary: 'Not equal: true (-1) if the two values differ, false (0) if they are the same.', example: 'IF K$ <> "" THEN 100' },
    '<=': { syntax: 'a <= b', summary: 'Less than or equal: true (-1) if the left side is not bigger, false (0) if it is.', example: 'IF X <= 0 THEN 200' },
    '>=': { syntax: 'a >= b', summary: 'Greater than or equal: true (-1) if the left side is not smaller, false (0) if it is.', example: 'IF S >= 100 THEN 500' },

    // Reserved variables
    TI: { syntax: 'TI', summary: 'The jiffy clock: sixtieths of a second since switch-on. Read-only; names starting TI, such as TIME, mean TI too.', example: 'T = TI' },
    'TI$': { syntax: 'TI$', summary: 'The jiffy clock as a time, "HHMMSS"; TI$ = "000000" sets it back to zero.', example: 'TI$ = "000000"' },
    ST: { syntax: 'ST', summary: 'Status of the last file or device operation: 0 if it went well, 64 at end of file. Names starting ST mean ST too.', example: 'IF ST = 64 THEN CLOSE 1' },
};

// ============================================================================
// CONTROL CODES
// ============================================================================

// Text colours: the names the editor accepts, the colour, the C64 keys that
// type it inside quotes, and its PETSCII code.
const TEXT_COLOURS = [
    [['BLK', 'BLACK'], 'black', 'CTRL+1', 144],
    [['WHT', 'WHITE'], 'white', 'CTRL+2', 5],
    [['RED'], 'red', 'CTRL+3', 28],
    [['CYN', 'CYAN'], 'cyan', 'CTRL+4', 159],
    [['PUR', 'PURPLE'], 'purple', 'CTRL+5', 156],
    [['GRN', 'GREEN'], 'green', 'CTRL+6', 30],
    [['BLU', 'BLUE'], 'blue', 'CTRL+7', 31],
    [['YEL', 'YELLOW'], 'yellow', 'CTRL+8', 158],
    [['ORNG', 'ORANGE'], 'orange', 'C=+1', 129],
    [['BRN', 'BROWN'], 'brown', 'C=+2', 149],
    [['LRED', 'LIGHT RED', 'PINK'], 'light red', 'C=+3', 150],
    [['GRY1', 'DARK GREY', 'DARK GRAY'], 'dark grey', 'C=+4', 151],
    [['GRY2', 'GREY', 'GRAY'], 'grey', 'C=+5', 152],
    [['LGRN', 'LIGHT GREEN'], 'light green', 'C=+6', 153],
    [['LBLU', 'LIGHT BLUE'], 'light blue', 'C=+7', 154],
    [['GRY3', 'LIGHT GREY', 'LIGHT GRAY'], 'light grey', 'C=+8', 155],
];

// The function keys: the key, how it is typed, and its PETSCII code.
const FUNCTION_KEYS = [
    ['F1', 'F1', 133], ['F3', 'F3', 134], ['F5', 'F5', 135], ['F7', 'F7', 136],
    ['F2', 'SHIFT+F1', 137], ['F4', 'SHIFT+F3', 138], ['F6', 'SHIFT+F5', 139], ['F8', 'SHIFT+F7', 140],
];

const CONTROL_GROUPS = [
    [['CLR', 'CLEAR', 'SHIFT CLR/HOME'], 'Clears the screen and puts the cursor in the top-left corner (CHR$(147)).'],
    [['HOME', 'CLR/HOME'], 'Puts the cursor in the top-left corner without clearing the screen (CHR$(19)).'],
    [['RVS ON', 'RVSON', 'RVS', 'REVERSE ON'], 'Reverse on: what follows prints inverted, until {RVS OFF} or a new line (CTRL+9, CHR$(18)).'],
    [['RVS OFF', 'RVSOFF', 'OFF', 'REVERSE OFF'], 'Reverse off: text prints normally again (CTRL+0, CHR$(146)).'],
    [['DOWN', 'CRSR DOWN'], 'Moves the cursor down one row (CHR$(17)).'],
    [['UP', 'CRSR UP'], 'Moves the cursor up one row (CHR$(145)).'],
    [['LEFT', 'CRSR LEFT'], 'Moves the cursor left one column (CHR$(157)).'],
    [['RIGHT', 'CRSR RIGHT'], 'Moves the cursor right one column (CHR$(29)).'],
    [['DEL'], 'Deletes the character to the left of the cursor, as the INST/DEL key does (CHR$(20)).'],
    [['INST', 'INS'], 'Opens a space at the cursor, pushing the rest of the line right (SHIFT+INST/DEL, CHR$(148)).'],
    ...TEXT_COLOURS.map(([names, colour, keys, code]) => [names, `Switches the text colour to ${colour} (${keys}, CHR$(${code})).`]),
    ...FUNCTION_KEYS.map(([name, keys, code]) => [[name], `What ${keys} types (CHR$(${code})): a program can GET it, but printing it does nothing.`]),
    [['SPACE'], 'A space (CHR$(32)).'],
    [['SHIFT SPACE'], 'A shifted space (CHR$(160)): it looks like a space but is a different character.'],
    [['PI'], 'The π character (CHR$(255)), typed with SHIFT and the up-arrow key.'],
    [['POUND'], 'The £ sign (CHR$(92)).'],
    [['LOWER'], 'Switches to the lower and upper case character set (CHR$(14)), as SHIFT+C= does.'],
    [['UPPER'], 'Switches back to the upper case and graphics character set (CHR$(142)).'],
];

//
// Keyed by every name the BASIC editor accepts between braces. The two
// lower-case keys describe the general forms instead; names are matched in
// upper case, so they can never clash with one.
//
export const CONTROL_CODE_HELP = {
    number: '{147}: a character given by its PETSCII number (0-255); {147} clears the screen just as {CLR} does.',
    repeat: '{3 DOWN} or {DOWN*3}: one code typed several times (up to 80), here three moves down.',
    ...Object.fromEntries(CONTROL_GROUPS.flatMap(([names, help]) => names.map(name => [name, help]))),
};

// The help for each code, so that {147} explains itself as {CLR} would.
const CONTROL_HELP_BY_CODE = new Map();
for (const [name, help] of Object.entries(CONTROL_CODE_HELP)) {
    const code = parseControlCode(name)?.[0];
    if (code !== undefined && !CONTROL_HELP_BY_CODE.has(code)) CONTROL_HELP_BY_CODE.set(code, help);
}

//
// One line about a code from a BASIC string: {CLR}, {3 DOWN}, {DOWN*3} or
// {147}, with or without its braces.
// @param {string} text
// @returns {string|null} null when the editor would leave it as plain text
//
export function explainControlCode(text) {
    const body = text.trim().replace(/^\{([^{}]*)\}$/, '$1');
    const codes = parseControlCode(body);
    if (!codes) return null;
    const help = CONTROL_HELP_BY_CODE.get(codes[0])
        ?? `The character with PETSCII code ${codes[0]} (CHR$(${codes[0]})).`;
    return codes.length > 1 ? `${help} Typed ${codes.length} times.` : help;
}

// ============================================================================
// MEMORY ADDRESSES
// ============================================================================

//
// The address a number in a listing names: $D020 and $d020 in hex, 53280 in
// decimal, $FB in zero page. Anything else, including an immediate #$05,
// which is a value rather than an address, gives null.
// @param {string} text
// @returns {number|null}
//
export function parseAddress(text) {
    const value = String(text ?? '').trim();
    let address = null;
    if (/^\$[0-9a-f]{1,4}$/i.test(value)) {
        address = parseInt(value.slice(1), 16);
    } else if (/^\d{1,5}$/.test(value)) {
        address = Number(value);
    }
    return address !== null && address <= 0xFFFF ? address : null;
}

//
// A lookup over the rows of address-help.json, [start, end, label, summary].
// lookup(address) gives the narrowest documented range that contains the
// address - a register before its chip, a chip before its memory region -
// as { start, end, label, summary }, or null.
// @param {Array} rows
// @returns {{lookup: function(number): ?Object}}
//
export function createAddressLookup(rows) {
    const entries = rows
        .map(([start, end, label, summary]) => Object.freeze({ start, end, label, summary }))
        .sort((a, b) => a.start - b.start || a.end - b.end);
    return {
        lookup(address) {
            if (!Number.isInteger(address) || address < 0 || address > 0xFFFF) return null;
            let best = null;
            for (const entry of entries) {
                if (entry.start > address) break;
                // On equal widths the later start, nearer the address, wins.
                if (entry.end >= address && (!best || entry.end - entry.start <= best.end - best.start)) {
                    best = entry;
                }
            }
            return best;
        }
    };
}

//
// Fetch the address index and build its lookup; see createAddressLookup().
// @param {string|URL} url - Where the page serves lab/address-help.json
// @returns {Promise<{lookup: function(number): ?Object}>}
//
export async function loadAddressHelp(url) {
    const response = await fetch(url);
    if (!response.ok) {
        throw new Error(`Could not load the address help: HTTP ${response.status}`);
    }
    return createAddressLookup(await response.json());
}
