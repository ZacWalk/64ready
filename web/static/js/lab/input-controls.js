//
// @fileoverview The controls under the C64 screen for the visitor's keyboard,
// joysticks and the keys a PC keyboard lacks
// @module lab/input-controls
//
// - Keys: shows whether typing goes to the C64 or to the editor, and moves it.
//   The C64 gets the keyboard while its screen has focus (emulator.js ignores
//   keys aimed at page controls); Esc in an editor hands it back.
// - Joystick: Off, port 1 or port 2. Each mode keeps its own choice for the
//   visit, so the GAMES and LOAD modes play with a joystick in port 2 while
//   BASIC types.
// - The key strip presses C64 keys the PC keyboard has no place for, and
//   RUN/STOP+RESTORE together, which a mouse cannot hold at once.
// - Gamepads: the first is the chosen joystick (port 2 when the keyboard has
//   none), a second the other port. Spare buttons press the keys games ask
//   for: X SPACE, Y RETURN, Start F1, Back/Select RUN/STOP.
//

const DEFAULT_JOYSTICKS = { basic: 0, asm: 0, games: 2, load: 2 };

// How long a tapped key is held, in emulated frames' worth of milliseconds:
// longer than the KERNAL's 1/60 s scan, short enough not to repeat.
const TAP_MS = 80;
// RUN/STOP must already be down when RESTORE's NMI arrives.
const STOP_RESTORE_LEAD_MS = 60;
const STOP_RESTORE_HOLD_MS = 200;

// Standard gamepad layout (https://w3c.github.io/gamepad/#remapping).
const PAD_FIRE = [0, 1];
const PAD_KEYS = { 2: 'SPACE', 3: 'RETURN', 9: 'F1', 8: 'RUNSTOP' };
const PAD_DPAD = { up: 12, down: 13, left: 14, right: 15 };
const STICK_THRESHOLD = 0.5;

