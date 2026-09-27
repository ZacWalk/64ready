//
// @fileoverview C64 Emulator UI - Entry point for visual C64 emulation
// @module emulator/emulator
//
// This is the main entry point for the visual C64 emulator, used by the
// emulator page (lab/emulator-page.js).
//
// Provides:
// - Canvas rendering with VIC-II character and sprite display
// - Web Audio API output for SID sound
// - Keyboard input: the PC keyboard as the C64's, or as a joystick
// - Keys pressed from the page (an on-screen key strip, gamepad buttons)
//   and gamepads as joysticks
//
// Browser Usage:
//   <script type="module">
//     import { C64Emulator } from '/static/js/emulator/emulator.js';
//     const emulator = new C64Emulator('screen');
//     emulator.start();
//   </script>
//
// For SID-only playback without visual emulation, see sid-player.js.
// For the core machine emulation (CPU, memory, I/O), see machine.js.
// For VIC-II graphics rendering, see vic-ii.js.
//

import { C64Machine } from './machine.js';
import { ChipModel, SamplingMethod } from './sid.js';
import { VICIIRenderer } from './vic-ii.js';

// Ring buffer between the emulation loop and the Web Audio callback. Both run
// on the main thread, but at unrelated rates (50Hz frames vs 2048-sample
// blocks), so the buffer is what decouples them. Size must be a power of two
// so the index can be masked.
const AUDIO_RING_SIZE = 8192;
const AUDIO_RING_MASK = AUDIO_RING_SIZE - 1;

// Upper bound on the samples one emulated frame can produce (a 50Hz PAL frame
// is ~882 samples at 44.1kHz, ~960 at 48kHz). Resized in initAudio() once the
// real sample rate is known.
const AUDIO_FRAME_SAMPLES = 2048;

// How far ahead of the audio callback the emulation loop is allowed to get.
// This is the output latency, so keep it to a couple of ScriptProcessor blocks.
// Excess builds up during start-up, before the first callback fires, and is
// trimmed once.
const AUDIO_MAX_LEAD = 4096;
const BASIC_BOOT_FRAME_LIMIT = 1000;
const BASIC_READY_CODES = [18, 5, 1, 4, 25, 46];

// PAL frames per second: 985248 cycles / (63 cycles x 312 lines).
const PAL_FRAME_RATE = 50.125;

// Turbo runs whole frames for most of each display refresh, capped so a slow
// device still gets to paint and handle input.
const TURBO_BUDGET_MS = 12;
const TURBO_MAX_FRAMES = 40;

// The KERNAL keyboard buffer at $0277 holds this many keys ($C6 counts them).
const KEYBOARD_BUFFER_SIZE = 10;

// ============================================================================
// KEYBOARD MATRIX MAPPING
// ============================================================================
//
// The C64 matrix is 8 rows (CIA1 port A) by 8 columns (CIA1 port B). Mapping a
// PC keyboard onto it is not a straight lookup, because the two keyboards put
// SHIFT in different places: `*` is SHIFT+8 on a PC but an unshifted key on the
// C64, while `'` is unshifted on a PC and SHIFT+7 on the C64. So each entry also
// records what the C64's SHIFT must be doing while that key is down.

// Keys that take the C64 SHIFT from whatever the user is physically holding.
// Letters are here deliberately: unshifted letters already produce uppercase
// PETSCII, and SHIFT+letter is a graphics character, exactly as on real hardware.
const KEY_MATRIX = {
    'Backspace': [0, 0], 'Delete': [0, 0],
    'Enter': [0, 1],
    'ArrowRight': [0, 2],
    'F7': [0, 3], 'F1': [0, 4], 'F3': [0, 5], 'F5': [0, 6],
    'ArrowDown': [0, 7],

    '3': [1, 0], 'w': [1, 1], 'a': [1, 2], '4': [1, 3],
    'z': [1, 4], 's': [1, 5], 'e': [1, 6],

    '5': [2, 0], 'r': [2, 1], 'd': [2, 2], '6': [2, 3],
    'c': [2, 4], 'f': [2, 5], 't': [2, 6], 'x': [2, 7],

    '7': [3, 0], 'y': [3, 1], 'g': [3, 2], '8': [3, 3],
    'b': [3, 4], 'h': [3, 5], 'u': [3, 6], 'v': [3, 7],

    '9': [4, 0], 'i': [4, 1], 'j': [4, 2], '0': [4, 3],
    'm': [4, 4], 'k': [4, 5], 'o': [4, 6], 'n': [4, 7],

    'p': [5, 1], 'l': [5, 2],

    'Home': [6, 3],

    '1': [7, 0], 'Control': [7, 2], '2': [7, 3], ' ': [7, 4],
    'Alt': [7, 5], 'q': [7, 6], 'Escape': [7, 7]
};

// Unshifted C64 keys. Several of these need SHIFT on a PC to type at all, so the
// C64's SHIFT has to be forced off or the KERNAL decodes a graphics character.
const UNSHIFTED_KEY_MATRIX = {
    '+': [5, 0], '-': [5, 3], '.': [5, 4], ':': [5, 5], '@': [5, 6], ',': [5, 7],
    '\\': [6, 0], '*': [6, 1], ';': [6, 2], '=': [6, 5], '^': [6, 6], '/': [6, 7]
};

