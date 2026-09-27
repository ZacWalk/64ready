"""Verify the emulator page's mode controllers against the actual C64 machine.

The BASIC, ASSEMBLY and GAMES modes (lab/basic-mode.js, lab/asm-mode.js)
are built here as the page builds them, with stand-ins for the DOM, the
editor and the sample library. The fixtures expose each controller's
functions and state under the names the tests use.
"""

import pytest

from tests.test_utils import (
    JS_STATIC_DIR,
    create_crt_context,
    load_js_modules,
)


@pytest.fixture
def lab():
    ctx = create_crt_context()
    ctx.eval(
        """
        var document = {
            getElementById() {
                return { getContext() { return {}; } };
            }
        };
        var requestAnimationFrame = () => 1;
        var cancelAnimationFrame = () => {};
        performance.now = () => 0;
        """
    )
    load_js_modules(ctx, ["emulator.js"])
    ctx.eval(
        """
        var emulator = new C64Emulator('screen', { audioEnabled: false });
        function bootUntilReady() {
            let frames = 0;
            while (!emulator.basicReady && frames < 1000) {
                emulator.machine.runFrame();
                emulator.frame++;
                emulator.checkBasicReady();
                frames++;
            }
            return frames;
        }
        """
    )
    return ctx


@pytest.fixture
def lab_document(lab):
    ctx = lab
    ctx.eval(
        """
        var elements = new Map();
        function fakeElement(id) {
            return {
                id, value: '', textContent: '', listeners: {}, dataset: {},
                classList: { add() {}, remove() {}, toggle() {} },
                style: { setProperty() {} },
                getContext() { return {}; },
                addEventListener(name, listener) { (this.listeners[name] ||= []).push(listener); },
                setAttribute() {},
                scrollIntoView() {},
                focus() {},
                querySelector(selector) { return document.getElementById(selector); },
                querySelectorAll() { return []; }
            };
        }
        document.getElementById = function(id) {
            if (!elements.has(id)) elements.set(id, fakeElement(id));
            return elements.get(id);
        };
        document.addEventListener = () => {};
        document.querySelector = selector => document.getElementById(selector);
        document.querySelectorAll = () => [];
        var setTimeout = () => 1;
        var clearTimeout = () => {};
        var alert = message => { throw new Error(message); };
        var confirmations = [];
        var confirmAnswer = true;
        var confirm = message => { confirmations.push(message); return confirmAnswer; };
        var CodeEditor = class {
            constructor() { this.value = ''; this.shownErrors = []; this.listeners = []; }
            getValue() { return this.value; }
            setValue(value) {
                this.value = value;
                for (const listener of this.listeners) listener(value);
            }
            onValueChange(listener) { this.listeners.push(listener); }
            tokenize() { return new BASICTokenizer().tokenize(this.value); }
            setHighlightErrors() {}
            clearHighlight() {}
            highlightLine() {}
            showErrors(errors) { this.shownErrors = errors; }
            showInfo(message) { this.info = message; }
        };
        var ExampleLibrary = class {
            all() { return [{ id: 'loop' }, { id: 'direct', direct: true }]; }
            get(id) { return { direct: id === 'direct' }; }
            async select(id) {
                return { example: this.get(id), source: id === 'direct' ? 'PRINT 1' : '10 END' };
            }
        };
        // Page tools that only arrange DOM are covered by their own tests.
        var restoredProgram = null;
        var keptDraft = false;
        var attachProgramFiles = () => ({
            restore: async () => restoredProgram,
            keepDraft() { keptDraft = true; }
        });
        var attachProgramView = () => ({ setActive() {} });
        var MemoryViewer = class {
            constructor() { this.refreshes = 0; }
            refresh() { this.refreshes++; }
            setAddress(address) { this.address = address; }
        };
        var examples = new ExampleLibrary();
        var status = document.getElementById('emulator-status');
        // A controller's state, read by the tests under these names.
        function exposeState(readers) {
            for (const [name, read] of Object.entries(readers)) {
                Object.defineProperty(globalThis, name, { get: read, configurable: true });
            }
        }
        """
    )
    load_js_modules(ctx, ["basic-tokenizer.js"])
    return ctx


