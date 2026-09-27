//
// @fileoverview ASSEMBLY and GAMES modes: a 6502 editor, its debugger and
// the monitor under the screen
// @module lab/asm-mode
//
// One controller serves both modes; GAMES is ASSEMBLY with options (its own
// library and draft, a fresh C64 for every run, sound on, the keyboard handed
// to the screen). Both modes share the one monitor (registers and memory
// under the screen); only the active mode draws it.
//
// Running a program mimics SYS: the CPU enters it from BASIC, and a final
// RTS returns to READY through a trap in free RAM (see RETURN_TRAP), which is
// how a full-speed run is seen to end. A game, a loaded program or a
// cartridge may own the machine (emulator.takenOver); that machine is reset
// before a program is entered into it.
//

import { CodeEditor } from '../emulator/editor.js';
import { Assembler, disassembleInstruction } from '../emulator/assembler.js';
import { C64Debugger, DebuggerState, isTopLevelRTS } from '../emulator/debugger.js';
import { FLAG_N, FLAG_V, FLAG_B, FLAG_D, FLAG_I, FLAG_Z, FLAG_C } from '../emulator/mos6510.js';
import { ChipModel } from '../emulator/sid.js';
import { attachProgramFiles } from './program-files.js';

// BASIC warm start address - where we return after user code finishes
const BASIC_WARM_START = 0xA474;

// The program returns through a three-instruction trap in free RAM that BASIC
// and the KERNAL leave alone: it counts the return, then continues to BASIC.
// The count tells a full-speed run that the program has finished, which the
// page could not otherwise see. $02A7-$02FF is also a favourite home for
// small programs, so a program assembled over the traps goes without them.
const RETURN_COUNTER = 0x02A7;
const RETURN_TRAP = 0x02A8;
const RETURN_TRAP_CODE = [
    0xEE, RETURN_COUNTER & 0xFF, RETURN_COUNTER >> 8,     // INC RETURN_COUNTER
    0x4C, BASIC_WARM_START & 0xFF, BASIC_WARM_START >> 8  // JMP BASIC_WARM_START
];

// BRK goes through the vector at $0316 to the KERNAL's warm start at $FE66,
// which restores that vector itself. Pointing it at a counting trap first
// lets the page see a program that ends with BRK instead of RTS.
const BRK_VECTOR = 0x0316;
const KERNAL_BRK_HANDLER = 0xFE66;
const BRK_COUNTER = 0x02AE;
const BRK_TRAP = 0x02AF;
const BRK_TRAP_CODE = [
    0xEE, BRK_COUNTER & 0xFF, BRK_COUNTER >> 8,             // INC BRK_COUNTER
    0x4C, KERNAL_BRK_HANDLER & 0xFF, KERNAL_BRK_HANDLER >> 8 // JMP $FE66
];
const BRK_MESSAGE = 'Your program stopped at a BRK instruction. The KERNAL warm-started BASIC, which clears the screen.';

const TRAPS_FIRST = RETURN_COUNTER;
const TRAPS_LAST = BRK_TRAP + BRK_TRAP_CODE.length - 1;

// Instructions that write to memory.
const STORES = new Set(['STA', 'STX', 'STY', 'INC', 'DEC', 'ASL', 'LSR', 'ROL', 'ROR']);

//
// True if the program could overwrite the traps: its bytes cover them, or an
// absolute store, indexed or not, can reach them. Stores through a pointer
// cannot be checked before the program runs.
//
export function reachesTraps(result) {
    const inTraps = (first, last) => last >= TRAPS_FIRST && first <= TRAPS_LAST;
    let previousLine = null;
    for (let i = 0; i < result.sourceMap.length; i++) {
        const { address, lineNum } = result.sourceMap[i];
        if (inTraps(address, address)) return true;
        // Each source line emits one instruction, or data, from its first byte.
        if (lineNum === previousLine) continue;
        previousLine = lineNum;
        const instruction = disassembleInstruction(result.bytes.subarray(i, i + 3), 0);
        if (!STORES.has(instruction.mnemonic) || instruction.size !== 3) continue;
        const target = instruction.bytes[1] | (instruction.bytes[2] << 8);
        const reach = instruction.mode === 'absolute' ? 0 : 0xFF;
        if (inTraps(target, target + reach)) return true;
    }
    return false;
}

