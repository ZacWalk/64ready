"""VIC register-view, glyph selection, and sprite occupancy regressions."""

import pytest

from tests.test_utils import create_c64_context, eval_json


@pytest.fixture(scope="module")
def vic_context():
    ctx = create_c64_context()
    ctx.eval(
        """
        function regressionVideoMachine() {
            const m = new C64Machine({audioEnabled: false});
            // YSCROLL=3, as the KERNAL sets it, puts row 0 at raster 51.
            m.write(0xD011, 0x1B);
            m.write(0xD016, 8);
            m.write(0xD018, 0x18);
            m.write(0xD020, 2);
            m.write(0xD021, 0);
            m.write(0x0400, 1);
            m.write(0xD800, 1);
            return m;
        }

        function regressionSprite(m, sprite, color) {
            m.write(0xD000 + sprite * 2, 24);
            m.write(0xD001 + sprite * 2, 50);
            m.write(0x07F8 + sprite, 0xC0 + sprite);
            for (let row = 0; row < 21; row++) {
                m.write(0x3000 + sprite * 64 + row * 3, 0x80);
            }
            m.write(0xD027 + sprite, color);
        }
        """
    )
    return ctx


@pytest.mark.parametrize("vic_bank", [0, 2])
@pytest.mark.parametrize(
    "renderer,multicolor",
    [
        ("renderScanlineStandardCharacter", False),
        ("renderScanlineMulticolorCharacter", False),
        ("renderScanlineMulticolorCharacter", True),
        ("renderScanlineExtendedBackground", False),
    ],
)
def test_character_rom_half_is_selected(vic_context, vic_bank, renderer, multicolor):
    result = eval_json(
        vic_context,
        f"""(() => {{
            const m = regressionVideoMachine();
            m.write(0xDD00, {3 - vic_bank});
            m.write({vic_bank * 0x4000 + 0x0400}, 1);
            m.write(0xD018, 0x16);
            m.write(0xD800, {9 if multicolor else 1});
            m.write(0xD022, 2);
            m.write(0xD023, 3);
            const r = m.vic.renderer;
            const addresses = r.getMemoryAddresses(m);
            // A row's screen codes are fetched once, on its Bad Line.
            r.fetchMatrixLine(m, 0);
            let differences = 0;
            for (let y = 0; y < 8; y++) {{
                m.vic.frameBuffer.fill(PALETTE[0]);
                r.{renderer}(m.vic.frameBuffer, m, 36 + y, 0, y, addresses, 0);
                for (let x = 0; x < 8; x++) {{
                    const glyph = rom_chars[0x800 + 8 + y];
                    const color = {str(multicolor).lower()}
                        ? [0, 2, 3, 1][(glyph >> (6 - (x >> 1) * 2)) & 3]
                        : ((glyph & (0x80 >> x)) ? 1 : 0);
                    const expected = PALETTE[color];
                    if (m.vic.frameBuffer[(36 + y) * 384 + 32 + x] !== expected) {{
                        differences++;
                    }}
                }}
            }}
            return {{differences, useCharROM: addresses.useCharROM}};
        }})()""",
    )
    assert result["useCharROM"]
    assert result["differences"] == 0


@pytest.mark.parametrize("multicolor", [False, True])
def test_sprites_are_not_graphics_for_collision_or_priority(vic_context, multicolor):
    result = eval_json(
        vic_context,
        """(multicolor => {
            const m = regressionVideoMachine();
            m.write(0xD015, 3);
            m.write(0xD01B, 1);
            m.write(0xD01C, multicolor ? 3 : 0);
            regressionSprite(m, 0, 1);
            regressionSprite(m, 1, 2);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            const collisions = [m.peek(0xD01E), m.peek(0xD01F)];
            const pixel = m.vic.frameBuffer[36 * 384 + 32];
            const consumed = [m.read(0xD01E), m.read(0xD01F)];
            return {
                collisions, pixel, expectedPixel: PALETTE[1], consumed,
                cleared: [m.peek(0xD01E), m.peek(0xD01F)]
            };
        })("""
        + str(multicolor).lower()
        + ")",
    )
    assert result["collisions"] == [3, 0]
    assert result["pixel"] == result["expectedPixel"]
    assert result["consumed"] == [3, 0]
    assert result["cleared"] == [0, 0]


