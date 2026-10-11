"""LOAD mode shows a disk's directory as the C64 lists it, and types its names."""

import pytest

from tests.test_utils import (
    JS_STATIC_DIR,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)


@pytest.fixture(scope="module")
def load_mode():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["lab/load-mode.js"], JS_STATIC_DIR)
    return ctx


@pytest.mark.parametrize(
    ("petscii", "screen"),
    [
        (0x41, 0x01),  # A
        (0x20, 0x20),
        (0x31, 0x31),
        (0xC1, 0x41),  # shifted A: a graphics character
        (0x60, 0x40),
        (0xA0, 0x60),
        (0xFF, 0x5E),  # pi
        (0x1C, 0x9C),  # {RED}, shown reversed as in quotes
        (0x93, 0xD3),  # {CLR}, a reversed heart
    ],
)
def test_petscii_shows_as_the_c64s_screen_codes(load_mode, petscii, screen):
    assert load_mode.eval(f"petsciiToScreenCode({petscii})") == screen


def test_a_directory_listing_is_read_line_by_line(load_mode):
    lines = eval_json(
        load_mode,
        """(() => {
            const text = s => [...s].map(c => c.charCodeAt(0));
            const prg = [0x01, 0x04,
                0x01, 0x01, 0, 0, 0x12, ...text('"DISK" 64 2A'), 0,
                0x01, 0x01, 12, 0, ...text('  "GAME" PRG'), 0,
                0, 0];
            return programLines(Uint8Array.from(prg)).map(line => ({
                number: line.number, text: String.fromCharCode(...line.text)
            }));
        })()""",
    )
    assert lines == [
        {"number": 0, "text": '\x12"DISK" 64 2A'},
        {"number": 12, "text": '  "GAME" PRG'},
    ]


def test_list_shows_the_header_reversed_and_quoted_controls_reversed(load_mode):
    codes = eval_json(
        load_mode,
        """listedScreenCodes({ number: 0, text: Uint8Array.from([0x12, 0x22, 0x41, 0x1C, 0x22]) })""",
    )
    # "0 " then the reversed quote, A, {RED} shown as a reversed pound, quote.
    assert codes == [0x30, 0x20, 0xA2, 0x81, 0x1C, 0xA2]


def test_a_name_is_typed_with_wildcards_for_what_cannot_be_typed(load_mode):
    name = load_mode.eval(
        "typedFileName(Uint8Array.from([0x31, 0x39, 0x22, 0xC1, 0x20, 0x5B, 0x0D]))"
    )
    assert name == "19?? [?"


@pytest.fixture
def load_page():
    """LOAD mode with a real drive, and stand-ins for the C64, page and shelf."""
    ctx = create_mini_racer_context()
    load_js_modules(
        ctx,
        [
            "emulator/roms.js",
            "emulator/vic-ii.js",
            "emulator/sid.js",
            "emulator/disk-image.js",
            "emulator/disk-formats.js",
            "emulator/datasette.js",
            "emulator/cartridge.js",
            "emulator/virtual-drive.js",
            "lab/load-mode.js",
        ],
        JS_STATIC_DIR,
    )
    ctx.eval(
        r"""
        console.error = () => {};
        console.log = () => {};
        const pageEvents = {};
        window.addEventListener = (type, listener) => { pageEvents[type] = listener; };
        globalThis.setTimeout = () => 1;
        globalThis.clearTimeout = () => {};
        function element() {
            return {
                style: { setProperty() {} }, dataset: {}, files: [], textContent: '', lastChild: {},
                classList: { add() {}, remove() {}, toggle() {} },
                addEventListener() {}, setAttribute() {}, append() {}, replaceChildren() {},
                querySelector: () => element(),
                getContext: () => ({
                    createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }), putImageData() {}
                })
            };
        }
        const elements = {};
        const $ = id => (elements[id] ??= element());
        globalThis.document = {
            visibilityState: 'visible', createElement: element,
            querySelectorAll: () => [], addEventListener() {}
        };
        globalThis.storage = { get: () => null, set() {}, remove() {} };
        const stored = [];
        const shelf = {
            available: true,
            list: async () => stored,
            async add(item) { stored.push({ ...item, id: stored.length + 1 }); return stored.length; },
            async update(id, bytes) { stored[id - 1].bytes = bytes; },
            get: async id => stored[id - 1], touch: async () => {}, remove: async () => {}
        };
        const drive = new VirtualDrive();
        const deck = new Datasette();
        const status = element();
        const emulator = {
            machine: { cartridge: null, sid: { getChipModel: () => 0 } },
            onFrame() {}, onMachineReset() {}
        };
        const load = createLoadMode({ emulator, drive, deck, shelf, status, root: element(), $ });
        const file = (name, bytes) => ({ name, arrayBuffer: async () => Uint8Array.from(bytes).buffer });
        const diskFile = name => file(name, D64Image.blank('DISK', '01').toBytes());
        const PRG = [0x01, 0x08, 0, 0];
        const filesOn = item => D64Image.fromBytes(item.bytes).directory()
            .map(entry => String.fromCharCode(...entry.name));
        function saveOnDisk(name) {
            drive.image.writeFile(name, PRG, 'PRG');
            drive.onChange(drive.image);
        }
        """
    )
    return ctx


