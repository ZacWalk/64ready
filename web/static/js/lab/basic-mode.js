//
// @fileoverview BASIC mode: the BASIC editor, its programs and the live
// "Inside the program" view
// @module lab/basic-mode
//
// The editor's Run loads a numbered listing on a freshly reset C64, as LOAD
// then RUN would, so a listing always starts from the same machine. A
// direct-mode listing (no line numbers) is typed into the running C64 and
// keeps what it holds, unless a game, a loaded program or a cartridge has
// taken the machine over (emulator.takenOver): BASIC is not listening then,
// so the C64 is reset first. The RUN and LIST buttons type into whatever is
// running, as the visitor would.
//

import { CodeEditor } from '../emulator/editor.js';
import { detokenize, expandControlCodes } from '../emulator/basic-tokenizer.js';
import { attachProgramFiles } from './program-files.js';
import { attachProgramView } from './program-view.js';

//
// @param {Object} options
// @param {C64Emulator} options.emulator
// @param {ExampleLibrary} options.examples - The BASIC library, index loaded
// @param {HTMLElement} options.status - The status line under the screen
// @param {HTMLSelectElement} options.select - The program picker
// @param {HTMLElement} options.caption - What the chosen program is about
// @param {HTMLElement} options.editorHost - Where the editor is built
// @param {HTMLDetailsElement} options.programViewRoot
// @param {string} [options.defaultSample] - Shown on a first visit
// @param {Object} [options.files] - Share-link options for attachProgramFiles
// @param {Function} [options.explain] - The editor's explain line (code-explain.js)
// @param {Function} [options.showScreen] - Bring the C64 screen into view
// @param {Function} [options.focusScreen] - Give the keyboard to the C64
// @param {Function} [options.ask] - confirm()
//
export function createBasicMode({
    emulator, examples, status, select, caption, editorHost, programViewRoot,
    programView: sharedProgramView = null,
    defaultSample = 'helloWorld',
    files = {},
    explain = null,
    showScreen = () => {},
    focusScreen = () => {},
    ask = message => confirm(message),
    createEditor = (host, options) => new CodeEditor(host, options),
    attachFiles = attachProgramFiles,
    attachView = attachProgramView
}) {
    const say = message => { status.textContent = message; };
    let currentExampleKey = null;
    let currentExampleSource = null;
    let actionId = 0;

    const editor = createEditor(editorHost, {
        language: 'basic',
        onLoad: result => loadBasicProgram(result),
        onEscape: focusScreen,
        explain
    });
    const programView = sharedProgramView ?? attachView(emulator, editor, programViewRoot);
    if (sharedProgramView) sharedProgramView.setEditor(editor);

    //
    // Tokenize the editor for saving as a .prg, reporting errors in the editor.
    // @returns {Uint8Array|null}
    //
    function buildPrg() {
        const result = editor.tokenize();
        const errors = result.errors.filter(e => e.type === 'error');
        if (errors.length > 0) {
            editor.showErrors(errors);
            say('Fix the errors marked in the editor first.');
            return null;
        }
        if (result.bytes.length <= 4) {
            say('There is no numbered program to save yet.');
            return null;
        }
        return result.bytes;
    }

    const programFiles = attachFiles(editor, {
        draftKey: 'turbo8bit.basic.draft',
        extension: 'bas',
        fileName: () => examples.get(currentExampleKey)?.file?.replace(/\.bas$/, '') ?? 'program',
        buildPrg,
        openPrg: detokenize,
        say,
        isPristine: text => currentExampleKey !== null && text === currentExampleSource,
        mayReplace: mayReplaceEditor,
        onOpen: () => {
            actionId++;
            showOwnProgram();
            editor.setHighlightErrors(true);
        },
        ...files
    });

    function describe(id) {
        const example = examples.get(id);
        caption.textContent = example?.description
            ?? 'Run loads your listing on a fresh C64. Type RUN on the screen to run it again.';
    }

    function showOwnProgram() {
        currentExampleKey = null;
        select.value = '';
        caption.textContent = 'Your own program. Run loads it on a fresh C64.';
    }

    //
    // Ask before something else replaces code the visitor has written.
    //
    function mayReplaceEditor() {
        const text = editor.getValue();
        if (!text.trim() || (currentExampleKey !== null && text === currentExampleSource)) return true;
        return ask('Replace the code in the editor with this program? ' +
            'To keep your code, choose Cancel and save it from the File menu first.');
    }

    //
    // Put the program chosen in the picker into the editor. `confirmed` means
    // the caller has already made sure the visitor's code may be replaced.
    //
    async function loadSelectedSample({ confirmed = false } = {}) {
        const id = select.value;
        if (!confirmed && !mayReplaceEditor()) {
            select.value = currentExampleKey ?? '';
            return;
        }
        const previousSource = editor.getValue();
        try {
            const selection = await examples.select(id);
            if (!selection) return;
            if (editor.getValue() !== previousSource) {
                select.value = currentExampleKey ?? '';
                say('Loading the program was cancelled because you edited the code. Your code has been kept.');
                return;
            }
            actionId++;
            currentExampleKey = id;
            editor.setValue(selection.source);
            currentExampleSource = editor.getValue();
            describe(id);
            // Direct-mode programs have no line numbers.
            editor.setHighlightErrors(!selection.example.direct);
            say('');
        } catch (error) {
            console.error('Failed to load sample:', error);
            select.value = currentExampleKey ?? '';
            say('Could not load the program. Your code has been kept.');
        }
    }

    //
    // Put a program in the editor and run it, as choosing it and pressing
    // Run does.
    //
    async function playSample(id) {
        if (!mayReplaceEditor()) return;
        select.value = id;
        await loadSelectedSample({ confirmed: true });
        if (currentExampleKey !== id) return;
        showScreen();
        focusScreen();
        await loadBasicProgram(editor.tokenize());
        if (currentExampleKey === id && examples.get(id)?.sound && !emulator.audioEnabled) {
            say('This program makes sound. Press 🔇 MUTED under the screen to hear it.');
        }
    }

    //
    // Fill the editor on opening: a program named in the address, else a
    // shared program or the visitor's draft, else the default program.
    // @param {string|null} [sample] - A program id from the address
    //
    async function init(sample = null) {
        if (sample && examples.get(sample)) {
            programFiles.keepDraft();
            select.value = sample;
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
            select.value = examples.get(defaultSample) ? defaultSample : examples.all()[0]?.id ?? '';
            await loadSelectedSample();
        } catch (error) {
            console.error(error);
            say('Could not load the programs. You can still write your own.');
        }
    }

    async function runWhenReady(action, { reset = false } = {}) {
        const request = ++actionId;
        if (emulator.paused) emulator.resume();
        let generation;
        const isCurrent = () => request === actionId
            && (generation === undefined || generation === emulator.bootGeneration);
        try {
            const ready = reset ? emulator.resetToBasic({ fast: true }) : emulator.whenBasicReady();
            generation = emulator.bootGeneration;
            if (!emulator.basicReady) say('Starting the C64. Waiting for BASIC READY...');
            await ready;
            if (!isCurrent()) return;
            await action();
            if (isCurrent()) say('');
        } catch (error) {
            if (!isCurrent()) return;
            console.error('BASIC command failed:', error);
            say(error.message);
        }
    }

    function typeCommand(text) {
        return runWhenReady(() => emulator.typeText(text));
    }

    function stopProgram() {
        actionId++;
        emulator.breakExecution();
        say('');
    }

    function loadBasicProgram(result) {
        const source = editor.getValue();
        // The visitor may have written a numbered program over a sample of
        // direct-mode commands.
        const direct = examples.get(currentExampleKey)?.direct && !/^\s*\d/m.test(source);
        if (!direct) {
            const errors = result.errors.filter(e => e.type === 'error');
            if (errors.length > 0) {
                editor.showErrors(errors);
                say(`Fix ${errors.length === 1 ? 'the error' : `the ${errors.length} errors`} ` +
                    'marked in the editor, then press Run again.');
                return;
            }
            if (result.bytes.length <= 4) {
                say('There is no program to run yet: type some numbered lines, such as 10 PRINT "HI".');
                return;
            }
        }
        const takenOver = emulator.takenOver || !!emulator.machine.cartridge;

        return runWhenReady(() => {
            if (direct) {
                const lines = source.split('\n').filter(line => line.trim());
                emulator.cancelTyping();
                emulator.typeText(expandControlCodes(lines.join('\n')) + '\n', { lineDelay: 400 });
                return;
            }

            // Loading sets the BASIC pointers past the program, as LOAD does.
            emulator.machine.loadProgram(result.bytes);
            emulator.typeText('RUN\n');
        }, { reset: !direct || takenOver });
    }

    // A program named in the address, once the mode is open.
    async function open(id) {
        if (!examples.get(id)) return;
        select.value = id;
        await loadSelectedSample();
    }

    select.addEventListener('change', () => loadSelectedSample());

    return {
        name: 'basic',
        editor,
        init,
        open,
        openShared: () => programFiles.openShared(),
        loadSelectedSample,
        loadBasicProgram,
        playSample,
        typeCommand,
        stopProgram,
        // A reset from elsewhere on the page cancels what this mode was waiting for.
        cancel() { actionId++; },
        activate() { if (!sharedProgramView) programView.setActive?.(true); },
        deactivate() { if (!sharedProgramView) programView.setActive?.(false); },
        get currentExampleKey() { return currentExampleKey; }
    };
}
