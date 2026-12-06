"""The 64READY demo disk on the LOAD shelf: published up to date, and its
programs start through the virtual drive the way LOAD mode starts them."""

import json

import pytest

from tests.test_utils import (
    C64_MACHINE_MODULES,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)
from tools.gen_demo_disk import DEMO_DISK, build_demo_disk


@pytest.fixture(scope="module")
def built():
    return build_demo_disk()


def test_the_published_disk_is_up_to_date(built):
    disk, _ = built
    assert DEMO_DISK.read_bytes() == disk, "Run: python tools/gen_demo_disk.py"


def test_every_numbered_basic_sample_is_on_the_disk(built):
    _, report = built
    # Direct mode has no line numbers to store.
    assert report["skipped"] == ["DIRECT MODE CALC"]


@pytest.fixture(scope="module")
def c64():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, C64_MACHINE_MODULES + ["disk-image.js", "virtual-drive.js"])
    ctx.eval(
        f"var DEMO_DISK = new Uint8Array({json.dumps(list(DEMO_DISK.read_bytes()))});"
    )
    ctx.eval(
        """
        function screenText(machine) {
            let text = '';
            for (let i = 0; i < 1000; i++) {
                const code = machine.peek(0x400 + i) & 0x7F;
                text += code >= 1 && code <= 26 ? String.fromCharCode(64 + code)
                    : code >= 32 && code < 64 ? String.fromCharCode(code) : ' ';
                if (i % 40 === 39) text += '\\n';
            }
            return text;
        }
        function bootWithDemoDisk() {
            const machine = new C64Machine({ audioEnabled: false });
            const drive = new VirtualDrive();
            drive.attach(machine);
            drive.mount(D64Image.fromBytes(DEMO_DISK));
            for (let i = 0; i < 150; i++) machine.runFrame();
            return machine;
        }
        function typeLines(machine, text) {
            for (const ch of text) {
                while (machine.peek(0xC6) >= 10) machine.runFrame();
                machine.addKey(ch.charCodeAt(0));
                machine.runFrame();
            }
        }
        // A game is running once its raster interrupt is in place.
        function runUntilGameStarts(machine, maxFrames) {
            for (let frame = 0; frame < maxFrames && !machine.cpu.halted; frame++) {
                machine.runFrame();
                const irq = machine.peek(0x314) | (machine.peek(0x315) << 8);
                if (irq >= 0x0810 && irq < 0xD000) return { frame, irq };
            }
            return { frame: -1, halted: machine.cpu.halted };
        }
        """
    )
    return ctx


def test_the_menu_is_the_first_program_and_loads_the_game_picked(c64):
    result = eval_json(
        c64,
        """(() => {
            const machine = bootWithDemoDisk();
            typeLines(machine, 'LOAD"*",8,1\\rRUN\\r');
            let menu = '';
            for (let frame = 0; frame < 900 && !menu.includes('PRESS 1-'); frame++) {
                machine.runFrame();
                menu = screenText(machine);
            }
            for (let i = 0; i < 20; i++) machine.runFrame();
            menu = screenText(machine);
            typeLines(machine, '2');
            return { menu, game: runUntilGameStarts(machine, 1500) };
        })()""",
    )
    assert "**** 64READY DEMO DISK ****" in result["menu"]
    for name in ["NISHIKADO", "ROCKFALL", "SHIGERU", "KARAJA", "RAT72"]:
        assert name in result["menu"]
    assert "SIDE-SCROLLING OBSTACLE RUNNER" in result["menu"]
    assert "SIDE-SCROLLING SHOOTER" in result["menu"]
    assert result["game"]["frame"] >= 0, result["game"]


def test_the_biggest_game_starts_with_load_and_run(c64):
    # Rat72 reaches $CD9E, past the end of BASIC memory at $9FFF.
    result = eval_json(
        c64,
        """(() => {
            const machine = bootWithDemoDisk();
            typeLines(machine, 'LOAD"RAT72",8,1\\rRUN\\r');
            return runUntilGameStarts(machine, 2500);
        })()""",
    )
    assert result["frame"] >= 0, result