@pytest.mark.parametrize("multicolor", [False, True])
def test_foreground_still_collides_when_its_color_matches_background(
    vic_context, multicolor
):
    result = eval_json(
        vic_context,
        """(multicolor => {
            const m = regressionVideoMachine();
            m.write(0x2008, 0x80);
            m.write(0xD800, 0);
            m.write(0xD015, 1);
            m.write(0xD01B, 1);
            m.write(0xD01C, multicolor ? 1 : 0);
            regressionSprite(m, 0, 1);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            const first = [m.peek(0xD01F), m.vic.frameBuffer[36 * 384 + 32]];
            m.read(0xD01F);
            m.write(0x2008, 0);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            return {
                first, expectedBackground: PALETTE[0],
                next: [m.peek(0xD01F), m.vic.frameBuffer[36 * 384 + 32]],
                expectedSprite: PALETTE[1]
            };
        })("""
        + str(multicolor).lower()
        + ")",
    )
    assert result["first"] == [1, result["expectedBackground"]]
    assert result["next"] == [0, result["expectedSprite"]]


@pytest.mark.parametrize("bitmap", [False, True])
@pytest.mark.parametrize("bits", [0, 1, 2, 3])
def test_multicolor_foreground_uses_pixel_bits_not_palette(vic_context, bitmap, bits):
    # 01 has a distinct color; 10/11 share the background RGB value.
    result = eval_json(
        vic_context,
        f"""(() => {{
            const m = regressionVideoMachine();
            m.write(0xD011, {0x3B if bitmap else 0x1B});
            m.write(0xD016, 0x18);
            m.write(0xD022, 2);
            m.write(0xD023, 0);
            m.write(0xD800, {0 if bitmap else 8});
            m.write(0x0400, {0x20 if bitmap else 1});
            m.write({0x2000 if bitmap else 0x2008}, {bits << 6});
            m.write(0xD015, 1);
            m.write(0xD01B, 1);
            regressionSprite(m, 0, 1);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            return {{
                collisions: m.peek(0xD01F),
                pixel: m.vic.frameBuffer[36 * 384 + 32],
                expectedPixel: PALETTE[{0 if bits & 2 else 1}]
            }};
        }})()""",
    )
    assert result["collisions"] == (1 if bits & 2 else 0)
    assert result["pixel"] == result["expectedPixel"]


@pytest.mark.parametrize("bits", [0, 1, 2, 3])
@pytest.mark.parametrize("pixel_in_pair", [0, 1])
def test_hires_cells_in_multicolor_mode_keep_paired_priority(
    vic_context, bits, pixel_in_pair
):
    # MCM controls priority even when color RAM selects a hires character.
    # Christian Bauer, VIC-Article.txt, sections 3.7.3.2 and 3.8.2.
    graphics_color = 2 if bits & (2 >> pixel_in_pair) else 0
    expected_color = graphics_color if bits & 2 else 1
    result = eval_json(
        vic_context,
        f"""(() => {{
            const m = regressionVideoMachine();
            m.write(0xD016, 0x18);
            m.write(0xD800, 2);
            m.write(0x2008, {bits << 6});
            m.write(0xD015, 1);
            m.write(0xD01B, 1);
            regressionSprite(m, 0, 1);
            for (let row = 0; row < 21; row++) {{
                m.write(0x3000 + row * 3, {0x80 >> pixel_in_pair});
            }}
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            return {{
                collisions: m.peek(0xD01F),
                pixel: m.vic.frameBuffer[36 * 384 + 32 + {pixel_in_pair}],
                expectedPixel: PALETTE[{expected_color}]
            }};
        }})()""",
    )
    assert result["collisions"] == (1 if bits & 2 else 0)
    assert result["pixel"] == result["expectedPixel"]


