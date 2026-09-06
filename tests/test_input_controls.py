"""The controls under the screen: joysticks, the C64's own keys and gamepads."""

import pytest

from tests.test_utils import (
    JS_STATIC_DIR,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)


@pytest.fixture
def controls():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["lab/input-controls.js"], JS_STATIC_DIR)
    ctx.eval(
        r"""
        var timers = [];
        var setTimeout = (callback, ms) => { timers.push({ callback, ms }); return timers.length; };
        function runTimers() {
            timers.sort((a, b) => a.ms - b.ms);
            for (const timer of timers.splice(0)) timer.callback();
        }
        function button(data) {
            return {
                dataset: data, attributes: {}, listeners: {}, disabled: false,
                setAttribute(name, value) { this.attributes[name] = value; },
                addEventListener(name, listener) { (this.listeners[name] ||= []).push(listener); },
                fire(name, event = {}) {
                    for (const listener of this.listeners[name] ?? []) {
                        listener({ preventDefault() {}, pointerId: 1, detail: 1, ...event });
                    }
                }
            };
        }
        var buttons = {
            '[data-key-target]': [button({ keyTarget: 'c64' }), button({ keyTarget: 'editor' })],
            '[data-joystick]': [0, 1, 2].map(port => button({ joystick: String(port) })),
            '[data-c64-key]': ['STOP_RESTORE', 'F1'].map(key => button({ c64Key: key }))
        };
        var calls = [];
        var frameListeners = [];
        var emulator = {
            activeJoystick: 0,
            canvas: { focus() { calls.push('focus'); } },
            machine: { pressRestore() { calls.push('restore'); } },
            setActiveJoystick(port) { this.activeJoystick = port; },
            pressVirtualKey(name, pressed) { calls.push(`${name}:${pressed}`); },
            setGamepadJoystick(port, state) { calls.push(`pad${port}:${JSON.stringify(state)}`); },
            onFrame(listener) { frameListeners.push(listener); }
        };
        var pads = [];
        var win = {
            document: { activeElement: null, addEventListener() {} },
            addEventListener() {}
        };
        var nav = { getGamepads: () => pads };
        var controls = attachInputControls(
            emulator,
            { deck: { querySelectorAll: selector => buttons[selector] }, hint: { textContent: '' } },
            () => null,
            { win, nav }
        );
        """
    )
    return ctx


def test_each_mode_keeps_its_own_joystick(controls):
    ctx = controls
    ctx.eval("controls.setMode('games');")
    assert ctx.eval("emulator.activeJoystick") == 2
    ctx.eval("controls.setMode('basic');")
    assert ctx.eval("emulator.activeJoystick") == 0
    # Choosing port 1 in BASIC is remembered for BASIC only.
    ctx.eval("buttons['[data-joystick]'][1].fire('click');")
    ctx.eval("controls.setMode('asm');")
    assert ctx.eval("emulator.activeJoystick") == 0
    ctx.eval("controls.setMode('basic');")
    assert ctx.eval("emulator.activeJoystick") == 1


def test_stop_and_restore_hold_run_stop_while_restore_strikes(controls):
    ctx = controls
    ctx.eval("buttons['[data-c64-key]'][0].fire('pointerdown'); runTimers();")
    assert eval_json(ctx, "calls") == ["RUNSTOP:true", "restore", "RUNSTOP:false"]


def test_a_key_strip_button_is_held_while_the_pointer_is_down(controls):
    ctx = controls
    ctx.eval("var f1 = buttons['[data-c64-key]'][1]; f1.fire('pointerdown');")
    assert eval_json(ctx, "calls") == ["F1:true"]
    ctx.eval("f1.fire('pointerup');")
    assert eval_json(ctx, "calls") == ["F1:true", "F1:false"]


def test_a_gamepad_moves_the_chosen_joystick_and_presses_keys(controls):
    ctx = controls
    calls = eval_json(
        ctx,
        """(() => {
            controls.setMode('games');
            const pressed = index => ({ pressed: index === 0 || index === 2 });
            pads = [{ index: 0, axes: [0, -1], buttons: Array.from({ length: 16 }, (_, i) => pressed(i)) }];
            calls.length = 0;
            for (const listener of frameListeners) listener(1);
            return calls;
        })()""",
    )
    assert (
        'pad2:{"up":true,"down":false,"left":false,"right":false,"fire":true}' in calls
    )
    assert "SPACE:true" in calls