@pytest.fixture
def basic_page(lab_document):
    ctx = lab_document
    load_js_modules(ctx, ["lab/basic-mode.js"], JS_STATIC_DIR)
    ctx.eval(
        """
        var basic = createBasicMode({
            emulator, examples, status,
            select: document.getElementById('sampleSelect'),
            caption: document.getElementById('basicCaption'),
            editorHost: document.getElementById('basic-editor'),
            programViewRoot: document.getElementById('programView'),
            defaultSample: 'helloWorld',
            ask: confirm,
            createEditor: () => new CodeEditor(),
            attachFiles: attachProgramFiles,
            attachView: attachProgramView
        });
        var editor = basic.editor;
        var loadBasicProgram = result => basic.loadBasicProgram(result);
        var loadSelectedSample = options => basic.loadSelectedSample(options);
        var initExamples = sample => basic.init(sample);
        // As the page's RUN button and Reset button do.
        window.typeCommand = text => basic.typeCommand(text);
        window.resetEmulator = () => { basic.cancel(); emulator.reset(); };
        initExamples();
        var program = new Uint8Array([1, 8, 7, 8, 10, 0, 0x80, 0, 0, 0]);
        var compiled = { bytes: program, errors: [] };
        """
    )
    return ctx


def build_asm_mode(ctx, options=""):
    load_js_modules(ctx, ["assembler.js", "debugger.js"])
    load_js_modules(ctx, ["lab/asm-mode.js"], JS_STATIC_DIR)
    ctx.eval(
        f"""
        var asm = createAsmMode({{
            emulator, examples, status,
            picker: document.getElementById('sampleSelect'),
            caption: document.getElementById('asmCaption'),
            editorHost: document.getElementById('asm-editor'),
            monitorRoot: document.getElementById('monitor'),
            memoryViewer: new MemoryViewer(),
            ask: confirm,
            createEditor: () => new CodeEditor(),
            attachFiles: attachProgramFiles,
            requestFrame: () => 1,
            cancelFrame: () => {{}},
            {options}
        }});
        var editor = asm.editor;
        var assembleAndRun = () => asm.assembleAndRun();
        var debuggerStep = () => asm.debuggerStep();
        var renderCpuState = () => asm.renderCpuState();
        var loadSelectedSample = options => asm.loadSelectedSample(options);
        var runSample = (id, options) => asm.runSample(id, options);
        exposeState({{
            isDebugMode: () => asm.state.isDebugMode,
            trapsInstalled: () => asm.state.trapsInstalled,
            currentSourceMap: () => asm.state.currentSourceMap,
            debugger_: () => asm.state.debugger,
            currentExampleKey: () => asm.currentExampleKey
        }});
        asm.init();
        """
    )


@pytest.fixture
def asm_page(lab_document):
    ctx = lab_document
    build_asm_mode(ctx)
    # Pause inside the KERNAL's interrupt handler, with I set, as a frame can
    # end there: frames end at raster line 0, while the KERNAL's 60 Hz timer
    # interrupt runs on its own clock.
    ctx.eval(
        """
        bootUntilReady();
        emulator.pause();
        emulator.machine.cpu.triggerIRQ();
        for (let n = 0; n < 50 && emulator.machine.cpu.PC !== 0xEA31; n++) {
            emulator.machine.cpu.step();
        }
        """
    )
    return ctx


@pytest.fixture
def games_page(lab_document):
    """The GAMES mode: the ASSEMBLY controller with the options the page gives it."""
    ctx = lab_document
    ctx.eval(
        """
        var focused = false;
        var soundRequests = 0;
        var sound = { turnOnForRun() { soundRequests++; } };
        """
    )
    build_asm_mode(
        ctx,
        "name: 'games', resetOnRun: true, focusScreenOnRun: true, sound,"
        " focusScreen: () => { focused = true; }",
    )
    ctx.eval(
        """
        bootUntilReady();
        examples.select = async id => ({
            example: {}, source: 'ORG $C000\\nLOOP INC $D020\\n    JMP LOOP'
        });
        """
    )
    return ctx