// Shifted C64 keys. CRSR left/up are shifted CRSR right/down, F2/F4/F6/F8 are
// shifted F1/F3/F5/F7, and the punctuation sits on the shifted number row.
const SHIFTED_KEY_MATRIX = {
    'ArrowLeft': [0, 2], 'ArrowUp': [0, 7],
    'F8': [0, 3], 'F2': [0, 4], 'F4': [0, 5], 'F6': [0, 6],
    '!': [7, 0],   // SHIFT+1
    '"': [7, 3],   // SHIFT+2
    '#': [1, 0],   // SHIFT+3
    '$': [1, 3],   // SHIFT+4
    '%': [2, 0],   // SHIFT+5
    '&': [2, 3],   // SHIFT+6
    "'": [3, 0],   // SHIFT+7
    '(': [3, 3],   // SHIFT+8
    ')': [4, 0],   // SHIFT+9
    '[': [5, 5],   // SHIFT+:
    ']': [6, 2],   // SHIFT+;
    '>': [5, 4],   // SHIFT+.
    '<': [5, 7],   // SHIFT+,
    '?': [6, 7]    // SHIFT+/
};

// Left SHIFT. Only updateShiftKey() may touch this position.
const SHIFT_KEY = [1, 7];

// Keys the page presses for the visitor: the on-screen key strip and gamepad
// buttons. Function keys F2-F8 are the shifted F1-F7, like the C64's own.
const VIRTUAL_KEYS = {
    RUNSTOP: [7, 7, 'auto'], RETURN: [0, 1, 'auto'], SPACE: [7, 4, 'auto'],
    CBM: [7, 5, 'auto'], CTRL: [7, 2, 'auto'], HOME: [6, 3, 'auto'], DEL: [0, 0, 'auto'],
    F1: [0, 4, 'auto'], F3: [0, 5, 'auto'], F5: [0, 6, 'auto'], F7: [0, 3, 'auto'],
    F2: [0, 4, 'on'], F4: [0, 5, 'on'], F6: [0, 6, 'on'], F8: [0, 3, 'on'],
    Y: [3, 1, 'auto'], N: [4, 7, 'auto'], 1: [7, 0, 'auto'], 2: [7, 3, 'auto']
};

// Joystick mode: the arrow keys and the number pad's direction keys move the
// stick, Space and the pad's 0 or 5 fire. Number pad keys are matched by
// event.code, as their event.key is a digit.
const JOYSTICK_BUTTONS = ['up', 'down', 'left', 'right', 'fire'];
const JOYSTICK_KEYS = {
    ArrowUp: ['up'], ArrowDown: ['down'], ArrowLeft: ['left'], ArrowRight: ['right'], ' ': ['fire']
};
const JOYSTICK_CODES = {
    Numpad8: ['up'], Numpad2: ['down'], Numpad4: ['left'], Numpad6: ['right'],
    Numpad7: ['up', 'left'], Numpad9: ['up', 'right'],
    Numpad1: ['down', 'left'], Numpad3: ['down', 'right'],
    Numpad0: ['fire'], Numpad5: ['fire']
};

//
// The PETSCII code a typed character produces in the C64's default mode, or
// null for characters it has no key for. Letters type as unshifted (upper
// case); codes 128-255 pass through so expanded {CLR}-style codes work.
//
function petsciiForTyping(ch) {
    if (ch >= 'a' && ch <= 'z') return ch.charCodeAt(0) - 32;
    switch (ch) {
        case '£': return 0x5C;
        case '↑': return 0x5E;
        case '←': return 0x5F;
        case 'π': return 0xFF;
    }
    const code = ch.charCodeAt(0);
    return code <= 0xFF ? code : null;
}

//
// Resolve a KeyboardEvent.key into a matrix position and its SHIFT requirement.
// @returns {{row: number, col: number, shift: 'on'|'off'|'auto'}|null}
//
function lookupKey(key) {
    const shifted = SHIFTED_KEY_MATRIX[key];
    if (shifted) return { row: shifted[0], col: shifted[1], shift: 'on' };

    const unshifted = UNSHIFTED_KEY_MATRIX[key];
    if (unshifted) return { row: unshifted[0], col: unshifted[1], shift: 'off' };

    const normal = KEY_MATRIX[key] || KEY_MATRIX[key.toLowerCase()];
    if (normal) return { row: normal[0], col: normal[1], shift: 'auto' };

    return null;
}

//
// True if AltGr composed this event's character, as it does for @ and [ on a
// German keyboard. Windows reports AltGr as Ctrl+Alt held together. Letters,
// digits and space are left out of that test: they are real Ctrl+Alt combos.
//
function isAltGrCharacter(e) {
    if (e.key.length !== 1) return false;
    return !!e.getModifierState?.('AltGraph')
        || (e.ctrlKey && e.altKey && !/[a-z0-9 ]/i.test(e.key));
}

