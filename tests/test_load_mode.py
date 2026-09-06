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
