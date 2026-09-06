"""The unified, mode-responsive monitor dock under the C64 screen."""

import pytest

from tests.test_utils import JS_STATIC_DIR, create_mini_racer_context, eval_json, load_js_modules


@pytest.fixture
def dock_context():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["lab/monitor-dock.js"], JS_STATIC_DIR)
    ctx.eval(
        """
        function fakeTab(name) {
            return {
                dataset: { monitorTab: name },
                attributes: {},
                listeners: {},
                tabIndex: -1,
                focused: false,
                setAttribute(k, v) { this.attributes[k] = v; },
                addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); },
                click() { for (const fn of this.listeners.click || []) fn({}); },
                focus() { this.focused = true; },
                press(key) {
                    const event = { key, prevented: false, preventDefault() { this.prevented = true; } };
                    for (const fn of this.listeners.keydown || []) fn(event);
                    return event;
                }
            };
        }
        function makeDock({ compact = false } = {}) {
            const frame = { dataset: {} };
            const tabs = ['off', 'basic', 'cpu', 'screen'].map(fakeTab);
            const dockEl = { querySelectorAll: () => tabs };
            const seen = [];
            const dock = attachMonitorDock({
                frame,
                dock: dockEl,
                compact,
                onChange: (monitor, info) => seen.push({ monitor, mode: info.mode })
            });
            return { frame, tabs, dock, seen };
        }
        """
    )
    return ctx


def test_each_mode_opens_its_own_default_monitor(dock_context):
    result = eval_json(
        dock_context,
        """(() => {
            const { frame, dock } = makeDock();
            const got = { basic: frame.dataset.monitor };
            for (const mode of ['asm', 'games', 'load', 'basic']) {
                dock.setMode(mode);
                got[mode] = frame.dataset.monitor;
            }
            return got;
        })()""",
    )
    assert result == {"basic": "basic", "asm": "cpu", "games": "off", "load": "off"}


def test_user_monitor_choices_are_remembered_per_mode(dock_context):
    result = eval_json(
        dock_context,
        """(() => {
            const { frame, tabs, dock } = makeDock();
            dock.setMode('games');
            const defaultGames = frame.dataset.monitor;
            tabs[2].click(); // cpu
            const chosenGames = frame.dataset.monitor;
            dock.setMode('basic');
            const backToBasic = frame.dataset.monitor;
            dock.setMode('games');
            const rememberedGames = frame.dataset.monitor;
            return { defaultGames, chosenGames, backToBasic, rememberedGames };
        })()""",
    )
    assert result == {
        "defaultGames": "off",
        "chosenGames": "cpu",
        "backToBasic": "basic",
        "rememberedGames": "cpu",
    }


def test_compact_viewport_starts_every_mode_off_until_opened(dock_context):
    result = eval_json(
        dock_context,
        """(() => {
            const { frame, dock } = makeDock({ compact: true });
            const initial = frame.dataset.monitor;
            dock.setMode('asm');
            const asmInitial = frame.dataset.monitor;
            dock.open('cpu');
            const afterStep = frame.dataset.monitor;
            dock.setMode('games');
            const gamesInitial = frame.dataset.monitor;
            dock.setMode('asm');
            const asmRemembered = frame.dataset.monitor;
            return { initial, asmInitial, afterStep, gamesInitial, asmRemembered };
        })()""",
    )
    assert result == {
        "initial": "off",
        "asmInitial": "off",
        "afterStep": "cpu",
        "gamesInitial": "off",
        "asmRemembered": "cpu",
    }


def test_monitor_tabs_support_keyboard_navigation(dock_context):
    result = eval_json(
        dock_context,
        """(() => {
            const { frame, tabs } = makeDock();
            tabs[1].press('ArrowRight');
            const focusedCpu = tabs[2].focused;
            tabs[2].press('Enter');
            const selected = frame.dataset.monitor;
            const aria = tabs.map(t => t.attributes['aria-selected']);
            return { focusedCpu, selected, aria };
        })()""",
    )
    assert result == {
        "focusedCpu": True,
        "selected": "cpu",
        "aria": ["false", "false", "true", "false"],
    }