def test_multicolor_sprite_01_remains_opaque(vic_context):
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0x2008, 0x80);
            m.write(0xD800, 0);
            m.write(0xD015, 1);
            m.write(0xD01C, 1);
            m.write(0xD025, 1);
            regressionSprite(m, 0, 2);
            m.write(0x3000, 0x40);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            return {
                collisions: m.peek(0xD01F),
                pixel: m.vic.frameBuffer[36 * 384 + 32],
                expectedPixel: PALETTE[1]
            };
        })()""",
    )
    assert result["collisions"] == 1
    assert result["pixel"] == result["expectedPixel"]


def test_a_register_written_early_in_a_line_shows_on_that_line(vic_context):
    # Each line is drawn partway along it (LINE_DRAW_CYCLE in machine.js): a
    # raster IRQ handler that changes the border at once colours its own line.
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.cyclesPerFrame = 17 * 63;
            m.write(1, 0x35);
            m.loadCode([0x4C, 0x00, 0x02], 0x0200);
            m.loadCode([
                0xEE, 0x20, 0xD0,
                0xEE, 0x12, 0xD0,
                0xA9, 1, 0x8D, 0x19, 0xD0, 0x40
            ], 0x0300);
            m.write(0xFFFE, 0);
            m.write(0xFFFF, 3);
            m.write(0xD020, 1);
            m.write(0xD012, 15);
            m.write(0xD01A, 1);
            m.cpu.PC = 0x0200;
            m.cpu.P = 0x20;
            m.runFrame();
            return {
                colors: [m.vic.frameBuffer[0], m.vic.frameBuffer[384]],
                expected: [PALETTE[2], PALETTE[3]]
            };
        })()""",
    )
    assert result["colors"] == result["expected"]


def test_a_register_written_late_in_a_line_shows_from_the_next(vic_context):
    # River Raid switches character sets with $D018 as a line ends, so the
    # switch shows from the next line; drawn on the line itself, every band
    # of its river gained a stray line.
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.cyclesPerFrame = 17 * 63;
            m.write(1, 0x35);
            m.loadCode([0x4C, 0x00, 0x02], 0x0200);
            // The raster IRQ waits out most of line 15, then changes the border
            m.loadCode([
                ...Array(20).fill(0xEA),
                0xEE, 0x20, 0xD0,
                0xA9, 1, 0x8D, 0x19, 0xD0, 0x40
            ], 0x0300);
            m.write(0xFFFE, 0);
            m.write(0xFFFF, 3);
            m.write(0xD020, 1);
            m.write(0xD012, 15);
            m.write(0xD01A, 1);
            m.cpu.PC = 0x0200;
            m.cpu.P = 0x20;
            m.runFrame();
            return {
                colors: [m.vic.frameBuffer[0], m.vic.frameBuffer[384]],
                expected: [PALETTE[1], PALETTE[2]]
            };
        })()""",
    )
    assert result["colors"] == result["expected"]


def render_frame_js():
    return """
        function renderWholeFrame(m) {
            for (let line = 15; line < 15 + 272; line++) {
                m.vic.renderer.renderScanline(m.vic.frameBuffer, m, line);
            }
        }
        function litRows(m, x, color) {
            const rows = [];
            for (let y = 0; y < 272; y++) {
                if (m.vic.frameBuffer[y * 384 + x] === PALETTE[color]) rows.push(y);
            }
            return rows;
        }
    """


@pytest.mark.parametrize(
    "yscroll,expected",
    [
        # Default: row 0 fills the top of the window and row 24 is complete.
        (3, list(range(36, 44)) + list(range(228, 236))),
        # Row 0 starts 3 lines above the window; row 24 ends 3 lines early.
        (0, list(range(36, 41)) + list(range(225, 233))),
        # Row 0 starts 4 lines down; only 4 lines of row 24 fit in the window.
        (7, list(range(40, 48)) + list(range(232, 236))),
    ],
)
def test_text_rows_start_on_their_bad_line(vic_context, yscroll, expected):
    vic_context.eval(render_frame_js())
    rows = eval_json(
        vic_context,
        f"""(() => {{
            const m = regressionVideoMachine();
            m.write(0xD011, 0x18 | {yscroll});
            m.write(0xD018, 0x14);
            m.write(0x0400, 160);
            m.write(0x0400 + 24 * 40, 160);
            m.write(0xD800, 1);
            m.write(0xD800 + 24 * 40, 1);
            renderWholeFrame(m);
            return litRows(m, 32, 1);
        }})()""",
    )
    assert rows == expected


def test_text_rows_continue_when_yscroll_changes_mid_screen(vic_context):
    # River Raid scrolls its river with YSCROLL 5, then draws its status panel
    # with YSCROLL 3. A row starts only on a Bad Line, so the rows count on
    # through the change: idle lines, then rows 20-23. Working rows out from
    # YSCROLL showed rows 21-24, and the panel's spare logo in row 24.
    vic_context.eval(render_frame_js())
    rows = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD011, 0x15);
            m.write(0xD018, 0x14);
            for (let row = 0; row < 25; row++) {
                m.write(0x0400 + row * 40, 160);
                m.write(0xD800 + row * 40, row & 15);
            }
            for (let line = 15; line < 15 + 272; line++) {
                if (line === 213) m.write(0xD011, 0x1B);
                m.vic.renderer.renderScanline(m.vic.frameBuffer, m, line);
            }
            const shown = [];
            for (let line = 213; line < 251; line++) {
                shown.push(PALETTE.indexOf(m.vic.frameBuffer[(line - 15) * 384 + 32]));
            }
            return shown;
        })()""",
    )
    # Colour = row number: lines 213-218 idle in the background colour (0)
    assert rows == [0] * 6 + [4] * 8 + [5] * 8 + [6] * 8 + [7] * 8