//
// C64Emulator - Visual C64 emulator with canvas rendering and audio
//
// Wraps a C64Machine and provides:
// - Visual output via canvas rendering
// - Audio output via Web Audio API
// - Keyboard input handling
// - Main loop with frame timing
//
export class C64Emulator {
    constructor(id, options = {}) {
        this.canvas = document.getElementById(id);
        this.ctx = this.canvas.getContext('2d');
        this.ctx.imageSmoothingEnabled = false;

        // Internal resolution includes border: 384x272. The displayed size and
        // its 4:3 CRT aspect ratio are CSS's job (see #screen in style.css).
        this.canvas.width = 384;
        this.canvas.height = 272;

        // Audio settings
        this.audioEnabled = options.audioEnabled !== false;
        this.sampleRate = options.sampleRate || 44100;
        this.workletUrl = options.workletUrl || '/static/js/emulator/audio-worklet.js';

        // Create machine with audio settings
        this.machine = new C64Machine({
            audioEnabled: this.audioEnabled,
            sampleRate: this.sampleRate,
            chipModel: options.chipModel || ChipModel.MOS6581
        });

        this.frame = 0;
        this.running = false;
        this.paused = false;  // For debug stepping mode
        this._needsRender = false;
        this.turbo = false;   // Run as fast as the host allows
        this.fastBoot = false; // Run at turbo speed until BASIC is ready
        this.lastTime = 0;
        this.timeAccumulator = 0;
        this.animationId = null;
        this._loopBound = () => this.loop();
        this._keyboardListeners = null;
        this.runGeneration = 0;
        this.audioGeneration = 0;
        this.bootGeneration = 0;
        this.basicReady = false;
        this.bootFrames = 0;
        this.bootError = null;
        this.bootWaiters = [];
        this.onReset = options.onReset || null;
        // Set by the page when a game, a loaded program or a cartridge owns
        // the machine; a reset clears it. Code that types into BASIC, or
        // enters a program as SYS would, resets such a machine first.
        this.takenOver = false;
        // When set, a function: while it returns true the loop runs at turbo
        // speed, as it does for a fast boot (the disk drive working).
        this.autoWarp = null;

        // Page tools observe emulated frames and pause/turbo changes here
        // rather than running their own timers.
        this.frameListeners = new Set();
        this.stateListeners = new Set();
        this.resetListeners = new Set();

        // Joystick emulation state
        // When activeJoystick is 1 or 2, the joystick keys control that
        // joystick; when 0, the arrow keys work as normal cursor keys.
        // Gamepads drive either port, whatever the keyboard does.
        this.activeJoystick = 0;
        this.gamepadJoysticks = { 1: {}, 2: {} };

        // True while the user is physically holding a PC Shift key.
        this.physicalShift = false;
        this.heldShiftKeys = new Set();
        this.heldJoystickKeys = new Map();
        this.pendingJoystickReleases = [];

        // Keys currently down, mapped to their matrix position and the frame
        // they went down on, plus releases deferred until that frame has run.
        this.heldKeys = new Map();
        this.pendingReleases = [];
        this.typingQueue = [];
        this.typingTimer = null;

        // Reuse the machine's VIC-II renderer rather than allocating a second
        // 417 KB ImageData; fall back only for lightweight test mocks.
        this.vicRenderer = this.machine.vic?.renderer || new VICIIRenderer(this.canvas.width, this.canvas.height);

        // Audio driver (initialized when started)
        this.audioContext = null;
        this.audioProcessor = null;
        this.useWorklet = false;

        // Ring buffer used by the ScriptProcessorNode fallback; AudioWorkletNode
        // runs an equivalent ring buffer on the audio rendering thread.
        this.audioRing = new Float32Array(AUDIO_RING_SIZE);
        this.ringWrite = 0;
        this.ringRead = 0;
        this.frameSamples = new Int16Array(AUDIO_FRAME_SAMPLES);
        this.lastSample = 0;
    }

    reset({ keepCartridge = false } = {}) {
        this.fastBoot = false;
        this.takenOver = false;
        this.cancelTyping();
        this.releaseAllKeys();
        this.beginBasicBoot(keepCartridge
            ? new Error('Reset the C64 before loading a BASIC program with a cartridge mounted.')
            : null);
        if (!keepCartridge) this.machine.ejectCartridge();
        this.machine.reset();
        this.ringWrite = 0;
        this.ringRead = 0;
        this.lastSample = 0;
        if (this.useWorklet && this.audioProcessor?.port) {
            this.audioProcessor.port.postMessage({ type: 'clear' });
        }
        this.timeAccumulator = 0;
        this.lastTime = performance.now();
        this.resume();
        this.onReset?.();
        for (const listener of this.resetListeners) listener(this);
    }

    //
    // Call listener(emulator) after every reset, whoever asked for it.
    // @returns {Function} Unsubscribe
    //
    onMachineReset(listener) {
        this.resetListeners.add(listener);
        return () => this.resetListeners.delete(listener);
    }

    //
    // Reset and wait for BASIC READY. With fast, the boot runs at turbo speed
    // (about a tenth of a second) without touching the user's turbo setting;
    // a page that starts every program on a fresh machine needs that.
    //
    resetToBasic({ fast = false } = {}) {
        this.reset();
        this.fastBoot = fast;
        if (!this.running) this.start();
        return this.whenBasicReady();
    }

    beginBasicBoot(error = null) {
        for (const waiter of this.bootWaiters.splice(0)) {
            waiter.reject(new Error('BASIC startup was interrupted by a reset or cartridge change.'));
        }
        this.bootGeneration++;
        this.basicReady = false;
        this.bootFrames = 0;
        this.bootError = error;
    }

    whenBasicReady() {
        if (this.basicReady) return Promise.resolve();
        if (this.bootError) return Promise.reject(this.bootError);
        return new Promise((resolve, reject) => this.bootWaiters.push({ resolve, reject }));
    }

    checkBasicReady() {
        if (this.basicReady || this.bootError) return;
        if (++this.bootFrames > BASIC_BOOT_FRAME_LIMIT) {
            this.bootError = new Error('The C64 did not reach BASIC READY. Reset and try again.');
            for (const waiter of this.bootWaiters.splice(0)) waiter.reject(this.bootError);
            return;
        }

        // Only recognize the empty READY prompt of a fresh boot, never use
        // screen text to decide whether an arbitrary running program has ended.
        const peek = address => this.machine.peek(address);
        if (peek(0x2b) !== 1 || peek(0x2c) !== 8
            || peek(0x2d) !== 3 || peek(0x2e) !== 8) return;
        for (let address = 0x400; address <= 0x7e8 - BASIC_READY_CODES.length; address++) {
            if (!BASIC_READY_CODES.every((code, offset) => peek(address + offset) === code)) continue;
            this.basicReady = true;
            for (const waiter of this.bootWaiters.splice(0)) waiter.resolve();
            return;
        }
    }