def test_prg_dropped_during_startup_is_loaded_after_ram_initialization(lab):
    ctx = lab
    ctx.eval(
        """
        var loaded = false;
        var program = new Uint8Array([1, 8, 7, 8, 10, 0, 0x80, 0, 0, 0]);
        emulator.loadPrgFile(program).then(() => { loaded = true; });
        """
    )
    assert not ctx.eval("loaded")
    assert ctx.eval("bootUntilReady()") < 1000
    assert ctx.eval("loaded && emulator.basicReady")
    assert ctx.eval("emulator.machine.peek(0x0805)") == 0x80
    assert ctx.eval("emulator.machine.peek(0x0801)") == 7
    # LOAD leaves the variable pointers after the program, then it is RUN.
    for pointer in (0x2D, 0x2F, 0x31):
        assert ctx.eval(f"emulator.machine.ram[{pointer}]") == 0x09
        assert ctx.eval(f"emulator.machine.ram[{pointer + 1}]") == 0x08
    assert (
        ctx.eval(
            "String.fromCharCode(...emulator.machine.ram.slice(0x277, 0x277 + emulator.machine.ram[0xC6]))"
        )
        == "RUN\r"
    )


def test_machine_code_prg_is_loaded_without_touching_basic(lab):
    ctx = lab
    ctx.eval(
        """
        bootUntilReady();
        var info = null;
        var vartab = emulator.machine.ram[0x2d] | (emulator.machine.ram[0x2e] << 8);
        emulator.loadPrgFile(new Uint8Array([0x00, 0xC0, 0xEE, 0x20, 0xD0, 0x60]))
            .then(result => { info = result; });
        """
    )
    assert ctx.eval("JSON.stringify(info)") == (
        '{"loadAddress":49152,"endAddress":49156,"basic":false}'
    )
    assert ctx.eval("emulator.machine.peek(0xC002)") == 0xD0
    assert ctx.eval(
        "(emulator.machine.ram[0x2d] | (emulator.machine.ram[0x2e] << 8)) === vartab"
    )
    assert ctx.eval("emulator.machine.ram[0xC6]") == 0


def test_return_to_basic_recovers_from_halt_banking_and_interrupt_changes(lab):
    ctx = lab
    ctx.eval("bootUntilReady();")
    ctx.eval(
        """
        emulator.machine.write(0xd01a, 1);
        emulator.machine.write(0xdc0d, 0x81);
        emulator.machine.write(0xdd0d, 0x82);
        emulator.machine.ram[0x0314] = 0xff;
        emulator.machine.ram[0x0315] = 0xff;
        emulator.machine.write(1, 0x30);
        emulator.machine.cpu.halted = true;
        emulator.pause();
        var returned = false;
        emulator.resetToBasic().then(() => { returned = true; });
        """
    )
    assert not ctx.eval("emulator.paused")
    assert not ctx.eval("emulator.machine.cpu.halted")
    assert ctx.eval("bootUntilReady()") < 1000
    assert ctx.eval("returned && emulator.basicReady")


def test_numbered_editor_run_always_loads_into_a_fresh_ready_machine(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        emulator.machine.ram[0xc000] = 0xaa;
        var generation = emulator.bootGeneration;
        var loaded = false;
        loadBasicProgram(compiled).then(() => { loaded = true; });
        """
    )
    assert not ctx.eval("loaded || emulator.basicReady")
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation + 1")
    ctx.eval("bootUntilReady();")
    assert ctx.eval("loaded")
    assert ctx.eval("emulator.machine.peek(0x0805)") == 0x80
    assert ctx.eval("emulator.machine.ram[0xc000]") == 0


def test_direct_editor_commands_preserve_existing_machine_state(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        document.getElementById('sampleSelect').value = 'direct';
        loadSelectedSample();
        """
    )
    ctx.eval(
        """
        editor.setValue('POKE 49152,7');
        emulator.machine.ram[0xc000] = 0x55;
        var generation = emulator.bootGeneration;
        loadBasicProgram({ bytes: [], errors: [{ type: 'error' }] });
        """
    )
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation")
    assert ctx.eval("emulator.machine.ram[0xc000]") == 0x55
    assert (
        ctx.eval("String.fromCharCode(...emulator.typingQueue.map(item => item.code))")
        == "POKE 49152,7\r"
    )