const hexWord = value => value.toString(16).toUpperCase().padStart(4, '0');
const hex = (value, digits) => '$' + value.toString(16).toUpperCase().padStart(digits, '0');

//
// Bind the 6510 register, flag and disassembly elements in `monitorRoot` once,
// and return a redraw function. Shared by ASSEMBLY/GAMES and the idle CPU
// monitor when the visitor opens 6510 & Memory from BASIC or LOAD.
//
export function createCpuDisplay(machine, monitorRoot) {
    const find = selector => monitorRoot.querySelector(selector);
    const registerElements = name => ({
        hex: find(`#reg${name}`),
        dec: find(`#reg${name}-dec`),
        bin: find(`#reg${name}-bin`)
    });
    const regEls = {
        PC: find('#regPC'),
        A: registerElements('A'),
        X: registerElements('X'),
        Y: registerElements('Y'),
        SP: find('#regSP'),
        depth: find('#regSP-depth')
    };
    const flagEls = [
        [find('#flagN'), FLAG_N], [find('#flagV'), FLAG_V], [find('#flagB'), FLAG_B],
        [find('#flagD'), FLAG_D], [find('#flagI'), FLAG_I], [find('#flagZ'), FLAG_Z],
        [find('#flagC'), FLAG_C]
    ];
    const sourceLineEl = find('#sourceLine');
    const cycleCountEl = find('#cycleCount');
    const lastStepEl = find('#lastStep');
    // Banking-aware but side-effect-free view, so redrawing the disassembly cannot
    // clear collision latches or CIA interrupt flags out from under the program.
    const machineView = { read: addr => machine.peek(addr) };

    const showRegister = (elements, value) => {
        elements.hex.textContent = hex(value, 2);
        if (elements.dec) elements.dec.textContent = String(value);
        if (elements.bin) elements.bin.textContent = '%' + value.toString(2).padStart(8, '0');
    };

    return function render({ statusMessage = '', cycles = null, lastStepCycles = null } = {}) {
        const cpu = machine.cpu;
        regEls.PC.textContent = hex(cpu.PC, 4);
        showRegister(regEls.A, cpu.A);
        showRegister(regEls.X, cpu.X);
        showRegister(regEls.Y, cpu.Y);
        regEls.SP.textContent = hex(cpu.SP, 2);
        if (regEls.depth) {
            const used = 0xFF - cpu.SP;
            regEls.depth.textContent = `${used} byte${used === 1 ? '' : 's'} used`;
        }
        for (const [el, mask] of flagEls) {
            el.classList.toggle('set', !!(cpu.P & mask));
        }
        const instr = disassembleInstruction(machineView, cpu.PC);
        const bytes = instr.bytes.map(b => b.toString(16).toUpperCase().padStart(2, '0')).join(' ');
        sourceLineEl.textContent = statusMessage
            || `${hex(cpu.PC, 4)}: ${bytes.padEnd(9)} ${instr.text}`;
        if (cycles !== null) {
            cycleCountEl.textContent = cycles.toLocaleString();
            lastStepEl.textContent = lastStepCycles === null ? ''
                : `last step: ${lastStepCycles} cycle${lastStepCycles === 1 ? '' : 's'}`;
        }
    };
}