def test_fullscreen_monitor_hide_show_and_close_buttons():
    ctx = create_mini_racer_context()
    ctx.eval(
        """
        var rom_chars = new Uint8Array(4096);
        var PALETTE = new Uint32Array(16);
        var MODE_STANDARD_BITMAP = 1, MODE_MULTICOLOR_BITMAP = 2, MODE_EXTENDED_BACKGROUND = 3;
        var expandControlCodes = text => text;
        var downloadBlob = () => {};
        var storage = { get: () => null, set() {} };
        function fakeEl(name) {
            const classes = new Set();
            return {
                name, textContent: '', title: '', hidden: false, dataset: {},
                attributes: {}, listeners: {}, children: [], focused: 0,
                classList: {
                    add(c) { classes.add(c); },
                    remove(c) { classes.delete(c); },
                    contains(c) { return classes.has(c); },
                    toggle(c, force) {
                        const on = force === undefined ? !classes.has(c) : !!force;
                        if (on) classes.add(c); else classes.delete(c);
                        return on;
                    }
                },
                setAttribute(k, v) { this.attributes[k] = v; },
                addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); },
                click() { for (const fn of this.listeners.click || []) fn({}); },
                append(...nodes) { this.children.push(...nodes); },
                replaceChildren(...nodes) { this.children = nodes; },
                focus() { this.focused++; }
            };
        }
        var docListeners = {};
        var exitCalls = 0;
        var document = {
            fullscreenElement: null,
            activeElement: null,
            createElement: fakeEl,
            addEventListener(type, fn) { (docListeners[type] ||= []).push(fn); },
            exitFullscreen() {
                exitCalls++;
                document.fullscreenElement = null;
                for (const fn of docListeners.fullscreenchange || []) fn({});
                return Promise.resolve();
            }
        };
        var navigator = {};
        var setTimeout = () => 1;
        var clearTimeout = () => {};
        """
    )
    load_js_modules(ctx, ["lab/screen-tools.js"], JS_STATIC_DIR)
    result = eval_json(
        ctx,
        """(() => {
            const canvas = fakeEl('canvas');
            const frame = fakeEl('frame');
            frame.dataset.monitor = 'basic';
            const stage = fakeEl('stage');
            const closeBtn = fakeEl('close');
            const toggleBtn = fakeEl('toggle');
            frame.querySelector = sel => ({
                '.screen-stage': stage,
                '[data-screen-action="toggle-fs-panel"]': toggleBtn
            })[sel] || null;
            frame.querySelectorAll = sel =>
                sel === '[data-screen-action="exit-fullscreen"]' ? [closeBtn] : [];
            const fsBtn = fakeEl('fullscreen');
            const toolbar = {
                querySelector: sel => sel === '[data-screen-action="fullscreen"]' ? fsBtn : null
            };
            const emulator = {
                canvas, paused: false, turbo: false, machine: {},
                onStateChange() {}, onFrame() {}
            };
            let showedFallback = 0;
            attachScreenTools(emulator, {
                frame, toolbar, inspector: null, status: fakeEl('status'),
                onShowFullscreenMonitor: () => { showedFallback++; frame.dataset.monitor = 'cpu'; }
            });
            // Enter fullscreen with BASIC monitor active -> side panel shown
            document.fullscreenElement = frame;
            for (const fn of docListeners.fullscreenchange || []) fn({});
            const openInBasic = {
                hidden: frame.classList.contains('fs-panel-hidden'),
                label: toggleBtn.textContent,
                expanded: toggleBtn.attributes['aria-expanded']
            };
            // Hide monitor -> centered C64 with Show monitor + Close
            toggleBtn.click();
            const afterHide = {
                hidden: frame.classList.contains('fs-panel-hidden'),
                label: toggleBtn.textContent,
                expanded: toggleBtn.attributes['aria-expanded'],
                focused: canvas.focused
            };
            // Close button exits fullscreen and resets fs-panel-hidden
            closeBtn.click();
            const afterClose = {
                exitCalls,
                hidden: frame.classList.contains('fs-panel-hidden')
            };
            // Enter fullscreen when monitor is off (e.g. GAMES) -> starts hidden/centered
            frame.dataset.monitor = 'off';
            document.fullscreenElement = frame;
            for (const fn of docListeners.fullscreenchange || []) fn({});
            const openInGames = {
                hidden: frame.classList.contains('fs-panel-hidden'),
                label: toggleBtn.textContent
            };
            // Clicking Show monitor opens the fallback monitor too
            toggleBtn.click();
            const afterShowInGames = {
                hidden: frame.classList.contains('fs-panel-hidden'),
                label: toggleBtn.textContent,
                showedFallback,
                monitor: frame.dataset.monitor
            };
            return { openInBasic, afterHide, afterClose, openInGames, afterShowInGames };
        })()""",
    )
    assert result == {
        "openInBasic": {"hidden": False, "label": "Hide monitor", "expanded": "true"},
        "afterHide": {
            "hidden": True,
            "label": "Show monitor",
            "expanded": "false",
            "focused": 1,
        },
        "afterClose": {"exitCalls": 1, "hidden": False},
        "openInGames": {"hidden": True, "label": "Show monitor"},
        "afterShowInGames": {
            "hidden": False,
            "label": "Hide monitor",
            "showedFallback": 1,
            "monitor": "cpu",
        },
    }