def test_screen_run_preserves_the_loaded_machine(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        emulator.machine.ram[0xc000] = 0x77;
        var generation = emulator.bootGeneration;
        window.typeCommand('RUN\\n');
        """
    )
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation")
    assert ctx.eval("emulator.machine.ram[0xc000]") == 0x77
    assert (
        ctx.eval("String.fromCharCode(...emulator.typingQueue.map(item => item.code))")
        == "RUN\r"
    )


def test_reset_cancels_a_numbered_program_waiting_for_startup(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        loadBasicProgram(compiled);
        window.resetEmulator();
        bootUntilReady();
        """
    )
    assert ctx.eval("emulator.basicReady")
    assert ctx.eval("emulator.machine.peek(0x0801)") == 0
    assert ctx.eval("emulator.typingQueue.length") == 0


def test_slow_sample_response_preserves_edits_made_while_loading(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        var finishSample;
        examples.select = () => new Promise(resolve => { finishSample = resolve; });
        document.getElementById('sampleSelect').value = 'direct';
        loadSelectedSample();
        editor.setValue('10 PRINT "MY EDITS"');
        finishSample({ example: { direct: true }, source: 'PRINT "OLD SAMPLE"' });
        """
    )
    assert ctx.eval("editor.getValue()") == '10 PRINT "MY EDITS"'
    assert ctx.eval("document.getElementById('sampleSelect').value") == "helloWorld"
    assert "kept" in ctx.eval("document.getElementById('emulator-status').textContent")


def test_playing_a_sample_runs_it_like_choosing_it_and_pressing_run(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        var generation = emulator.bootGeneration;
        basic.playSample('loop');
        """
    )
    assert ctx.eval("document.getElementById('sampleSelect').value") == "loop"
    # A numbered sample runs on a freshly reset C64, as the editor's Run does.
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation + 1")
    ctx.eval("bootUntilReady();")
    assert ctx.eval("emulator.machine.peek(0x0805)") == 0x80
    assert ctx.eval("confirmations.length") == 0


def test_samples_ask_before_replacing_the_visitors_code(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        editor.setValue('10 PRINT "MINE"');
        confirmAnswer = false;
        basic.playSample('loop');
        document.getElementById('sampleSelect').value = 'direct';
        loadSelectedSample();
        """
    )
    assert ctx.eval("confirmations.length") == 2
    assert ctx.eval("editor.getValue()") == '10 PRINT "MINE"'
    assert ctx.eval("document.getElementById('sampleSelect').value") == "helloWorld"


def test_a_program_named_in_the_address_is_shown_and_the_draft_kept(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        restoredProgram = 'Welcome back! Your last program has been restored.';
        editor.setValue('');
        initExamples('direct');
        """
    )
    assert ctx.eval("editor.getValue()") == "PRINT 1"
    assert ctx.eval("document.getElementById('sampleSelect').value") == "direct"
    assert ctx.eval("keptDraft")