//
// @param {Object} options
// @param {C64Emulator} options.emulator
// @param {ExampleLibrary} options.examples - This mode's library, index loaded
// @param {HTMLElement} options.status - The status line under the screen
// @param {{value: string}} options.picker - The program picker: a <select>,
//   or anything with a value (the GAMES mode's tiles)
// @param {HTMLElement} options.caption
// @param {HTMLElement} options.editorHost
// @param {HTMLElement} options.monitorRoot - Holds the register display
// @param {MemoryViewer} options.memoryViewer - Shared by both modes
// @param {string} [options.name] - 'asm' or 'games'
// @param {boolean} [options.resetOnRun] - Every run starts on a fresh C64
// @param {boolean} [options.focusScreenOnRun] - Hand the keyboard to the screen
// @param {{turnOnForRun: Function}} [options.sound] - Called on the way from a click
//
export function createAsmMode({
    emulator, examples, status, picker, caption, editorHost, monitorRoot, memoryViewer,
    name = 'asm',
    defaultSample = 'hello',
    draftKey = 'turbo8bit.asm.draft',
    resetOnRun = false,
    focusScreenOnRun = false,
    sound = { turnOnForRun() {} },
    files = {},
    explain = null,
    describe = example => example?.description ?? '',
    showScreen = () => {},
    focusScreen = () => {},
    onOpenMonitor = () => {},
    ask = message => confirm(message),
    createEditor = (host, options) => new CodeEditor(host, options),
    attachFiles = attachProgramFiles,
    requestFrame = callback => requestAnimationFrame(callback),
    cancelFrame = id => cancelAnimationFrame(id)
}) {
    const say = message => { status.textContent = message; };
    const assembler = new Assembler();
    const debugger_ = new C64Debugger(emulator.machine);

    // Maps assembled addresses back to editor lines, for the debug highlight
    let currentSourceMap = null;
    // Labels of the last successful assembly, for the memory viewer
    let currentSymbols = {};
    let currentStart = 0xC000;
    let currentExampleKey = null;
    let currentExampleSource = null;

    // Live checking is debounced in the editor so editing large programs like
    // rat72.asm (12k lines) never blocks keystrokes on a full re-assembly.
    const liveAssembler = new Assembler();
    const liveCheck = source => liveAssembler.assemble(source).errors
        .map(error => ({ line: error.lineNum, message: error.message, type: 'error' }));

    const editor = createEditor(editorHost, {
        language: 'asm',
        validator: liveCheck,
        validationDelay: 250,
        onRun: () => assembleAndRun(),
        onStep: () => debuggerStep(),
        onStop: () => debuggerStop(),
        onEscape: focusScreen,
        explain
    });

    const programFiles = attachFiles(editor, {
        draftKey,
        extension: 'asm',
        fileName: () => examples.get(currentExampleKey)?.file?.replace(/\.asm$/, '') ?? 'program',
        // A .prg is the load address followed by the code: LOAD"NAME",8,1 then SYS.
        buildPrg: () => {
            const result = assembleEditor();
            if (!result) return null;
            return new Uint8Array([result.startAddress & 0xFF, result.startAddress >> 8, ...result.bytes]);
        },
        say,
        isPristine: text => currentExampleKey !== null && text === currentExampleSource,
        mayReplace: mayReplaceEditor,
        onOpen: () => {
            showOwnProgram();
            clearDebugState();
            currentSourceMap = null;
        },
        ...files
    });

    // ------------------------------------------------------------------
    // Programs
    // ------------------------------------------------------------------

    function showCaption() {
        caption.textContent = currentExampleKey === null
            ? 'Your own program. Run assembles it and starts it as SYS would; Step follows it.'
            : describe(examples.get(currentExampleKey));
    }

    function showOwnProgram() {
        currentExampleKey = null;
        picker.value = '';
        showCaption();
    }

    // Ask before a program replaces code the visitor has written or changed.
    function mayReplaceEditor() {
        const text = editor.getValue();
        if (!text.trim() || (currentExampleKey !== null && text === currentExampleSource)) return true;
        return ask('Replace the code in the editor? ' +
            'To keep your code, choose Cancel and save it from the File menu first.');
    }

    async function init(sample = null) {
        if (sample && examples.get(sample)) {
            programFiles.keepDraft();
            picker.value = sample;
            await loadSelectedSample({ confirmed: true });
            return;
        }
        try {
            const restored = await programFiles.restore();
            if (editor.getValue()) {
                showOwnProgram();
                if (restored) say(restored);
                return;
            }
            picker.value = examples.get(defaultSample) ? defaultSample : examples.all()[0]?.id ?? '';
            await loadSelectedSample();
        } catch (error) {
            console.error(error);
            say('Could not load the programs. You can still write your own code.');
        }
    }

    async function loadSelectedSample({ confirmed = false } = {}) {
        const id = picker.value;
        if (!confirmed && !mayReplaceEditor()) {
            picker.value = currentExampleKey ?? '';
            return;
        }
        const previousSource = editor.getValue();
        try {
            const selection = await examples.select(id);
            if (!selection) return;
            if (editor.getValue() !== previousSource) {
                picker.value = currentExampleKey ?? '';
                say('Loading the program was cancelled because you edited the code. Your code has been kept.');
                return;
            }
            currentExampleKey = id;
            editor.setValue(selection.source);
            currentExampleSource = editor.getValue();
            showCaption();
            clearDebugState();
            currentSourceMap = null;
            say('');
        } catch (error) {
            console.error('Failed to load sample:', error);
            picker.value = currentExampleKey ?? '';
            say('Could not load the program. Your code has been kept.');
        }
    }

    // A Play button: load the program unless it is already in the editor
    // (edited or not), then run it. A link that plays a game as the page
    // opens leaves the sound off: browsers start it only from a click.
    async function runSample(id, { withSound = true } = {}) {
        if (withSound) sound.turnOnForRun();
        if (currentExampleKey !== id) {
            if (!mayReplaceEditor()) return;
            picker.value = id;
            await loadSelectedSample({ confirmed: true });
            if (currentExampleKey !== id) return;
        }
        showScreen();
        return assembleAndRun({ withSound });
    }

    // A program named in the address, once the mode is open.
    async function open(id) {
        if (!examples.get(id)) return;
        picker.value = id;
        await loadSelectedSample();
    }

    // ------------------------------------------------------------------
    // Assembling and entering a program
    // ------------------------------------------------------------------

    let isDebugMode = false;
    let initialSP = 0;  // Stack pointer when we started stepping (to detect RTS completion)
    let executionRequest = 0;
    let cycleBase = 0;  // cpu.cycles when the program started
    let lastStepCycles = null;
    // Non-empty when execution ended abnormally; shown instead of the disassembly.
    let statusMessage = '';
    let returnCount = 0;
    let brkCount = 0;
    // Whether the current program runs with the traps, and so where its final
    // RTS goes.
    let trapsInstalled = false;
    let returnTarget = RETURN_TRAP;

    //
    // Assemble the editor contents, reporting errors in the editor.
    // @returns {Object|null} The assembler result, or null if it did not assemble
    //
    function assembleEditor() {
        const result = assembler.assemble(editor.getValue());
        if (!result.success) {
            editor.showErrors(result.errors.map(e => ({ line: e.lineNum, message: e.message })));
            const count = result.errors.length;
            say(`Fix ${count === 1 ? 'the error' : `the ${count} errors`} marked in the editor, then try again.`);
            return null;
        }
        if (result.bytes.length === 0) {
            say('There is no code to run yet: write an instruction such as LDA #1.');
            return null;
        }
        currentSourceMap = result.sourceMap;
        currentSymbols = result.symbols;
        currentStart = result.startAddress;
        const end = result.startAddress + result.bytes.length - 1;
        editor.showInfo(`Assembled ${result.bytes.length} byte${result.bytes.length === 1 ? '' : 's'} ` +
            `at $${hexWord(result.startAddress)}-$${hexWord(end)}. From BASIC, SYS ${result.startAddress} runs it.`);
        return result;
    }

    //
    // SYS starts a program with I and D clear (it loads them from $030F, which is
    // normally zero), but a frame can end inside the KERNAL's interrupt handler.
    // Let a handler in ROM finish first: entering from inside it would leave its
    // registers on the stack and start the program with interrupts disabled, so
    // the keyboard scan and clock would stop for the whole run.
    //
    function settleCpuForSys() {
        const cpu = emulator.machine.cpu;
        const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
        for (let budget = 20000; (cpu.P & FLAG_I) && inRom(cpu.PC) && !cpu.halted && budget > 0; budget--) {
            cpu.step();
        }
        cpu.P &= ~(FLAG_I | FLAG_D);
    }

    //
    // Load assembled code and set the CPU up as if BASIC had JSR'd into it, so a
    // final RTS hands control back to the READY prompt (through the return trap
    // when the program leaves room for it).
    //
    function loadAndEnter(result) {
        const machine = emulator.machine;
        trapsInstalled = !reachesTraps(result);
        if (trapsInstalled) {
            machine.loadCode(RETURN_TRAP_CODE, RETURN_TRAP);
            machine.loadCode(BRK_TRAP_CODE, BRK_TRAP);
            machine.loadCode([BRK_TRAP & 0xFF, BRK_TRAP >> 8], BRK_VECTOR);
        } else if ((machine.ram[BRK_VECTOR] | (machine.ram[BRK_VECTOR + 1] << 8)) === BRK_TRAP) {
            // An earlier run's trap is about to be overwritten by this program.
            machine.loadCode([KERNAL_BRK_HANDLER & 0xFF, KERNAL_BRK_HANDLER >> 8], BRK_VECTOR);
        }
        machine.loadCode(result.bytes, result.startAddress);
        returnCount = machine.ram[RETURN_COUNTER];
        brkCount = machine.ram[BRK_COUNTER];
        returnTarget = trapsInstalled ? RETURN_TRAP : BASIC_WARM_START;

        const cpu = machine.cpu;
        const returnAddr = returnTarget - 1;  // RTS pops and adds 1
        const push = (byte) => {
            machine.ram[0x100 + cpu.SP] = byte;
            cpu.SP = (cpu.SP - 1) & 0xff;
        };
        push((returnAddr >> 8) & 0xff);
        push(returnAddr & 0xff);

        cpu.PC = result.startAddress;
        cycleBase = cpu.cycles;
        lastStepCycles = null;
        statusMessage = '';
    }

    async function enterProgram(result, stepping, { withSound = true } = {}) {
        if (withSound) sound.turnOnForRun();
        if (resetOnRun || emulator.takenOver || emulator.machine.cartridge) {
            // Games take over the machine (interrupt vectors, banking, chip
            // registers), so each run gets a fresh C64; so does a machine a
            // game or loaded program already owns. The reset clears the
            // debug state, so it comes before this run takes its request.
            emulator.resetToBasic({ fast: true }).catch(() => {});
            currentSourceMap = result.sourceMap;
        }
        const request = ++executionRequest;
        const generation = emulator.bootGeneration;
        try {
            if (!emulator.basicReady) say('Starting the C64. Waiting for BASIC READY...');
            await emulator.whenBasicReady();
            if (request !== executionRequest || generation !== emulator.bootGeneration) return;

            // The SID the program was written for: its library entry's "sid", else the 6581.
            const model = examples.get(currentExampleKey)?.sid === '8580' ? ChipModel.MOS8580 : ChipModel.MOS6581;
            if (emulator.machine.sid.getChipModel() !== model) emulator.machine.sid.setChipModel(model);

            // Settle first: finishing an interrupt handler moves the stack.
            settleCpuForSys();
            initialSP = emulator.machine.cpu.SP;
            loadAndEnter(result);
            // A game owns the machine from here: anything else that wants
            // BASIC resets it first.
            if (resetOnRun) emulator.takenOver = true;
            // The code stays registered while it runs, so Pause then Step
            // continues from wherever the program has got to. Without the traps
            // the page cannot see a full-speed run end, so it does not track
            // one: Step then starts the program afresh.
            debugger_.codeStart = result.startAddress;
            debugger_.codeEnd = result.startAddress + result.bytes.length;
            debugger_.codeBytes = stepping || trapsInstalled ? result.bytes : null;
            isDebugMode = stepping;
            editor.clearHighlight();
            if (stepping) {
                emulator.pause();
                debugger_.state = DebuggerState.PAUSED;
                emulator.renderLive?.();
                // Stepping is for watching the registers.
                monitorRoot.open = true;
                onOpenMonitor();
            } else {
                debugger_.state = DebuggerState.RUNNING;
                emulator.resume();
                // A program played with the joystick needs the keys at the screen.
                if (focusScreenOnRun) focusScreen();
            }
            say('');
            updateButtonHighlight(stepping ? 'step' : 'run');
            memoryViewer.setAddress(result.startAddress);
        } catch (error) {
            if (request !== executionRequest || generation !== emulator.bootGeneration) return;
            console.error('Could not start assembly program:', error);
            say(error.message);
        }
    }

    function assembleAndRun({ withSound = true } = {}) {
        const result = assembleEditor();
        if (result) return enterProgram(result, false, { withSound });
    }

    // ------------------------------------------------------------------
    // Stepping
    // ------------------------------------------------------------------

    //
    // Only an actual top-level RTS may finish stepping, not a TXS or interrupt.
    // @returns {boolean} True if execution has finished
    //
    function stepAndCheckReturn() {
        const machine = emulator.machine;
        const cpu = machine.cpu;
        const opcode = machine.peek(cpu.PC);
        const spBefore = cpu.SP;
        if (typeof machine.step === 'function') machine.step();
        else cpu.step();
        if (cpu.halted) {
            statusMessage = '*crash*';
            debugger_.state = DebuggerState.HALTED;
            updateButtonHighlight(null);
            emulator.renderLive?.();
            return true;
        }
        if (isTopLevelRTS(opcode, spBefore, cpu.SP, (initialSP - 2) & 0xff)
            && cpu.PC === returnTarget) {
            clearDebugState();
            say('Your program returned to BASIC with RTS.');
            emulator.resume();
            return true;
        }
        if (trapsInstalled && cpu.PC === BRK_TRAP) {
            clearDebugState();
            say(BRK_MESSAGE);
            emulator.resume();
            return true;
        }
        return false;
    }

    function debuggerStep() {
        const cpu = emulator.machine.cpu;

        if (cpu.halted) {
            statusMessage = '*crash*';
            updateButtonHighlight(null);
            return;
        }

        // Step carries on from where a paused program is; otherwise, including
        // while a program runs at full speed, it starts the program afresh.
        if (!debugger_.codeBytes || !isDebugMode) {
            const result = assembleEditor();
            if (!result) return;
            return enterProgram(result, true);
        }

        debugger_.state = DebuggerState.PAUSED;
        emulator.pause();
        const cyclesBefore = cpu.cycles;
        const opcode = emulator.machine.peek(cpu.PC);
        const isJsr = opcode === 0x20;
        const target = emulator.machine.peek(cpu.PC + 1) | (emulator.machine.peek(cpu.PC + 2) << 8);
        // BRK, like a JSR into the ROMs, runs KERNAL code: go through it at once.
        const stepsInto = opcode !== 0x00 && (!isJsr
            || (target >= debugger_.codeStart && target < debugger_.codeEnd));

        if (stepsInto) {
            if (stepAndCheckReturn()) return;
        } else {
            // Step over: run the KERNAL/BASIC routine until the stack unwinds.
            const preJsrSP = cpu.SP;
            let budget = 1000000;
            do {
                if (stepAndCheckReturn()) return;
            } while (cpu.SP !== preJsrSP && --budget > 0);

            if (budget <= 0) {
                statusMessage = '*timeout in subroutine*';
                updateButtonHighlight(null);
                return;
            }
        }

        lastStepCycles = cpu.cycles - cyclesBefore;
        updateButtonHighlight('step');
        emulator.renderLive?.();
        memoryViewer.refresh();
    }

    function clearDebugState() {
        executionRequest++;
        isDebugMode = false;
        debugger_.codeBytes = null;
        debugger_.state = DebuggerState.STOPPED;
        initialSP = 0;
        statusMessage = '';
        shownLine = undefined;
        lastStepCycles = null;

        editor.clearHighlight();
        updateButtonHighlight(null);
    }

    emulator.onMachineReset(() => {
        clearDebugState();
        currentSourceMap = null;
    });

    // The screen toolbar can pause and resume too. Pausing a running program
    // turns it into stepping; resuming a stepped one lets it run on.
    emulator.onStateChange(() => {
        if (!debugger_.codeBytes) return;
        if (emulator.paused && !isDebugMode) {
            isDebugMode = true;
            debugger_.state = DebuggerState.PAUSED;
            updateButtonHighlight('step');
            if (active) memoryViewer.refresh();
        } else if (!emulator.paused && isDebugMode) {
            isDebugMode = false;
            debugger_.state = DebuggerState.RUNNING;
            editor.clearHighlight();
            shownLine = undefined;
            updateButtonHighlight('run');
        }
    });

    async function debuggerStop() {
        say('Returning to BASIC...');
        // Arbitrary assembly can halt the CPU, bank out ROM, or replace IRQ vectors.
        // A cold reset is the reliable abort path; the editor source is preserved.
        const ready = emulator.resetToBasic({ fast: true });
        const generation = emulator.bootGeneration;
        try {
            await ready;
            if (generation === emulator.bootGeneration) say('');
        } catch (error) {
            if (generation !== emulator.bootGeneration) return;
            console.error('Could not return to BASIC:', error);
            say(error.message);
        }
    }

    // ------------------------------------------------------------------
    // The monitor
    // ------------------------------------------------------------------

    const renderRegisters = createCpuDisplay(emulator.machine, monitorRoot);

    // Editor line currently marked as "executing", so the highlight (which also
    // scrolls) is only reapplied when it actually moves.
    let shownLine;
    let framesSinceMemoryRefresh = 0;
    let active = false;
    let monitorVisible = true;
    let loopId = null;

    //
    // Highlight Run or Step button to show current mode
    // @param {string|null} mode - 'run', 'step', or null to clear
    //
    function updateButtonHighlight(mode) {
        editorHost.querySelector?.('.run-btn')?.classList.toggle('active', mode === 'run');
        editorHost.querySelector?.('.step-btn')?.classList.toggle('active', mode === 'step');
    }

    function getSourceLineForPC(pc) {
        if (!currentSourceMap) return null;
        const entry = currentSourceMap.find(e => e.address === pc);
        return entry ? entry.lineNum : null;
    }

    //
    // A full-speed run cannot be watched instruction by instruction, but the
    // traps count each time the program comes back to BASIC. Checked every
    // frame, whichever mode is showing.
    //
    function noticeProgramEnd() {
        if (!debugger_.codeBytes || isDebugMode || !trapsInstalled) return;
        if (emulator.machine.ram[RETURN_COUNTER] !== returnCount) {
            clearDebugState();
            say('Your program returned to BASIC with RTS.');
        } else if (emulator.machine.ram[BRK_COUNTER] !== brkCount) {
            clearDebugState();
            say(BRK_MESSAGE);
        }
    }
    emulator.onFrame(noticeProgramEnd);

    //
    // Mirror the live CPU into the register panel, the disassembly line and (while
    // stepping) the editor's highlighted line. This is the single place the
    // debugger UI is drawn from; everything else just changes the machine.
    //
    function renderCpuState() {
        noticeProgramEnd();
        const cpu = emulator.machine.cpu;
        renderRegisters({
            statusMessage,
            cycles: debugger_.codeBytes ? cpu.cycles - cycleBase : null,
            lastStepCycles
        });

        // Only follow the PC in the editor while stepping; doing it during a
        // full-speed run would scroll the source out from under the user.
        if (isDebugMode) {
            const lineNum = getSourceLineForPC(cpu.PC);
            if (lineNum !== shownLine) {
                shownLine = lineNum;
                if (lineNum !== null) {
                    editor.highlightLine(lineNum);
                } else {
                    editor.clearHighlight();
                }
            }
        } else {
            shownLine = undefined;
        }
    }

    function syncLoop() {
        if (active && monitorVisible) {
            if (loopId === null) {
                memoryViewer.refresh();
                loopId = requestFrame(debugLoop);
            }
        } else if (loopId !== null) {
            cancelFrame(loopId);
            loopId = null;
        }
    }

    //
    // Redraw the monitor while this mode shows. requestAnimationFrame stops
    // on its own in a background tab, unlike a timer.
    //
    function debugLoop() {
        loopId = null;
        if (!active || !monitorVisible) return;
        renderCpuState();
        // While the program runs, refresh memory a few times a second; when
        // stepping, each step refreshes it so the change highlight means "this step".
        if (!emulator.paused && ++framesSinceMemoryRefresh >= 6) {
            framesSinceMemoryRefresh = 0;
            memoryViewer.refresh();
        }
        loopId = requestFrame(debugLoop);
    }

    // The GAMES mode's tiles run a game themselves; a <select> loads one.
    picker.addEventListener?.('change', () => loadSelectedSample());

    return {
        name,
        editor,
        init,
        open,
        openShared: () => programFiles.openShared(),
        loadSelectedSample,
        runSample,
        assembleAndRun,
        debuggerStep,
        debuggerStop,
        renderCpuState,
        // A reset from elsewhere on the page cancels a run waiting for BASIC.
        cancel() { executionRequest++; },
        // The memory viewer's labels and Program button follow the active mode.
        symbol: name => currentSymbols[name],
        get programStart() { return currentStart; },
        setMonitorVisible(visible) {
            monitorVisible = visible;
            syncLoop();
        },
        activate() {
            active = true;
            updateButtonHighlight(debugger_.codeBytes ? (isDebugMode ? 'step' : 'run') : null);
            syncLoop();
        },
        deactivate() {
            active = false;
            syncLoop();
        },
        get currentExampleKey() { return currentExampleKey; },
        get state() {
            return { isDebugMode, trapsInstalled, currentSourceMap, debugger: debugger_ };
        }
    };
}