    //
    // Start the emulator with optional audio
    //
    async start() {
        if (this.running) return;

        this.running = true;
        const generation = ++this.runGeneration;

        // Initialize audio if enabled without blocking the visual loop if the
        // browser suspends autoplay before a user gesture.
        if (this.audioEnabled) {
            await this.initAudio({ fromUserGesture: false });
        }
        if (!this.running || generation !== this.runGeneration) return;

        this.lastTime = performance.now();
        this.timeAccumulator = 0;
        this.loop();
    }

    //
    // Initialize Web Audio API for sound output (AudioWorklet with
    // ScriptProcessorNode fallback).
    //
    async initAudio({ fromUserGesture = true } = {}) {
        const generation = ++this.audioGeneration;
        try {
            this.audioContext = new (window.AudioContext || window.webkitAudioContext)({
                sampleRate: this.sampleRate
            });

            // The browser is free to ignore the requested rate (Safari always
            // uses the hardware rate), so resample the SID to whatever we got.
            if (this.audioContext.sampleRate !== this.sampleRate) {
                this.sampleRate = this.audioContext.sampleRate;
                this.machine.sampleRate = this.sampleRate;
                this.machine.sid.setSamplingParameters(
                    this.machine.clockFrequency,
                    SamplingMethod.DECIMATE,
                    this.sampleRate
                );
            }

            this.ringWrite = 0;
            this.ringRead = 0;
            this.audioRing.fill(0);

            // One frame's worth of samples, plus slack for rounding.
            const frameSamples = Math.ceil(this.sampleRate / 50) + 64;
            if (this.frameSamples.length < frameSamples) {
                this.frameSamples = new Int16Array(frameSamples);
            }

            let workletReady = false;
            if (this.audioContext.audioWorklet && typeof AudioWorkletNode === 'function') {
                try {
                    await this.audioContext.audioWorklet.addModule(this.workletUrl);
                    if (generation !== this.audioGeneration || !this.audioContext) return false;
                    const node = new AudioWorkletNode(this.audioContext, 'c64-audio-worklet');
                    node.connect(this.audioContext.destination);
                    this.audioProcessor = node;
                    this.useWorklet = true;
                    workletReady = true;
                } catch (workletError) {
                    if (generation !== this.audioGeneration || !this.audioContext) return false;
                    console.warn('AudioWorklet unavailable, falling back to ScriptProcessor:', workletError);
                }
            }

            if (!workletReady) {
                const bufferSize = 2048;
                this.audioProcessor = this.audioContext.createScriptProcessor(bufferSize, 0, 1);
                this.audioProcessor.onaudioprocess = (event) => {
                    this.drainAudio(event.outputBuffer.getChannelData(0));
                };
                this.audioProcessor.connect(this.audioContext.destination);
                this.useWorklet = false;
            }

            // Modern browsers start the AudioContext in 'suspended' state until
            // explicitly resumed. Await only on a user gesture; during initial
            // auto-start, kick off resume without stalling the video loop.
            if (this.audioContext.state === 'suspended') {
                const resuming = this.audioContext.resume();
                if (fromUserGesture) {
                    await resuming;
                } else {
                    resuming.catch(() => {});
                }
            }
            return generation === this.audioGeneration;
        } catch (e) {
            if (generation !== this.audioGeneration) return false;
            console.warn('Failed to initialize audio:', e);
            this.audioEnabled = false;
            // Otherwise runFrame keeps queueing SID writes nothing will retire.
            this.machine.audioEnabled = false;
            this.teardownAudio();
            return false;
        }
    }

    //
    // Copy one emulated frame's SID output into the audio buffer.
    // Audio produced while the ring is full is dropped rather than allowed to
    // overwrite samples the audio thread has not played yet.
    // @private
    //
    pushFrameAudio() {
        const count = this.machine.audioSamplesGenerated;
        if (count <= 0) return;

        if (this.useWorklet && this.audioProcessor?.port) {
            const floatSamples = new Float32Array(count);
            const src = this.frameSamples;
            for (let i = 0; i < count; i++) {
                floatSamples[i] = src[i] / 32768;
            }
            this.audioProcessor.port.postMessage(
                { type: 'samples', buffer: floatSamples.buffer },
                [floatSamples.buffer]
            );
            return;
        }

        const free = AUDIO_RING_SIZE - (this.ringWrite - this.ringRead);
        const toCopy = Math.min(count, free);

        for (let i = 0; i < toCopy; i++) {
            this.audioRing[(this.ringWrite + i) & AUDIO_RING_MASK] = this.frameSamples[i] / 32768;
        }
        this.ringWrite += toCopy;

        // Keep latency bounded by discarding audio the listener has not reached
        // yet, rather than letting the backlog grow up to the ring size.
        const lead = this.ringWrite - this.ringRead;
        if (lead > AUDIO_MAX_LEAD) {
            this.ringRead = this.ringWrite - AUDIO_MAX_LEAD;
        }
    }

    //
    // Fill a Web Audio output block from the ring buffer.
    // On underrun the last sample is held rather than dropping to zero, which
    // would produce an audible click on every gap.
    // @private
    //
    drainAudio(output) {
        const available = this.ringWrite - this.ringRead;
        const toCopy = Math.min(output.length, available);

        for (let i = 0; i < toCopy; i++) {
            output[i] = this.audioRing[(this.ringRead + i) & AUDIO_RING_MASK];
        }
        this.ringRead += toCopy;

        if (toCopy > 0) {
            this.lastSample = output[toCopy - 1];
        }
        for (let i = toCopy; i < output.length; i++) {
            this.lastSample *= 0.995;  // decay towards silence
            output[i] = this.lastSample;
        }
    }