def test_direct_commands_reset_a_machine_a_game_owns(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        document.getElementById('sampleSelect').value = 'direct';
        loadSelectedSample();
        """
    )
    ctx.eval(
        """
        editor.setValue('PRINT 1');
        emulator.takenOver = true;
        var generation = emulator.bootGeneration;
        loadBasicProgram({ bytes: [], errors: [] });
        """
    )
    # BASIC is not listening while a game runs, so the C64 starts afresh.
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation + 1")
    ctx.eval("bootUntilReady();")
    assert not ctx.eval("emulator.takenOver")
    assert (
        ctx.eval("String.fromCharCode(...emulator.typingQueue.map(item => item.code))")
        == "PRINT 1\r"
    )


def test_assembly_stack_changes_do_not_resume_execution(asm_page):
    ctx = asm_page
    ctx.eval(
        """
        editor.setValue('ORG $C000\\nTSX\\nINX\\nINX\\nTXS\\nNOP');
        debuggerStep();
        """
    )
    ctx.eval("for (let i = 0; i < 4; i++) debuggerStep();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0xC004
    assert ctx.eval("emulator.paused")


def test_assembly_top_level_rts_resumes_without_reset(asm_page):
    ctx = asm_page
    ctx.eval(
        """
        editor.setValue('ORG $C000\\nLDA #2\\nSTA $D020\\nRTS');
        var generation = emulator.bootGeneration;
        debuggerStep();
        """
    )
    ctx.eval("for (let i = 0; i < 3; i++) debuggerStep();")
    assert not ctx.eval("emulator.paused")
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation")
    assert ctx.eval("emulator.machine.peek(0xd020) & 15") == 2


def test_external_machine_reset_clears_assembly_debug_state(asm_page):
    ctx = asm_page
    ctx.eval("editor.setValue('ORG $C000\\nNOP\\nRTS'); debuggerStep();")
    assert ctx.eval("debugger_.codeBytes !== null && isDebugMode")
    ctx.eval("emulator.reset();")
    assert ctx.eval("debugger_.codeBytes === null && currentSourceMap === null")
    assert not ctx.eval("isDebugMode || emulator.paused")


def test_stepping_opens_the_monitor(asm_page):
    # Narrow screens start with it closed.
    ctx = asm_page
    ctx.eval("document.getElementById('monitor').open = false;")
    ctx.eval("editor.setValue('ORG $C000\\nNOP\\nRTS'); debuggerStep();")
    assert ctx.eval("document.getElementById('monitor').open === true")


def test_a_sample_asks_before_replacing_edited_code(asm_page):
    ctx = asm_page
    ctx.eval(
        """
        editor.setValue('ORG $C000\\nRTS ; mine');
        confirmAnswer = false;
        document.getElementById('sampleSelect').value = 'loop';
        loadSelectedSample();
        """
    )
    assert ctx.eval("confirmations.length") == 1
    assert ctx.eval("editor.getValue()") == "ORG $C000\nRTS ; mine"
    ctx.eval("confirmAnswer = true; loadSelectedSample();")
    assert ctx.eval("editor.getValue()") == "10 END"
    # An unedited sample is replaced without asking.
    ctx.eval("loadSelectedSample();")
    assert ctx.eval("confirmations.length") == 2


def test_assembly_runs_reset_a_machine_a_game_owns(asm_page):
    ctx = asm_page
    ctx.eval(
        """
        emulator.takenOver = true;
        var generation = emulator.bootGeneration;
        editor.setValue('ORG $C000\\nLOOP JMP LOOP');
        assembleAndRun();
        """
    )
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation + 1")
    assert ctx.eval("emulator.fastBoot")
    ctx.eval("bootUntilReady();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0xC000
    # An assembly program does not own the machine the way a game does.
    assert not ctx.eval("emulator.takenOver")


def test_a_play_button_runs_its_game_on_a_freshly_booted_c64(games_page):
    ctx = games_page
    ctx.eval("var generation = emulator.bootGeneration; runSample('nova');")
    assert ctx.eval("currentExampleKey") == "nova"
    # A fast boot first: the program waits for it.
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation + 1")
    assert ctx.eval("emulator.fastBoot && debugger_.codeBytes === null")
    ctx.eval("bootUntilReady();")
    ctx.eval("emulator.machine.runFrame();")
    assert 0xC000 <= ctx.eval("emulator.machine.cpu.PC") < 0xC006
    assert ctx.eval("currentSourceMap !== null && debugger_.codeBytes !== null")
    # The keys go to the screen, the sound was asked for (from inside the
    # click, as browsers require), and the game owns the machine until
    # something resets it.
    assert ctx.eval("focused")
    assert ctx.eval("soundRequests") >= 1
    assert ctx.eval("emulator.takenOver")


def test_a_game_linked_from_the_address_starts_without_sound(games_page):
    # Browsers only start sound from a click, so a game that opens with the
    # page plays silently until the visitor asks.
    ctx = games_page
    ctx.eval("runSample('nova', { withSound: false }); bootUntilReady();")
    assert ctx.eval("currentExampleKey") == "nova"
    assert ctx.eval("soundRequests") == 0


def test_basic_errors_are_marked_in_the_editor_without_resetting(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        var generation = emulator.bootGeneration;
        loadBasicProgram({
            bytes: new Uint8Array([1, 8, 0, 0]),
            errors: [{ type: 'error', line: 2, message: 'Line must start with a line number' }]
        });
        """
    )
    assert ctx.eval("editor.shownErrors.length") == 1
    assert ctx.eval("emulator.bootGeneration") == ctx.eval("generation")
    assert "Fix the error" in ctx.eval(
        "document.getElementById('emulator-status').textContent"
    )