def test_a_save_reaches_the_shelf_when_its_disk_leaves_the_drive_at_once(load_page):
    """The delayed save once wrote whichever disk was in the drive by then."""
    load_page.eval("load.insertFiles([diskFile('one.d64')])")
    load_page.eval("saveOnDisk('KEPT'); load.insertFiles([diskFile('two.d64')])")
    assert eval_json(load_page, "stored.map(filesOn)") == [["KEPT"], []]

    load_page.eval("saveOnDisk('ON TWO'); pageEvents.pagehide()")
    assert eval_json(load_page, "stored.map(filesOn)") == [["KEPT"], ["ON TWO"]]


def test_saves_on_a_program_s_own_disk_become_one_disk(load_page):
    load_page.eval("load.insertFiles([file('game.prg', PRG)])")
    load_page.eval(
        "saveOnDisk('A'); load.deactivate(); saveOnDisk('B'); load.deactivate()"
    )
    assert eval_json(load_page, "stored.map(item => item.name)") == [
        "game.prg",
        "game.d64",
    ]
    assert eval_json(load_page, "filesOn(stored[1])") == ["GAME", "A", "B"]


def test_a_program_file_named_with_wildcards_goes_in_the_drive(load_page):
    load_page.eval("load.insertFiles([file('what*.prg', PRG)])")
    assert eval_json(load_page, "filesOn({ bytes: drive.image.toBytes() })") == [
        "WHAT-"
    ]


@pytest.mark.parametrize("name", ["bad.d64", "bad.t64", "bad.crt", "notes.xyz"])
def test_a_file_that_cannot_be_used_is_refused_with_a_message(load_page, name):
    load_page.eval(f"load.insertFiles([file('{name}', [1, 2, 3])])")
    assert load_page.eval("stored.length") == 0
    assert load_page.eval("status.textContent").startswith(f"Could not use {name}: ")


@pytest.mark.parametrize(
    ("name", "text", "expected"),
    [
        ("side.nib", "MNIB-1541-RAW", "an NIB disk image"),
        ("games.ark", "x", "an ARK archive"),
        ("1!!games", "x", "a six-pack zipcode archive"),
    ],
)
def test_a_known_but_unsupported_format_is_named(load_page, name, text, expected):
    load_page.eval(
        f"load.insertFiles([file('{name}', Array.from('{text}', c => c.charCodeAt(0)))])"
    )
    assert load_page.eval("stored.length") == 0
    assert expected in load_page.eval("status.textContent")


@pytest.mark.parametrize(
    ("prg", "typed"),
    [
        ([0x01, 0x08, 0x0B, 0x08, 10, 0, 0x9E], "RUN"),
        ([0xFF, 0x07, 0xAA, 0x00, 0x0B, 0x08, 10, 0, 0x9E], "RUN"),
        ([0xFF, 0x07, 0xAA, 0xEA, 0x4C, 0x00, 0x10, 0, 0], "SYS 2047"),
        ([0x00, 0xC0, 0x60], "SYS 49152"),
    ],
)
def test_a_program_starts_with_run_when_it_puts_basic_at_0801(load_page, prg, typed):
    load_page.eval(
        """globalThis.typed = '';
        emulator.resetToBasic = async () => {};
        emulator.typeText = text => { typed = text; };"""
    )
    load_page.eval(
        f"load.insertFiles([file('game.prg', {prg})], {{ autostart: true }})"
    )
    assert load_page.eval("typed").splitlines()[1] == typed


def test_the_four_files_of_a_zipcode_disk_are_one_disk(load_page):
    load_page.eval(
        """const part = (n, sector) => file(`${n}!demo`, n === 1
            ? [0xFE, 0x03, 0x30, 0x30, 0x40 | sector[0], sector[1], 0, 0, 0, 0]
            : [0x00, 0x04, 0x40 | sector[0], sector[1], 0, 0, 0, 0]);
        const parts = [part(1, [1, 0]), part(2, [9, 0]), part(3, [18, 0]), part(4, [26, 0])];
        load.insertFiles(parts)"""
    )
    assert eval_json(load_page, "stored.map(item => [item.name, item.kind])") == [
        ["demo.d64", "d64"]
    ]

    load_page.eval("load.insertFiles([parts[0], parts[1], parts[3]])")
    assert load_page.eval("stored.length") == 1
    assert "3!demo is missing" in load_page.eval("status.textContent")


def test_a_tape_goes_in_the_deck_and_leaves_the_drive_alone(load_page):
    load_page.eval(
        """load.insertFiles([diskFile('one.d64')]);
        const tape = file('game.tap', [...'C64-TAPE-RAW'].map(c => c.charCodeAt(0))
            .concat([1, 0, 0, 0, 2, 0, 0, 0, 0x30, 0x42]));
        load.insertFiles([tape])"""
    )
    assert eval_json(load_page, "Array.from(deck.tape.pulses)") == [0x180, 0x210]
    assert load_page.eval("drive.image.kind") == "d64"
    assert "game.tap is in the cassette deck" in load_page.eval("status.textContent")


def test_unusable_files_do_not_stop_the_rest_of_a_drop(load_page):
    load_page.eval(
        """load.insertFiles([
            { name: 'gone.d64', arrayBuffer: async () => { throw new Error('unreadable'); } },
            diskFile('one.d64'), file('bad.d64', [1]), diskFile('two.d64')
        ])"""
    )
    assert eval_json(load_page, "stored.map(item => item.name)") == [
        "one.d64",
        "two.d64",
    ]
    message = load_page.eval("status.textContent")
    assert "one.d64 is in drive 8" in message
    assert "Could not use gone.d64: unreadable." in message
    assert "Could not use bad.d64" in message