    stop() {
        this.running = false;
        this.runGeneration++;
        if (this.animationId !== null) {
            cancelAnimationFrame(this.animationId);
            this.animationId = null;
        }
        this.cancelTyping();
        this.releaseAllKeys();
        this.disableKeyboard();
        for (const waiter of this.bootWaiters.splice(0)) {
            waiter.reject(new Error('Emulation stopped before BASIC was ready.'));
        }
        this.teardownAudio();
    }

    //
    // Disconnect and release the Web Audio graph
    // @private
    //
    teardownAudio() {
        this.audioGeneration++;
        if (this.audioProcessor) {
            if (this.audioProcessor.port) {
                this.audioProcessor.port.onmessage = null;
                this.audioProcessor.port.close?.();
            }
            if ('onaudioprocess' in this.audioProcessor) {
                this.audioProcessor.onaudioprocess = null;
            }
            try { this.audioProcessor.disconnect(); } catch {}
            this.audioProcessor = null;
        }
        this.useWorklet = false;
        if (this.audioContext) {
            if (this.audioContext.state !== 'closed') {
                this.audioContext.close().catch(error => {
                    console.warn('Failed to close audio:', error);
                });
            }
            this.audioContext = null;
        }
        this.ringWrite = 0;
        this.ringRead = 0;
        this.lastSample = 0;
    }

    //
    // Pause emulator execution (for debug stepping)
    // The emulator loop keeps running but doesn't execute CPU cycles
    //
    pause() {
        this.paused = true;
        this._needsRender = true;
        this.notifyStateChange();
    }

    //
    // Resume emulator execution after pausing
    //
    resume() {
        this.paused = false;
        this.notifyStateChange();
    }

    //
    // Check if emulator is paused
    //
    isPaused() {
        return this.paused;
    }

    //
    // Run frames as fast as the host allows instead of at 50Hz.
    //
    setTurbo(enabled) {
        this.turbo = !!enabled;
        this.timeAccumulator = 0;
        this.notifyStateChange();
    }

    //
    // Call listener(framesRun) after each display update that ran frames.
    // @returns {Function} Unsubscribe
    //
    onFrame(listener) {
        this.frameListeners.add(listener);
        return () => this.frameListeners.delete(listener);
    }

    //
    // Call listener(emulator) when pause or turbo changes.
    // @returns {Function} Unsubscribe
    //
    onStateChange(listener) {
        this.stateListeners.add(listener);
        return () => this.stateListeners.delete(listener);
    }

    notifyStateChange() {
        for (const listener of this.stateListeners) listener(this);
    }

    //
    // Enable audio output (lazy initialization)
    // Called when user unmutes - audio will start when SID is written to
    //
    async enableAudio() {
        if (this.audioEnabled) return this.audioProcessor !== null;

        this.audioEnabled = true;
        this.machine.audioEnabled = true;
        return this.initAudio();
    }

    //
    // Disable audio output
    //
    disableAudio() {
        if (!this.audioEnabled) return; // Already disabled

        this.audioEnabled = false;
        this.machine.audioEnabled = false;
        this.teardownAudio();
    }

    bindMuteButton(button, statusElement) {
        this.statusElement = statusElement;
        const update = () => {
            button.textContent = this.audioEnabled ? '\u{1f50a} SOUND' : '\u{1f507} MUTED';
            button.classList.toggle('muted', !this.audioEnabled);
            button.setAttribute('aria-pressed', String(this.audioEnabled));
        };
        update();
        button.addEventListener('click', async () => {
            button.disabled = true;
            statusElement.textContent = '';
            try {
                if (this.audioEnabled) {
                    this.disableAudio();
                } else if (!await this.enableAudio()) {
                    statusElement.textContent = 'Sound could not start. Check your audio device and try again.';
                }
            } finally {
                update();
                button.disabled = false;
            }
        });
    }

    breakExecution() {
        this.cancelTyping();
        // Force a CPU break (emulates RUN/STOP key behavior in software)
        this.machine.pressStop();
    }

    loop() {
        if (!this.running) return;

        const now = performance.now();
        let dt = now - this.lastTime;
        this.lastTime = now;

        // Cap dt to prevent spiral of death if tab is backgrounded
        if (dt > 100) dt = 100;

        // If paused (debug stepping mode), render once on pause/step instead
        // of re-blitting 417 KB at 60 FPS while nothing changes.
        if (this.paused) {
            if (this._needsRender) {
                this._needsRender = false;
                this.render();
            }
            this.animationId = requestAnimationFrame(this._loopBound);
            return;
        }

        let framesRun = 0;
        const warping = this.turbo
            || (this.fastBoot && !this.basicReady && !this.bootError)
            || !!this.autoWarp?.();
        if (warping) {
            const deadline = now + TURBO_BUDGET_MS;
            do {
                this.runOneFrame(true);
                framesRun++;
            } while (framesRun < TURBO_MAX_FRAMES && performance.now() < deadline);
            this.timeAccumulator = 0;
        } else {
            this.timeAccumulator += dt;
            // PAL runs 50.125 frames a second, NTSC 59.826.
            const frameTime = 1000 / (this.machine.frameRate ?? PAL_FRAME_RATE);

            while (this.timeAccumulator >= frameTime) {
                this.runOneFrame(false);
                this.timeAccumulator -= frameTime;
                framesRun++;

                // Don't run too many frames in one go to keep UI responsive
                if (framesRun > 5) {
                    this.timeAccumulator = 0;
                    break;
                }
            }
        }

        // Render if we updated the state
        if (framesRun > 0) {
            this.render();
            for (const listener of this.frameListeners) {
                try {
                    listener(framesRun);
                } catch (error) {
                    console.error('Frame listener failed:', error);
                }
            }
        }

        // Every deferred key has now been held through a full frame, so the
        // KERNAL's scan has had a chance to see it.
        if (framesRun > 0 && this.pendingReleases.length > 0) {
            const released = this.pendingReleases.splice(0);
            for (const held of released) {
                this.updateMatrixKey(held.row, held.col);
            }
            this.updateShiftKey();
        }
        if (framesRun > 0 && this.pendingJoystickReleases.length > 0) {
            this.pendingJoystickReleases.length = 0;
            this.refreshJoystick(this.activeJoystick);
        }

        this.animationId = requestAnimationFrame(this._loopBound);
    }