def test_a_restored_program_is_kept_and_announced(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        restoredProgram = 'Welcome back! Your last program has been restored.';
        editor.setValue('10 PRINT "MINE"');
        initExamples();
        """
    )
    assert ctx.eval("editor.getValue()") == '10 PRINT "MINE"'
    assert ctx.eval(
        "document.getElementById('emulator-status').textContent"
    ).startswith("Welcome back")


def test_direct_mode_types_control_codes_as_keys(basic_page):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        document.getElementById('sampleSelect').value = 'direct';
        loadSelectedSample();
        """
    )
    ctx.eval(
        """
        editor.setValue('PRINT "{CLR}{RED}HI"');
        loadBasicProgram({ bytes: [], errors: [] });
        """
    )
    assert ctx.eval("JSON.stringify(emulator.typingQueue.map(item => item.code))") == (
        "[80,82,73,78,84,32,34,147,28,72,73,34,13]"
    )


def test_assembly_errors_are_marked_in_the_editor(asm_page):
    ctx = asm_page
    ctx.eval("editor.setValue('ORG $C000\\n    LDAA #1'); assembleAndRun();")
    assert ctx.eval("editor.shownErrors[0].line") == 2
    assert "Unknown instruction" in ctx.eval("editor.shownErrors[0].message")
    assert "Fix the error" in ctx.eval(
        "document.getElementById('emulator-status').textContent"
    )


def test_pausing_a_running_program_steps_from_where_it_is(asm_page):
    ctx = asm_page
    ctx.eval(
        "editor.setValue('ORG $C000\\nLOOP INC $D020\\n    JMP LOOP'); assembleAndRun();"
    )
    ctx.eval("for (let i = 0; i < 5; i++) emulator.machine.runFrame();")
    assert not ctx.eval("emulator.paused")
    ctx.eval("emulator.pause();")
    assert ctx.eval("isDebugMode")
    ctx.eval("debuggerStep(); debuggerStep();")
    assert ctx.eval("emulator.paused")
    assert 0xC000 <= ctx.eval("emulator.machine.cpu.PC") < 0xC006
    assert ctx.eval("debugger_.codeBytes !== null")


def test_a_full_speed_run_that_returns_is_noticed(asm_page):
    ctx = asm_page
    ctx.eval(
        "editor.setValue('ORG $C000\\nLDA #5\\nSTA $D021\\nRTS'); assembleAndRun();"
    )
    ctx.eval("emulator.machine.runFrame(); renderCpuState();")
    assert ctx.eval("debugger_.codeBytes === null && !isDebugMode")
    assert ctx.eval("emulator.machine.peek(0xD021) & 15") == 5
    assert "returned to BASIC" in ctx.eval(
        "document.getElementById('emulator-status').textContent"
    )