def test_a_text_row_keeps_the_codes_fetched_on_its_bad_line(vic_context):
    # The VIC reads a row's screen codes and colours once, on its Bad Line.
    # Changing screen memory partway through a row shows from the next row.
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD018, 0x14);
            m.write(0x0400, 160);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            m.write(0x0400, 32);
            m.write(0xD800, 2);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 52);
            return {
                pixels: [m.vic.frameBuffer[36 * 384 + 32], m.vic.frameBuffer[37 * 384 + 32]],
                expected: PALETTE[1]
            };
        })()""",
    )
    assert result["pixels"] == [result["expected"]] * 2


def test_lines_between_rows_show_the_idle_byte(vic_context):
    # With YSCROLL 7, row 0 starts four lines into the window. The VIC is
    # idle above it and draws the byte at $3FFF, set bits in black.
    vic_context.eval(render_frame_js())
    pixels = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD011, 0x1F);
            m.write(0xD021, 6);
            m.write(0x3FFF, 0xAA);
            renderWholeFrame(m);
            return Array.from(m.vic.frameBuffer.slice(36 * 384 + 32, 36 * 384 + 40))
                .map(pixel => PALETTE.indexOf(pixel));
        })()""",
    )
    assert pixels == [0, 6, 0, 6, 0, 6, 0, 6]


def test_24_row_mode_covers_window_edges_with_border(vic_context):
    vic_context.eval(render_frame_js())
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD011, 0x13);
            renderWholeFrame(m);
            return {border: litRows(m, 100, 2), background: litRows(m, 100, 0)};
        })()""",
    )
    assert result["background"] == list(range(40, 232))
    assert 39 in result["border"] and 232 in result["border"]


def test_cleared_den_blanks_the_screen_to_border_color(vic_context):
    vic_context.eval(render_frame_js())
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD011, 0x0B);
            m.write(0xD015, 1);
            regressionSprite(m, 0, 1);
            renderWholeFrame(m);
            let other = 0;
            for (const pixel of m.vic.frameBuffer) if (pixel !== PALETTE[2]) other++;
            return other;
        })()""",
    )
    assert result == 0


@pytest.mark.parametrize("columns", [40, 38])
@pytest.mark.parametrize("multicolor", [False, True])
def test_scrolled_graphics_stay_inside_the_display_window(
    vic_context, columns, multicolor
):
    # XSCROLL moves column 39 up to 7 pixels right; the border must cover
    # whatever passes the right edge of the 320-pixel window.
    result = eval_json(
        vic_context,
        f"""(() => {{
            const m = regressionVideoMachine();
            m.write(0xD016, {0x08 if columns == 40 else 0x00} | {0x10 if multicolor else 0} | 7);
            m.write(0xD018, 0x14);
            for (const column of [37, 39]) {{
                m.write(0x0400 + column, 160);
                m.write(0xD800 + column, {0x09 if multicolor else 1});
            }}
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            const row = Array.from(m.vic.frameBuffer.slice(36 * 384, 37 * 384));
            return {{
                beyondWindow: row.slice(32 + 320).every(pixel => pixel === PALETTE[2]),
                lastColumnShown: row.slice(32 + 303, 32 + 311).every(pixel => pixel !== PALETTE[0])
            }};
        }})()""",
    )
    assert result == {"beyondWindow": True, "lastColumnShown": True}