    //
    // Run one emulated frame, feeding its SID output to Web Audio when sound
    // is on (skipped while warping, when excess audio would just be dropped).
    // Nothing else may clock the SID (see machine.runFrame).
    // @private
    //
    runOneFrame(warping = false) {
        if (!warping && this.audioEnabled && this.audioProcessor) {
            this.machine.runFrame(this.frameSamples);
            this.pushFrameAudio();
        } else {
            this.machine.runFrame();
        }
        this.frame++;
        this.checkBasicReady();
    }

    render() {
        this.vicRenderer.render(this.ctx, this.machine.vic);
    }

    // Non-destructively redraw the canvas from current VIC registers and RAM
    // (used when single-stepping so writes like STA $D020 appear immediately).
    renderLive() {
        if (typeof this.vicRenderer.renderSnapshot === 'function' && this.machine.io) {
            this.vicRenderer.renderSnapshot(this.ctx, this.machine);
        } else {
            this.render();
        }
    }

    enableKeyboard() {
        if (this.keyboardEnabled) return;
        this.keyboardEnabled = true;
        const onKeyDown = event => this.handleKeyPress(event);
        const onKeyUp = event => this.handleKeyRelease(event);
        const onBlur = () => this.releaseAllKeys();
        this._keyboardListeners = { onKeyDown, onKeyUp, onBlur };
        document.addEventListener('keydown', onKeyDown);
        document.addEventListener('keyup', onKeyUp);
        this.canvas.addEventListener('blur', onBlur);
        window.addEventListener('blur', onBlur);
    }

    disableKeyboard() {
        if (!this.keyboardEnabled || !this._keyboardListeners) return;
        const { onKeyDown, onKeyUp, onBlur } = this._keyboardListeners;
        document.removeEventListener?.('keydown', onKeyDown);
        document.removeEventListener?.('keyup', onKeyUp);
        this.canvas.removeEventListener?.('blur', onBlur);
        window.removeEventListener?.('blur', onBlur);
        this._keyboardListeners = null;
        this.keyboardEnabled = false;
    }

    handleKeyPress(e) {
        if (e.defaultPrevented || e.isComposing || e.metaKey) return;
        if (e.target !== this.canvas && e.target?.closest(
            'input, textarea, select, button, summary, a, [contenteditable]:not([contenteditable="false"])'
        )) return;
        // Ctrl+V stays a browser paste, which the page types into the C64.
        if (e.ctrlKey && (e.key === 'v' || e.key === 'V')) return;

        // event.key can change between keydown and keyup when Shift is released.
        const keyId = e.code || e.key;
        // In joystick mode the joystick keys move the stick instead.
        if (this.activeJoystick > 0) {
            const buttons = JOYSTICK_CODES[e.code] ?? JOYSTICK_KEYS[e.key];
            if (buttons) {
                if (!this.heldJoystickKeys.has(keyId)) {
                    this.heldJoystickKeys.set(keyId, { buttons, frame: this.frame });
                    this.refreshJoystick(this.activeJoystick);
                }
                e.preventDefault();
                return;
            }
        }

        // RESTORE is not in the keyboard matrix: it pulls the NMI line.
        if (e.key === 'PageUp') {
            if (!e.repeat) this.machine.pressRestore?.();
            e.preventDefault();
            return;
        }

        if (e.key === 'Shift') {
            this.heldShiftKeys.add(keyId);
            this.physicalShift = true;
            this.updateShiftKey();
            e.preventDefault();
            return;
        }

        const mapped = lookupKey(e.key);
        if (!mapped) return;
        e.preventDefault();

        // The OS repeats keydown while a key is held. Ignore the repeats: the
        // C64's own repeat comes from the KERNAL scanning the held matrix, and
        // re-recording the press would keep pushing the release frame forward.
        if (this.heldKeys.has(keyId)) return;

        // AltGr's own keydowns arrived first and are holding CTRL and C=.
        if (isAltGrCharacter(e)) {
            this.liftKey(...KEY_MATRIX.Control);
            this.liftKey(...KEY_MATRIX.Alt);
        }

        this.heldKeys.set(keyId, { ...mapped, frame: this.frame });
        this.machine.setKey(mapped.row, mapped.col, true);
        this.updateShiftKey();
    }