def test_a_full_speed_run_that_ends_in_brk_is_noticed(asm_page):
    ctx = asm_page
    ctx.eval(
        "editor.setValue('ORG $C000\\nLDA #1\\nSTA $D020\\nBRK'); assembleAndRun();"
    )
    ctx.eval(
        "for (let i = 0; i < 60; i++) emulator.machine.runFrame(); renderCpuState();"
    )
    assert ctx.eval("debugger_.codeBytes === null && !isDebugMode")
    assert "BRK" in ctx.eval("document.getElementById('emulator-status').textContent")
    # The KERNAL's warm start puts its own BRK vector back.
    assert (
        ctx.eval("emulator.machine.peek(0x0316) | emulator.machine.peek(0x0317) << 8")
        == 0xFE66
    )
    # Step now starts the program again rather than stepping the KERNAL.
    ctx.eval("debuggerStep();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0xC000
    assert ctx.eval("isDebugMode && emulator.paused")


def test_stepping_over_brk_ends_the_session(asm_page):
    ctx = asm_page
    ctx.eval("editor.setValue('ORG $C000\\nLDA #1\\nBRK'); debuggerStep();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0xC000
    ctx.eval("debuggerStep(); debuggerStep();")
    assert ctx.eval("debugger_.codeBytes === null && !isDebugMode")
    assert not ctx.eval("emulator.paused")
    assert "BRK" in ctx.eval("document.getElementById('emulator-status').textContent")


def test_step_during_a_full_speed_run_starts_afresh(asm_page):
    ctx = asm_page
    ctx.eval(
        "editor.setValue('ORG $C000\\nLOOP INC $D020\\n    JMP LOOP'); assembleAndRun();"
    )
    ctx.eval("for (let i = 0; i < 5; i++) emulator.machine.runFrame();")
    ctx.eval("debuggerStep();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0xC000
    assert ctx.eval("isDebugMode && emulator.paused")


def test_a_program_assembled_over_the_traps_keeps_its_own_bytes(asm_page):
    # $02A7-$02FF is free RAM that C64 references suggest for small programs.
    ctx = asm_page
    source = "ORG $02A7\\nINC $D020\\nRTS"
    ctx.eval(
        f"""
        var borderBefore = emulator.machine.peek(0xD020) & 15;
        editor.setValue('{source}');
        assembleAndRun();
        """
    )
    ctx.eval("for (let i = 0; i < 20; i++) emulator.machine.runFrame();")
    # It ran once and returned to BASIC, without a BRK warm start.
    assert ctx.eval("emulator.machine.peek(0xD020) & 15") == ctx.eval(
        "(borderBefore + 1) & 15"
    )
    assert "BRK" not in ctx.eval(
        "document.getElementById('emulator-status').textContent"
    )
    assert ctx.eval("emulator.machine.peek(0x02A7)") == 0xEE
    assert (
        ctx.eval("emulator.machine.peek(0x0316) | emulator.machine.peek(0x0317) << 8")
        == 0xFE66
    )
    # Stepping still sees its RTS end the session.
    ctx.eval("debuggerStep();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0x02A7
    ctx.eval("debuggerStep(); debuggerStep();")
    assert ctx.eval("debugger_.codeBytes === null && !isDebugMode")
    assert "returned to BASIC" in ctx.eval(
        "document.getElementById('emulator-status').textContent"
    )


@pytest.mark.parametrize(
    "body",
    [
        # Would overwrite the return trap, so the final RTS hit a BRK.
        "LDA #0\\nSTA $02A8\\nRTS",
        # Would bump the return counter, so the page saw a return.
        "LOOP INC $02A7\\nJMP LOOP",
        # An indexed store can reach the traps too.
        "LDX #8\\nLDA #0\\nSTA $02A0,X\\nRTS",
    ],
)
def test_programs_that_store_into_the_traps_run_without_them(asm_page, body):
    ctx = asm_page
    ctx.eval(f"editor.setValue('ORG $C000\\n{body}'); assembleAndRun();")
    assert ctx.eval("editor.info").startswith("Assembled")
    assert ctx.eval("emulator.machine.peek(0xC000)") != 0
    assert not ctx.eval("trapsInstalled")
    ctx.eval(
        """
        emulator.machine.ram[0x0400 + 40 * 20] = 1;
        for (let i = 0; i < 20; i++) emulator.machine.runFrame();
        renderCpuState();
        """
    )
    status = ctx.eval("document.getElementById('emulator-status').textContent")
    assert "BRK" not in status
    assert "returned" not in status
    # No BRK warm start cleared the screen.
    assert ctx.eval("emulator.machine.ram[0x0400 + 40 * 20]") == 1


def test_programs_that_leave_the_traps_alone_keep_them(asm_page):
    ctx = asm_page
    ctx.eval(
        "editor.setValue('ORG $C000\\nLDA $02A8\\nSTA $02B5\\nSTA $D020\\nRTS');"
        " assembleAndRun();"
    )
    assert ctx.eval("trapsInstalled")


def test_programs_start_with_interrupts_enabled_as_sys_starts_them(asm_page):
    # The fixture pauses inside the KERNAL's interrupt handler, as a frame
    # can, with I set. The program must still start as SYS would, or the
    # keyboard scan and clock stop for the whole run.
    ctx = asm_page
    assert 0xEA31 <= ctx.eval("emulator.machine.cpu.PC") <= 0xEB42
    ctx.eval("editor.setValue('ORG $C000\\nLOOP JMP LOOP'); assembleAndRun();")
    assert ctx.eval("emulator.machine.cpu.PC") == 0xC000
    assert ctx.eval("emulator.machine.cpu.P & 0x0C") == 0
    ctx.eval(
        """
        var jiffiesBefore = emulator.machine.peek(0xA2);
        for (let i = 0; i < 30; i++) emulator.machine.runFrame();
        """
    )
    assert ctx.eval("(emulator.machine.peek(0xA2) - jiffiesBefore) & 0xFF") >= 30


def test_a_numbered_program_written_over_a_direct_sample_is_run_as_a_program(
    basic_page,
):
    ctx = basic_page
    ctx.eval(
        """
        bootUntilReady();
        document.getElementById('sampleSelect').value = 'direct';
        loadSelectedSample();
        """
    )
    ctx.eval("editor.setValue('10 POKE 49152,7'); loadBasicProgram(editor.tokenize());")
    ctx.eval("bootUntilReady();")
    # The tokenized line is in memory: line 10, then the POKE token.
    assert ctx.eval("Array.from(emulator.machine.ram.slice(0x803, 0x806)).join()") == (
        "10,0,151"
    )


@pytest.mark.parametrize("page", ["basic_page", "asm_page"])
def test_opened_code_is_the_visitors_own_and_not_the_sample(request, page):
    """File > Open and share links leave the sample's name and mode behind."""
    ctx = request.getfixturevalue("lab_document")
    ctx.eval(
        """
        var fileOptions = null;
        attachProgramFiles = (editor, options) => {
            fileOptions = options;
            return { restore: async () => null, keepDraft() {} };
        };
        """
    )
    request.getfixturevalue(page)
    ctx.eval("document.getElementById('sampleSelect').value = 'loop';")
    ctx.eval("loadSelectedSample();")
    assert ctx.eval("fileOptions.mayReplace()") is True
    assert ctx.eval("confirmations.length") == 0

    ctx.eval("editor.setValue('MY OWN'); fileOptions.onOpen();")
    assert ctx.eval("document.getElementById('sampleSelect').value") == ""
    assert ctx.eval("fileOptions.fileName()") == "program"
    ctx.eval("confirmAnswer = false;")
    assert ctx.eval("fileOptions.mayReplace()") is False
    assert ctx.eval("confirmations.length") == 1


def test_a_command_for_a_paused_c64_resumes_it(basic_page):
    ctx = basic_page
    ctx.eval("bootUntilReady(); emulator.pause();")
    ctx.eval("basic.typeCommand('LIST\\n');")
    assert not ctx.eval("emulator.paused")