def test_sprite_collisions_trigger_vic_irqs_and_collide_behind_vertical_border(
    vic_context,
):
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD015, 3);
            m.write(0xD01A, 6); // enable sprite-bg (bit 1) and sprite-sprite (bit 2) IRQ
            m.write(0x2008, 0x80);
            regressionSprite(m, 0, 1);
            regressionSprite(m, 1, 2);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            const inWindow = {
                ss: m.peek(0xD01E),
                sb: m.peek(0xD01F),
                irq: m.vic.irqStatus & 0x86,
                cpuIrq: m.cpu.irqPending
            };

            // Move both sprites into the top border (Y=20 -> raster 21) and verify
            // sprite-sprite collisions still latch without painting over the border.
            m.read(0xD01E);
            m.write(0xD019, 0x0F);
            m.write(0xD001, 20);
            m.write(0xD003, 20);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 21);
            const borderPixel = m.vic.frameBuffer[(21 - 15) * 384 + 32];
            return {
                inWindow,
                borderColl: m.peek(0xD01E),
                borderIntact: borderPixel === PALETTE[2]
            };
        })()""",
    )
    assert result["inWindow"] == {"ss": 3, "sb": 3, "irq": 0x86, "cpuIrq": True}
    assert result["borderColl"] == 3
    assert result["borderIntact"]


def test_render_snapshot_draws_current_registers_without_mutating_state(vic_context):
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            const r = m.vic.renderer;
            r.vcBase = 120;
            r.rc = 3;
            m.write(0xD020, 5);
            let putCalled = 0;
            const fakeImageData = {data: new Uint8ClampedArray(384 * 272 * 4)};
            r.imageData = fakeImageData;
            r.imageDataArray = fakeImageData.data;
            r.renderSnapshot({putImageData() { putCalled++; }}, m);
            const r0 = fakeImageData.data[0];
            const g0 = fakeImageData.data[1];
            const b0 = fakeImageData.data[2];
            return {
                putCalled,
                pixel: (r0 << 16) | (g0 << 8) | b0,
                expected: PALETTE[5],
                vcBase: r.vcBase,
                rc: r.rc
            };
        })()""",
    )
    assert result == {
        "putCalled": 1,
        "pixel": result["expected"],
        "expected": result["expected"],
        "vcBase": 120,
        "rc": 3,
    }


def test_sprites_are_hidden_but_still_collide_under_the_side_border(vic_context):
    result = eval_json(
        vic_context,
        """(() => {
            const m = regressionVideoMachine();
            m.write(0xD015, 3);
            regressionSprite(m, 0, 1);
            regressionSprite(m, 1, 1);
            for (let row = 0; row < 21; row++) {
                m.write(0x3000 + row * 3, 0xFF);
                m.write(0x3040 + row * 3, 0xFF);
            }
            m.write(0xD000, 0);
            m.write(0xD002, 4);
            m.vic.renderer.renderScanline(m.vic.frameBuffer, m, 51);
            const row = Array.from(m.vic.frameBuffer.slice(36 * 384, 36 * 384 + 40));
            return {
                border: row.slice(0, 32).every(pixel => pixel === PALETTE[2]),
                spriteCollision: m.peek(0xD01E)
            };
        })()""",
    )
    assert result == {"border": True, "spriteCollision": 3}


def test_unconnected_vic_register_bits_read_as_one(vic_context):
    result = eval_json(
        vic_context,
        """(() => {
            const m = new C64Machine({audioEnabled: false});
            for (let i = 0; i < 150; i++) m.runFrame();
            return {
                border: m.read(0xD020), background: m.read(0xD021),
                mirror: m.read(0xD060), control2: m.read(0xD016) & 0xC0,
                memory: m.read(0xD018) & 0x01, status: m.read(0xD019) & 0x70,
                enable: m.read(0xD01A) & 0xF0, unused: [m.read(0xD02F), m.read(0xD03F)]
            };
        })()""",
    )
    # PEEK(53280) and PEEK(53281) on a real C64 after power-on.
    assert result == {
        "border": 254,
        "background": 246,
        "mirror": 254,
        "control2": 0xC0,
        "memory": 1,
        "status": 0x70,
        "enable": 0xF0,
        "unused": [0xFF, 0xFF],
    }