    //
    // Handle key release events
    //
    handleKeyRelease(e) {
        const keyId = e.code || e.key;
        const joystickKey = this.heldJoystickKeys.get(keyId);
        if (joystickKey) {
            this.heldJoystickKeys.delete(keyId);
            if (joystickKey.frame === this.frame) this.pendingJoystickReleases.push(joystickKey);
            this.refreshJoystick(this.activeJoystick);
            e.preventDefault();
            return;
        }

        if (this.heldShiftKeys.delete(keyId)) {
            this.physicalShift = this.heldShiftKeys.size > 0;
            this.updateShiftKey();
            e.preventDefault();
            return;
        }

        const held = this.heldKeys.get(keyId);
        if (!held) return;
        this.heldKeys.delete(keyId);
        e.preventDefault();

        // The KERNAL only scans the matrix once per frame. A keypress that both
        // starts and ends inside the same frame would never be seen, so defer
        // its release until at least one frame has run with the key down.
        if (held.frame === this.frame) {
            this.pendingReleases.push(held);
        } else {
            this.updateMatrixKey(held.row, held.col);
        }
        this.updateShiftKey();
    }

    // Let go of a matrix key, whichever host keys are holding it.
    liftKey(row, col) {
        for (const [id, held] of this.heldKeys) {
            if (held.row === row && held.col === col) this.heldKeys.delete(id);
        }
        this.pendingReleases = this.pendingReleases
            .filter(held => held.row !== row || held.col !== col);
        this.updateMatrixKey(row, col);
    }

    updateMatrixKey(row, col) {
        const down = [...this.heldKeys.values(), ...this.pendingReleases]
            .some(held => held.row === row && held.col === col);
        this.machine.setKey(row, col, down);
    }

    //
    // Drive the C64's SHIFT key. A held key can demand SHIFT (C64 shifted
    // punctuation), forbid it (a C64 unshifted key the PC can only reach with
    // shift, like `*`), or defer to whatever the user is physically holding.
    // Keys awaiting a deferred release still count, so SHIFT cannot drop before
    // the KERNAL has scanned them.
    // @private
    //
    updateShiftKey() {
        let required = null;
        for (const held of [...this.heldKeys.values(), ...this.pendingReleases]) {
            if (held.shift === 'on') { required = true; break; }
            if (held.shift === 'off') required = false;
        }
        const down = required === null ? this.physicalShift : required;
        this.machine.setKey(SHIFT_KEY[0], SHIFT_KEY[1], down);
    }

    //
    // Release every held key. Called when the page loses focus so that keys
    // held during an alt-tab do not stay down in the emulated machine.
    //
    releaseAllKeys() {
        this.machine.releaseAllKeys();
        this.heldKeys.clear();
        this.heldShiftKeys.clear();
        this.heldJoystickKeys.clear();
        this.pendingJoystickReleases.length = 0;
        this.pendingReleases.length = 0;
        this.physicalShift = false;
        this.refreshJoystick(1);
        this.refreshJoystick(2);
    }

    //
    // Show a port the stick the C64 should see: the keyboard's, when it is
    // the active joystick, combined with a gamepad's. Releases awaiting their
    // frame still count, as for keys.
    // @param {number} port - 1 or 2 (0 does nothing)
    //
    refreshJoystick(port) {
        if (port !== 1 && port !== 2) return;
        const keys = port === this.activeJoystick
            ? [...this.heldJoystickKeys.values(), ...this.pendingJoystickReleases] : [];
        const pad = this.gamepadJoysticks[port];
        for (const button of JOYSTICK_BUTTONS) {
            const pressed = pad[button] === true || keys.some(held => held.buttons.includes(button));
            this.machine.setJoystickButton(port, button, pressed);
        }
    }

    //
    // A gamepad's stick and fire buttons, as a joystick in a port.
    // @param {number} port - 1 or 2
    // @param {{up, down, left, right, fire}} state
    //
    setGamepadJoystick(port, state) {
        if (port !== 1 && port !== 2) return;
        this.gamepadJoysticks[port] = { ...state };
        this.refreshJoystick(port);
    }

    //
    // Press or release a key for the visitor (the on-screen key strip, a
    // gamepad button). It shares the PC keyboard's bookkeeping, so the same
    // SHIFT resolution and frame-deferred release apply.
    // @param {string} name - A VIRTUAL_KEYS name such as 'RUNSTOP' or 'F1'
    // @param {boolean} pressed
    //
    pressVirtualKey(name, pressed) {
        const key = VIRTUAL_KEYS[name];
        if (!key) return;
        const id = `virtual:${name}`;
        if (pressed) {
            if (this.heldKeys.has(id)) return;
            const [row, col, shift] = key;
            this.heldKeys.set(id, { row, col, shift, frame: this.frame });
            this.machine.setKey(row, col, true);
        } else {
            const held = this.heldKeys.get(id);
            if (!held) return;
            this.heldKeys.delete(id);
            if (held.frame === this.frame) this.pendingReleases.push(held);
            else this.updateMatrixKey(held.row, held.col);
        }
        this.updateShiftKey();
    }

    //
    // Enable joystick mode (arrow keys + space control joystick)
    // @param {number} port - Joystick port (1 or 2), or 0 to disable
    //
    setActiveJoystick(port) {
        this.releaseAllKeys();
        this.activeJoystick = port;
    }