//
// @param {C64Emulator} emulator
// @param {Object} elements
// @param {HTMLElement} elements.deck - Holds the [data-key-target],
//   [data-joystick] and [data-c64-key] buttons
// @param {HTMLElement} elements.hint - One line describing the controls
// @param {HTMLElement} elements.screenHint - Shown over the screen when it
//   does not have the keyboard
// @param {Function} activeEditor - () => the current mode's CodeEditor, or null
//
export function attachInputControls(emulator, { deck, hint, screenHint }, activeEditor,
    { win = window, nav = navigator } = {}) {
    const canvas = emulator.canvas;
    let mode = 'basic';
    const joysticks = { ...DEFAULT_JOYSTICKS };

    const focusScreen = () => canvas.focus({ preventScroll: true });

    // ---- Where typing goes ----
    const targetButtons = [...deck.querySelectorAll('[data-key-target]')];
    const showTarget = () => {
        const active = win.document.activeElement;
        const editor = activeEditor();
        const onC64 = active === canvas;
        const onEditor = !!editor && active === editor.textarea;
        for (const button of targetButtons) {
            const target = button.dataset.keyTarget;
            button.setAttribute('aria-pressed', String(target === 'c64' ? onC64 : onEditor));
            if (target === 'editor') button.disabled = !editor;
        }
        if (screenHint) screenHint.hidden = onC64;
    };
    for (const button of targetButtons) {
        // Keep focus where it is until the click decides where it goes.
        button.addEventListener('pointerdown', event => event.preventDefault());
        button.addEventListener('click', () => {
            if (button.dataset.keyTarget === 'c64') focusScreen();
            else activeEditor()?.focus();
            showTarget();
        });
    }
    screenHint?.addEventListener('click', () => {
        focusScreen();
        showTarget();
    });
    win.document.addEventListener('focusin', showTarget);
    win.document.addEventListener('focusout', () => setTimeout(showTarget, 0));

    // ---- Joystick ----
    const joystickButtons = [...deck.querySelectorAll('[data-joystick]')];
    const showJoystick = () => {
        for (const button of joystickButtons) {
            button.setAttribute('aria-pressed', String(Number(button.dataset.joystick) === emulator.activeJoystick));
        }
        describe();
    };
    const useJoystick = port => {
        if (emulator.activeJoystick !== port) emulator.setActiveJoystick(port);
        refreshPads();
        showJoystick();
    };
    for (const button of joystickButtons) {
        button.addEventListener('pointerdown', event => event.preventDefault());
        button.addEventListener('click', () => {
            const port = Number(button.dataset.joystick);
            joysticks[mode] = port;
            useJoystick(port);
            // A joystick is for playing: give the keys to the screen.
            if (port) focusScreen();
        });
    }

    // ---- The key strip ----
    const timers = new Set();
    const later = (ms, action) => {
        const id = setTimeout(() => {
            timers.delete(id);
            action();
        }, ms);
        timers.add(id);
    };
    const press = name => {
        if (name === 'RESTORE') {
            emulator.machine.pressRestore?.();
        } else if (name === 'STOP_RESTORE') {
            emulator.pressVirtualKey('RUNSTOP', true);
            later(STOP_RESTORE_LEAD_MS, () => emulator.machine.pressRestore?.());
            later(STOP_RESTORE_HOLD_MS, () => emulator.pressVirtualKey('RUNSTOP', false));
        } else {
            emulator.pressVirtualKey(name, true);
        }
    };
    const release = name => {
        if (name !== 'RESTORE' && name !== 'STOP_RESTORE') emulator.pressVirtualKey(name, false);
    };
    for (const button of deck.querySelectorAll('[data-c64-key]')) {
        const name = button.dataset.c64Key;
        let held = false;
        button.addEventListener('pointerdown', event => {
            // The keyboard stays with the screen while keys are clicked.
            event.preventDefault();
            button.setPointerCapture?.(event.pointerId);
            held = true;
            press(name);
        });
        const lift = () => {
            if (!held) return;
            held = false;
            release(name);
        };
        button.addEventListener('pointerup', lift);
        button.addEventListener('pointercancel', lift);
        button.addEventListener('lostpointercapture', lift);
        // Enter or Space on a focused button: a tap.
        button.addEventListener('click', event => {
            if (event.detail !== 0) return;
            press(name);
            later(TAP_MS, () => release(name));
        });
    }

    // ---- Gamepads ----
    const pads = new Map();  // gamepad index -> { port, keys: Set }
    const padPorts = () => {
        const first = emulator.activeJoystick || 2;
        return [first, first === 1 ? 2 : 1];
    };
    const connectedPads = () => {
        const list = nav.getGamepads?.();
        if (!list) return [];
        const active = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i]) active.push(list[i]);
        }
        return active;
    };
    const hasConnectedPad = () => {
        const list = nav.getGamepads?.();
        if (!list) return false;
        for (let i = 0; i < list.length; i++) {
            if (list[i]) return true;
        }
        return false;
    };
    function refreshPads() {
        const ports = padPorts();
        const used = new Set();
        connectedPads().forEach((pad, order) => {
            const state = pads.get(pad.index);
            const port = ports[order] ?? null;
            if (state && state.port !== port) {
                emulator.setGamepadJoystick(state.port, {});
                state.port = port;
            }
            if (port) used.add(port);
        });
        for (const port of [1, 2]) if (!used.has(port)) emulator.setGamepadJoystick(port, {});
    }
    function pollPads() {
        const ports = padPorts();
        connectedPads().forEach((pad, order) => {
            let state = pads.get(pad.index);
            if (!state) {
                state = { port: ports[order] ?? null, keys: new Set(), lastMask: -1 };
                pads.set(pad.index, state);
            }
            const pressed = index => pad.buttons[index]?.pressed === true;
            const [x = 0, y = 0] = pad.axes;
            const up = pressed(PAD_DPAD.up) || y < -STICK_THRESHOLD;
            const down = pressed(PAD_DPAD.down) || y > STICK_THRESHOLD;
            const left = pressed(PAD_DPAD.left) || x < -STICK_THRESHOLD;
            const right = pressed(PAD_DPAD.right) || x > STICK_THRESHOLD;
            const fire = PAD_FIRE.some(pressed);
            const mask = (up ? 1 : 0) | (down ? 2 : 0) | (left ? 4 : 0) | (right ? 8 : 0) | (fire ? 16 : 0);
            if (state.port && mask !== state.lastMask) {
                state.lastMask = mask;
                emulator.setGamepadJoystick(state.port, { up, down, left, right, fire });
            }
            for (const [index, key] of Object.entries(PAD_KEYS)) {
                const downKey = pressed(Number(index));
                if (downKey && !state.keys.has(key)) {
                    state.keys.add(key);
                    emulator.pressVirtualKey(key, true);
                } else if (!downKey && state.keys.has(key)) {
                    state.keys.delete(key);
                    emulator.pressVirtualKey(key, false);
                }
            }
        });
    }
    win.addEventListener('gamepadconnected', () => {
        refreshPads();
        describe();
    });
    win.addEventListener('gamepaddisconnected', event => {
        const state = pads.get(event.gamepad.index);
        if (state) {
            if (state.port) emulator.setGamepadJoystick(state.port, {});
            for (const key of state.keys) emulator.pressVirtualKey(key, false);
            pads.delete(event.gamepad.index);
        }
        refreshPads();
        describe();
    });
    emulator.onFrame(() => {
        if (pads.size || hasConnectedPad()) pollPads();
    });

    // ---- The one-line description ----
    function describe() {
        const port = emulator.activeJoystick;
        const parts = [port
            ? `Joystick ${port}: arrow keys or number pad, Space or 0 fires. Other keys type on the C64.`
            : 'Your keyboard is the C64\'s: Esc is RUN/STOP, Home is CLR/HOME, Alt is C=, Page Up is RESTORE.'];
        const count = connectedPads().length;
        if (count) {
            const ports = padPorts();
            parts.push(`🎮 ${count === 1 ? `Gamepad: joystick ${ports[0]}` : `Gamepads: joysticks ${ports[0]} and ${ports[1]}`}; ` +
                'X is SPACE, Y RETURN, Start F1, Back RUN/STOP.');
        }
        if (hint) hint.textContent = parts.join(' ');
    }

    showTarget();
    showJoystick();

    return {
        focusScreen,
        //
        // Apply a mode's joystick choice; called when the mode changes.
        //
        setMode(next) {
            mode = next;
            useJoystick(joysticks[mode] ?? 0);
            showTarget();
        },
        // The keyboard joystick a mode asks for, if the visitor has not chosen.
        joystickFor: name => joysticks[name] ?? 0,
        refresh: showTarget
    };
}