    //
    // Type text into the machine programmatically.
    //
    // This injects PETSCII straight into the KERNAL keyboard buffer rather than
    // going through the matrix, so it cannot collide with keys the user is
    // physically holding and needs no press/release timing.
    //
    typeText(t, { lineDelay = 70 } = {}) {
        for (const ch of t) {
            if (ch === '\r') continue;  // CR/LF pairs are handled by the LF
            const code = ch === '\n' ? 13 : petsciiForTyping(ch);
            if (code === null) continue;
            this.typingQueue.push({ code, delay: ch === '\n' ? lineDelay : 30 });
        }
        if (this.typingTimer !== null || this.typingQueue.length === 0) return;
        const typeNext = () => {
            this.typingTimer = null;
            if (this.typingQueue.length === 0) return;
            // A busy C64 (storing a long line, running a command) stops
            // emptying the buffer; wait for room rather than drop keys.
            if (this.machine.ram[0xC6] >= KEYBOARD_BUFFER_SIZE) {
                this.typingTimer = setTimeout(typeNext, 20);
                return;
            }
            const next = this.typingQueue.shift();
            this.machine.addKey(next.code);
            this.typingTimer = setTimeout(typeNext, next.delay);
        };
        this.typingTimer = setTimeout(typeNext, 0);
    }

    cancelTyping() {
        if (this.typingTimer !== null) clearTimeout(this.typingTimer);
        this.typingTimer = null;
        this.typingQueue.length = 0;
    }

    snapshot() {
        const machine = this.machine;
        const cpu = machine.cpu;
        const vic = machine.vic;
        return {
            ram: Array.from(machine.ram),
            io: machine.io ? Array.from(machine.io) : null,
            cpu: {
                A: cpu.A,
                X: cpu.X,
                Y: cpu.Y,
                SP: cpu.SP,
                PC: cpu.PC,
                P: cpu.P,
                cycles: cpu.cycles,
                halted: cpu.halted,
                irqPending: cpu.irqPending,
                nmiPending: cpu.nmiPending,
                irqDelay: cpu.irqDelay
            },
            vic: vic ? {
                rasterCompare: vic.rasterCompare,
                irqEnable: vic.irqEnable,
                irqStatus: vic.irqStatus,
                rasterCycle: vic.rasterCycle,
                lastRasterLine: vic.lastRasterLine,
                drawnLine: vic.drawnLine,
                badLineStunned: vic.badLineStunned
            } : null,
            cia1: machine.cia1 ? { ...machine.cia1 } : null,
            cia2: machine.cia2 ? { ...machine.cia2 } : null,
            mainsCycles: machine.mainsCycles,
            frame: this.frame
        };
    }

    restore(state) {
        if (!state || !state.ram || !state.cpu) return;
        try {
            const machine = this.machine;
            const r = state.ram;
            if (r.length === 65536) {
                machine.ram.set(r);
            }
            if (state.io && machine.io && state.io.length === machine.io.length) {
                machine.io.set(state.io);
            }
            // Handle both old and new property names
            const cpu = machine.cpu;
            cpu.A = state.cpu.A ?? state.cpu.a ?? 0;
            cpu.X = state.cpu.X ?? state.cpu.x ?? 0;
            cpu.Y = state.cpu.Y ?? state.cpu.y ?? 0;
            cpu.SP = state.cpu.SP ?? state.cpu.sp ?? 0xff;
            cpu.PC = state.cpu.PC ?? state.cpu.pc ?? 0;
            cpu.P = state.cpu.P ?? state.cpu.status ?? 0x24;
            if (state.cpu.cycles !== undefined) cpu.cycles = state.cpu.cycles;
            if (state.cpu.halted !== undefined) cpu.halted = state.cpu.halted;
            if (state.cpu.irqPending !== undefined) cpu.irqPending = state.cpu.irqPending;
            if (state.cpu.nmiPending !== undefined) cpu.nmiPending = state.cpu.nmiPending;
            if (state.cpu.irqDelay !== undefined) cpu.irqDelay = state.cpu.irqDelay;
            if (state.vic && machine.vic) {
                Object.assign(machine.vic, state.vic);
            }
            if (state.cia1 && machine.cia1) Object.assign(machine.cia1, state.cia1);
            if (state.cia2 && machine.cia2) Object.assign(machine.cia2, state.cia2);
            if (state.mainsCycles !== undefined) machine.mainsCycles = state.mainsCycles;
            machine.updateMemoryMap?.();
            this.frame = state.frame || 0;
            this._needsRender = true;
        } catch (e) {
            console.warn('Failed to restore C64 state', e);
        }
    }

    //
    // Load a PRG file into memory
    //
    // A BASIC program (loaded at the start of BASIC text) is RUN, as an
    // autostarting emulator would; machine code is left for the user to SYS.
    //
    // @param {Uint8Array} data - The PRG file data (with 2-byte load address header)
    // @param {string} [filename] - Optional filename for logging
    // @returns {Promise<{loadAddress: number, endAddress: number, basic: boolean}>}
    //
    async loadPrgFile(data, filename = 'program.prg') {
        if (data.length < 3) {
            throw new Error('PRG file must contain a load address and program data.');
        }
        const generation = this.bootGeneration;
        await this.whenBasicReady();
        if (generation !== this.bootGeneration) throw new Error('Program loading was interrupted by reset.');

        const program = this.machine.loadProgram(data);
        const hex = value => '$' + value.toString(16).padStart(4, '0');
        console.log(`Loaded ${filename}: ${hex(program.loadAddress)}-${hex(program.endAddress - 1)} (${data.length - 2} bytes)`);

        if (program.basic) {
            // "RUN" and RETURN fit the 10-key KERNAL buffer, so no timed typing is needed.
            this.cancelTyping();
            for (const ch of 'RUN\r') this.machine.addKey(ch.charCodeAt(0));
        }
        return program;
    }

    //
    // Load a CRT cartridge file and reset the machine
    //
    // @param {Uint8Array} data - The CRT file data
    // @param {string} [filename] - Optional filename for logging
    //
    loadCrtFile(data, _filename = 'cartridge.crt') {
        this.machine.loadCrt(data);
        this.reset({ keepCartridge: true });
    }
}