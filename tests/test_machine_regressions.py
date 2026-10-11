"""Synthetic bus, cartridge, and instruction-level timing regressions."""

import json

import pytest

from tests.test_utils import create_crt_context, eval_json


@pytest.fixture(scope="module")
def machine_context():
    ctx = create_crt_context()
    ctx.eval(
        """
        function regressionCRT(type = 32, exrom = 1, game = 0) {
            const bytes = new Uint8Array(0x40 + 2 * (16 + 8192));
            const view = new DataView(bytes.buffer);
            Array.from('C64 CARTRIDGE   ').forEach((c, i) => {
                bytes[i] = c.charCodeAt(0);
            });
            view.setUint32(0x10, 0x40);
            view.setUint16(0x14, 0x100);
            view.setUint16(0x16, type);
            bytes[0x18] = exrom;
            bytes[0x19] = game;
            [0x8000, 0xA000].forEach((address, index) => {
                const offset = 0x40 + index * (16 + 8192);
                Array.from('CHIP').forEach((c, i) => {
                    bytes[offset + i] = c.charCodeAt(0);
                });
                view.setUint32(offset + 4, 16 + 8192);
                view.setUint16(offset + 12, address);
                view.setUint16(offset + 14, 8192);
                bytes.fill(index ? 0x5A : 0xA5, offset + 16, offset + 16 + 8192);
                if (index) {
                    bytes[offset + 16 + 0x1FFC] = 0;
                    bytes[offset + 16 + 0x1FFD] = 0xE0;
                }
            });
            return bytes.buffer;
        }

        function regressionMachine(options = {}) {
            const machine = new C64Machine({audioEnabled: false, ...options});
            machine.loadCode([0x4C, 0x00, 0x02], 0x0200);
            machine.cpu.PC = 0x0200;
            machine.cpu.P = 0x24;
            return machine;
        }
        """
    )
    return ctx


@pytest.mark.parametrize("display_enabled", [False, True])
def test_bad_line_time_reaches_vic_and_both_cias(machine_context, display_enabled):
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine();
            m.write(0xD011, {0x9B if display_enabled else 0x8B});
            m.write(0xD012, 44);
            m.write(0xD01A, 1);
            for (const base of [0xDC00, 0xDD00]) {{
                for (const offset of [4, 6]) {{
                    m.write(base + offset, 0xFF);
                    m.write(base + offset + 1, 0xFF);
                }}
                m.write(base + 14, 0x11);
                m.write(base + 15, 0x11);
            }}
            const elapsed = m.runFrame();
            return {{
                elapsed,
                cpuCycles: m.cpu.cycles,
                rasterCycles: m.vic.rasterCycle,
                timerCycles: [
                    65535 - m.cia1.timerACounter,
                    65535 - m.cia1.timerBCounter,
                    65535 - m.cia2.timerACounter,
                    65535 - m.cia2.timerBCounter
                ],
                rasterIRQ: !!(m.vic.irqStatus & 1)
            }};
        }})()""",
    )
    assert result["cpuCycles"] == result["elapsed"]
    # Loading and starting a timer takes 3 cycles before it counts
    assert result["timerCycles"] == [result["elapsed"] - 3] * 4
    assert result["rasterCycles"] == result["elapsed"] % 19656
    assert result["rasterIRQ"], "A visible display must not suppress raster IRQ 300"


def test_short_cia_periods_catch_up_across_stolen_cycles(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(0xDC04, 3);
            m.write(0xDC05, 0);
            m.write(0xDC06, 20);
            m.write(0xDC07, 0);
            m.write(0xDC0E, 0x11);
            m.write(0xDC0F, 0x51);
            const underflows = m.tickCIATimer(m.cia1, 'A', 40, () => {});
            m.tickCIATimerBFromA(m.cia1, () => {}, underflows);
            return {
                underflows,
                timerA: m.cia1.timerACounter,
                timerB: m.cia1.timerBCounter
            };
        })()""",
    )
    assert result == {"underflows": 9, "timerA": 2, "timerB": 11}


@pytest.mark.parametrize("base", [0xDC00, 0xDD00])
@pytest.mark.parametrize("timer", [0, 1])
def test_cia_timers_start_late_and_never_read_zero(machine_context, base, timer):
    # Tape loaders decrypt games with these values. Judge Dredd is one.
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine();
            const low = {base + 4 + 2 * timer}, control = {base + 14 + timer};
            const cia = {"m.cia1" if base == 0xDC00 else "m.cia2"};
            const next = count => Array.from({{length: count}}, () => {{
                const value = m.read(low);
                m.tickTimer{"AB"[timer]}(cia, 1);
                return value;
            }});
            m.write(low, 3);
            m.write(low + 1, 0);
            m.write(control, 0x11);
            const loaded = next(12);
            m.write(control, 0);
            m.write(low, 9);
            m.write(control, 1);
            return {{loaded, resumed: next(4)}};
        }})()""",
    )
    assert result["loaded"] == [3, 3, 3, 3, 2, 1, 3, 3, 2, 1, 3, 3]
    assert result["resumed"] == [2, 2, 2, 1]


def test_frame_budgets_do_not_discard_raster_overshoot(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            const elapsed = m.runFrame() + m.runFrame() + m.runFrame();
            return {elapsed, rasterCycles: m.vic.rasterCycle};
        })()""",
    )
    assert result["rasterCycles"] == result["elapsed"] % 19656


def test_frames_keep_ending_at_raster_line_zero(machine_context):
    # A frame's last instruction runs past its budget, so the next frame runs
    # that much less. Otherwise the end of each frame crept down the screen
    # and the picture shown was torn, half new frame and half old.
    latest = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            // INC $0300,X takes 7 cycles, so frames run over by up to 6
            m.loadCode([0xFE, 0x00, 0x03, 0x4C, 0x00, 0x02], 0x0200);
            let latest = 0;
            for (let frame = 0; frame < 300; frame++) {
                m.runFrame();
                latest = Math.max(latest, m.vic.rasterCycle);
            }
            return latest;
        })()""",
    )
    assert latest < 63


@pytest.mark.parametrize(
    ("clock", "line_cycles", "frame_cycles"),
    [("CLOCK_PAL", 63, 19656), ("CLOCK_NTSC", 65, 17095)],
)
def test_video_standard_controls_frame_budget_and_raster_reads(
    machine_context, clock, line_cycles, frame_cycles
):
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine({{clockFrequency: {clock}}});
            m.vic.rasterCycle = 260 * {line_cycles};
            return {{
                budget: m.cyclesPerFrame,
                low: m.peek(0xD012),
                high: m.peek(0xD011) & 0x80
            }};
        }})()""",
    )
    assert result == {"budget": frame_cycles, "low": 4, "high": 0x80}


@pytest.mark.parametrize(
    ("clock", "frame_cycles"), [("CLOCK_PAL", 19656), ("CLOCK_NTSC", 17095)]
)
def test_video_standard_wraps_single_steps_and_full_frames(
    machine_context, clock, frame_cycles
):
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine({{clockFrequency: {clock}}});
            m.vic.rasterCycle = {frame_cycles} - 2;
            m.step();
            const steppedRaster = m.vic.rasterCycle;
            m.reset();
            m.cpu.PC = 0x0200;
            m.loadCode([0x4C, 0, 2], 0x0200);
            const elapsed = m.runFrame() + m.runFrame();
            return {{steppedRaster, elapsed, raster: m.vic.rasterCycle}};
        }})()""",
    )
    assert result["steppedRaster"] == 1
    assert result["raster"] == result["elapsed"] % frame_cycles


def test_buffered_frame_clocks_sid_for_every_elapsed_cycle_once(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine({audioEnabled: true});
            const buffer = new Int16Array(4096);
            let clocked = 0;
            let end = 0;
            let continuous = true;
            const clock = m.sid.clock.bind(m.sid);
            m.sid.clock = (cycles, output, start) => {
                continuous = continuous && start === end;
                end = start + cycles;
                clocked += cycles;
                return clock(cycles, output, start);
            };
            const elapsed = m.runFrame(buffer);
            return {
                elapsed, clocked, continuous, end,
                samples: m.audioSamplesGenerated, capacity: buffer.length
            };
        })()""",
    )
    assert result["elapsed"] == result["clocked"] == result["end"]
    assert result["continuous"]
    assert 0 < result["samples"] <= result["capacity"]


def test_cia2_timer_b_uses_edge_triggered_nmi(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine({cyclesPerFrame: 30});
            let triggers = 0;
            const triggerNMI = m.cpu.triggerNMI.bind(m.cpu);
            m.cpu.triggerNMI = () => { triggers++; triggerNMI(); };
            m.write(0xDD06, 1);
            m.write(0xDD07, 0);
            m.write(0xDD0D, 0x82);
            m.write(0xDD0F, 0x19);
            m.runFrame();
            const first = {triggers, flags: m.peekIO(0xDD0D), high: m.cia2.nmiLine};
            m.updateNMI();
            const repeated = triggers;
            const acknowledged = m.read(0xDD0D);
            const released = m.cia2.nmiLine;
            m.write(0xDD0F, 0x19);
            m.cpu.PC = 0x0200;
            m.runFrame();
            return {first, repeated, acknowledged, released, triggers};
        })()""",
    )
    assert result["first"] == {"triggers": 1, "flags": 0x82, "high": False}
    assert result["repeated"] == 1
    assert result["acknowledged"] == 0x82
    assert result["released"]
    assert result["triggers"] == 2


@pytest.mark.parametrize("banked_out", [0x30, 0x33])
def test_ram_under_io_is_not_hardware_state(machine_context, banked_out):
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine();
            m.write(0xD020, 6);
            m.write(0xD800, 2);
            m.write(0xDD00, 3);
            m.write(1, {banked_out});
            m.write(0xD020, 0xAB);
            m.write(0xD800, 0xCD);
            m.write(0xDD00, 0);
            const hiddenRegisters = [
                m.peekIO(0xD020) & 15, m.peekIO(0xD800), m.peekIO(0xDD00) & 3
            ];
            m.write(1, 0x37);
            const visibleRegisters = [
                m.read(0xD020) & 15, m.read(0xD800), m.read(0xDD00) & 3
            ];
            const vicBank = m.vic.renderer.getMemoryAddresses(m).vicBank;
            m.write(0xD020, 7);
            m.write(0xD800, 5);
            m.write(0xDD00, 2);
            m.write(1, 0x30);
            return {{
                hiddenRegisters, visibleRegisters, vicBank,
                ram: [m.read(0xD020), m.read(0xD800), m.read(0xDD00)]
            }};
        }})()""",
    )
    assert result["hiddenRegisters"] == [6, 2, 3]
    assert result["visibleRegisters"] == [6, 2, 3]
    assert result["vicBank"] == 0
    assert result["ram"] == [0xAB, 0xCD, 0]


def test_peek_io_is_live_mirrored_and_side_effect_free(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.io[0x01E] = 3;
            m.cia1.icrData = 0x81;
            m.cia1.timerACounter = 0x1234;
            m.vic.rasterCycle = 300 * 63;
            m.write(0xD060, 7);
            const peek = {
                collisions: m.peek(0xD05E),
                flags: m.peek(0xDC1D),
                timerLow: m.peek(0xDC14),
                timerHigh: m.peek(0xDC15),
                rasterHigh: m.peek(0xD051) & 0x80,
                rasterLow: m.peek(0xD052),
                border: m.peek(0xD020) & 15
            };
            const beforeRead = [m.io[0x01E], m.cia1.icrData];
            const read = [m.read(0xD05E), m.read(0xDC1D)];
            m.write(1, 0x30);
            return {
                peek, beforeRead, read,
                cleared: [m.io[0x01E], m.cia1.icrData],
                physical: m.peek(0xD020),
                hardware: m.peekIO(0xD020) & 15
            };
        })()""",
    )
    assert result["peek"] == {
        "collisions": 3,
        "flags": 0x81,
        "timerLow": 0x34,
        "timerHigh": 0x12,
        "rasterHigh": 0x80,
        "rasterLow": 44,
        "border": 7,
    }
    assert result["beforeRead"] == [3, 0x81]
    assert result["read"] == [3, 0x81]
    assert result["cleared"] == [0, 0]
    assert result["physical"] == 0
    assert result["hardware"] == 7


def test_ddr_input_pins_control_cpu_banking(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(1, 0);
            m.write(0, 0);
            return {
                pins: m.read(1) & 7,
                peekPins: m.peek(1) & 7,
                basic: m.isBasicOn,
                kernal: m.isKernalOn,
                io: m.isIOOn
            };
        })()""",
    )
    assert result == {
        "pins": 7,
        "peekPins": 7,
        "basic": True,
        "kernal": True,
        "io": True,
    }


def test_explicit_hardware_writes_and_binary_loads_use_separate_stores(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(1, 0x30);
            m.writeIO(0xD020, 7);
            m.loadCode([0xAB], 0xD020);
            return {ram: m.peek(0xD020), hardware: m.peekIO(0xD020) & 15};
        })()""",
    )
    assert result == {"ram": 0xAB, "hardware": 7}


def test_sid_inspection_delegates_to_pure_device_view(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            const registers = [];
            m.sid.busValue = 0x77;
            m.sid.peek = offset => {
                registers.push(offset);
                return offset === 0x1B ? 0xA5 : 0x32;
            };
            m.write(1, 0x30);
            m.loadCode([0x31], 0xD41B);
            const ram = m.peek(0xD41B);
            const oscillator = m.peekIO(0xD41B);
            const envelope = m.peekIO(0xD41C);
            m.write(1, 0x37);
            const mirrored = m.peek(0xD47B);
            return {ram, oscillator, envelope, mirrored, registers, bus: m.sid.busValue};
        })()""",
    )
    assert result == {
        "ram": 0x31,
        "oscillator": 0xA5,
        "envelope": 0x32,
        "mirrored": 0xA5,
        "registers": [0x1B, 0x1C, 0x1B],
        "bus": 0x77,
    }


# Columns are $8000, $A000, $D000, $E000; rows are $01 bits CHAREN/HIRAM/LORAM.
# R=RAM, B=BASIC, C=character ROM, I=I/O, K=KERNAL, L/H=cartridge ROM, O=open bus.
# https://www.c64-wiki.com/wiki/Bank_Switching#Mode_Table
PLA_LAYOUTS = {
    (1, 1): ("RRRR", "RRCR", "RRCK", "RBCK", "RRRR", "RRIR", "RRIK", "RBIK"),
    (0, 1): ("RRRR", "RRCR", "RRCK", "LBCK", "RRRR", "RRIR", "RRIK", "LBIK"),
    (0, 0): ("RRRR", "RRRR", "RHCK", "LHCK", "RRRR", "RRIR", "RHIK", "LHIK"),
    (1, 0): ("LOIH",) * 8,
}


@pytest.mark.parametrize(
    "exrom,game,port,layout",
    [
        (exrom, game, port, layout)
        for (exrom, game), layouts in PLA_LAYOUTS.items()
        for port, layout in enumerate(layouts)
    ],
)
def test_cpu_pla_memory_layout(machine_context, exrom, game, port, layout):
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine();
            m.loadCartridge(regressionCRT(0, {exrom}, {game}));
            const addresses = [0x8000, 0xA000, 0xD000, 0xE000];
            addresses.forEach((addr, i) => m.ram[addr] = 0x11 + i);
            m.ram[0x1000] = 0x51;
            m.ram[0xC000] = 0x52;
            m.writeIO(0xD000, 0x66);
            m.write(0, 0x2F);
            m.write(1, {port});
            const expected = Array.from({json.dumps(layout)}, (kind, i) => {{
                const addr = addresses[i];
                switch (kind) {{
                    case 'R': return m.ram[addr];
                    case 'B': return rom_basic[addr & 0x1FFF];
                    case 'C': return rom_chars[addr & 0x0FFF];
                    case 'I': return 0x66;
                    case 'K': return rom_kernal[addr & 0x1FFF];
                    case 'L': return 0xA5;
                    case 'H': return 0x5A;
                    case 'O': return 0xFF;
                }}
            }});
            return {{
                read: addresses.map(addr => m.read(addr)),
                peek: addresses.map(addr => m.peek(addr)),
                expected,
                holes: [m.read(0x1000), m.read(0xC000)]
            }};
        }})()""",
    )
    assert result["read"] == result["expected"]
    assert result["peek"] == result["expected"]
    assert result["holes"] == (
        [0xFF, 0xFF] if (exrom, game) == (1, 0) else [0x51, 0x52]
    )


def test_cartridge_mode_changes_and_reset_rebuild_page_map(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.loadCartridge(regressionCRT());
            const ultimax = [m.read(0x8000), m.read(0xE000), m.cpu.PC];
            m.write(0xDE02, 7);
            const mode16K = {
                low: m.read(0x8000), high: m.read(0xA000),
                kernal: m.read(0xE000) === rom_kernal[0],
                ultimax: m.cartridge.ultimaxMode
            };
            m.write(0xDE02, 4);
            const off = {
                low: m.read(0x8000), basic: m.read(0xA000) === rom_basic[0],
                kernal: m.read(0xE000) === rom_kernal[0]
            };
            m.reset();
            const reset = [m.read(0x8000), m.read(0xE000), m.cpu.PC];
            m.write(1, 0);
            m.write(0xDE02, 7);
            return {
                ultimax, mode16K, off, reset,
                ultimaxIO: m.cartridge.easyFlashControl
            };
        })()""",
    )
    assert result["ultimax"] == [0xA5, 0x5A, 0xE000]
    assert result["mode16K"] == {
        "low": 0xA5,
        "high": 0x5A,
        "kernal": True,
        "ultimax": False,
    }
    assert result["off"] == {"low": 0, "basic": True, "kernal": True}
    assert result["reset"] == result["ultimax"]
    assert result["ultimaxIO"] == 7


def test_read_triggered_cartridge_disable_refreshes_map_without_peek_effects(
    machine_context,
):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.loadCartridge(regressionCRT(23, 0, 0));
            m.peek(0xDF00);
            const before = [m.cartridge.enabled, m.read(0xA000)];
            m.read(0xDF00);
            const after = {
                enabled: m.cartridge.enabled,
                basic: m.read(0xA000) === rom_basic[0]
            };
            m.reset();
            return {before, after, reset: m.read(0xA000)};
        })()""",
    )
    assert result["before"] == [True, 0x5A]
    assert result["after"] == {"enabled": False, "basic": True}
    assert result["reset"] == 0x5A


def test_peek_does_not_select_cartridge_banks(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.loadCartridge(regressionCRT(15, 0, 1));
            m.peek(0xDE01);
            const initial = [m.cartridge.currentBank, m.read(0x8000)];
            m.read(0xDE01);
            m.peekIO(0xDE00);
            const selected = m.cartridge.currentBank;
            m.read(0xDE00);
            return {initial, selected, restored: m.read(0x8000)};
        })()""",
    )
    assert result == {"initial": [0, 0xA5], "selected": 1, "restored": 0xA5}


@pytest.mark.parametrize(
    "control,exrom,game,ultimax",
    [
        (0, 1, 0, True),
        (4, 1, 1, False),
        (5, 1, 0, True),
        (6, 0, 1, False),
        (7, 0, 0, False),
    ],
)
def test_easyflash_control_line_polarity(
    machine_context, control, exrom, game, ultimax
):
    result = eval_json(
        machine_context,
        f"""(() => {{
            const m = regressionMachine();
            m.loadCartridge(regressionCRT());
            m.write(0xDE02, {control});
            return [
                m.cartridge.exrom, m.cartridge.game, m.cartridge.ultimaxMode,
                m.cartExrom, m.cartGame
            ];
        }})()""",
    )
    assert result == [exrom, game, ultimax, bool(exrom), bool(game)]


def test_ultimax_unmapped_writes_do_not_reach_physical_ram(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.loadCartridge(regressionCRT());
            const addresses = [0x1000, 0x8000, 0xA000, 0xC000, 0xE000];
            addresses.forEach(addr => m.ram[addr] = 0x23);
            addresses.forEach(addr => m.write(addr, 0x45));
            return addresses.map(addr => m.ram[addr]);
        })()""",
    )
    assert result == [0x23] * 5


def test_legacy_cartridge_api_shares_mapping_without_resetting_ram(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.ram[0x1000] = 0x42;
            const bytes = new Uint8Array(regressionCRT(0, 0, 0));
            const padded = new Uint8Array(bytes.length + 8);
            padded.set(bytes, 4);
            const info = m.loadCrt(padded.subarray(4, padded.length - 4));
            const loaded = [m.read(0x8000), m.read(0xA000), info.chips.length];
            m.removeCartridge();
            return {
                loaded,
                basic: m.read(0xA000) === rom_basic[0],
                remaining: m.getCartridgeInfo(),
                preservedRAM: m.ram[0x1000]
            };
        })()""",
    )
    assert result["loaded"] == [0xA5, 0x5A, 2]
    assert result["basic"]
    assert result["remaining"] is None
    assert result["preservedRAM"] == 0x42


def test_undocumented_nops_wrap_pc_within_16_bits(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(1, 0x30);
            m.ram[0xFFFE] = 0x0C; // TOP abs (3 bytes)
            m.cpu.PC = 0xFFFE;
            m.cpu.step();
            const topPC = m.cpu.PC;
            m.ram[0xFFFF] = 0x04; // DOP zp (2 bytes)
            m.cpu.PC = 0xFFFF;
            m.cpu.step();
            return {topPC, dopPC: m.cpu.PC};
        })()""",
    )
    assert result == {"topPC": 0x0001, "dopPC": 0x0001}


def test_cli_and_plp_delay_pending_irq_by_one_instruction(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(1, 0x35);
            m.ram[0xFFFE] = 0x00; m.ram[0xFFFF] = 0x03;
            m.ram[0x0300] = 0x40; // RTI
            // CLI; LDA #$42; NOP
            m.loadCode([0x58, 0xA9, 0x42, 0xEA], 0x0200);
            m.cpu.PC = 0x0200;
            m.cpu.P = 0x24; // I=1
            m.cpu.triggerIRQ();
            m.cpu.step(); // CLI
            m.cpu.step(); // Must run LDA #$42 before servicing IRQ
            const afterCliNext = {pc: m.cpu.PC, a: m.cpu.A};
            m.cpu.step(); // Now takes IRQ to $0300
            return {afterCliNext, irqPC: m.cpu.PC};
        })()""",
    )
    assert result == {"afterCliNext": {"pc": 0x0203, "a": 0x42}, "irqPC": 0x0300}


def test_arr_corrects_both_digits_in_decimal_mode(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.loadCode([0x6B, 0x99], 0x0200);
            m.cpu.A = 0xFF;
            m.cpu.P = 0x2C;
            m.cpu.step();
            return [m.cpu.A, m.cpu.P & 1];
        })()""",
    )
    assert result == [0xA2, 1]


def test_shy_uses_base_high_byte_on_page_crossing(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            // SHY $10FF,X with X=2, Y=$FF: baseHi=$10, val=$FF & $11 = $11, crosses -> $1101
            m.loadCode([0x9C, 0xFF, 0x10], 0x0200);
            m.cpu.PC = 0x0200;
            m.cpu.X = 0x02;
            m.cpu.Y = 0xFF;
            m.cpu.step();
            return {atCorruptedAddr: m.ram[0x1101], atNextPage: m.ram[0x1101]};
        })()""",
    )
    assert result["atCorruptedAddr"] == 0x11


def test_step_advances_cia_timers_and_raster_irq(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(0xD011, 0x1B);
            m.write(0xD012, 1);
            m.write(0xD01A, 1);
            m.write(0xDC04, 100);
            m.write(0xDC05, 0);
            m.write(0xDC0E, 0x11);
            m.vic.rasterCycle = 60;
            m.vic.lastRasterLine = 0;
            m.step(); // JMP $0200 (3 cycles) -> crosses to raster line 1
            m.step(); // Timer A starts counting after 3 cycles
            return {
                rasterLine: m.peek(0xD012),
                rasterIRQ: !!(m.vic.irqStatus & 1),
                timerA: m.cia1.timerACounter
            };
        })()""",
    )
    assert result == {"rasterLine": 1, "rasterIRQ": True, "timerA": 97}


def test_muted_sid_voice3_rng_still_advances(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine({audioEnabled: false});
            m.write(0xD40E, 0xFF);
            m.write(0xD40F, 0xFF);
            m.write(0xD412, 0x80); // Voice 3 noise
            const values = new Set();
            for (let i = 0; i < 10; i++) {
                m.runFrame();
                values.add(m.read(0xD41B));
            }
            return values.size;
        })()""",
    )
    assert result > 1


def test_cia2_clearing_icr_mask_keeps_latched_nmi_line_low(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine({cyclesPerFrame: 30});
            m.write(0xDD06, 1);
            m.write(0xDD07, 0);
            m.write(0xDD0D, 0x82);
            m.write(0xDD0F, 0x19);
            m.runFrame();
            const beforeMaskClear = m.cia2.nmiLine;
            m.write(0xDD0D, 0x7F); // Clear mask without reading $DD0D
            const afterMaskClear = m.cia2.nmiLine;
            m.read(0xDD0D);
            return {beforeMaskClear, afterMaskClear, afterAck: m.cia2.nmiLine};
        })()""",
    )
    assert result == {
        "beforeMaskClear": False,
        "afterMaskClear": False,
        "afterAck": True,
    }


def test_cartridge_4kb_ultimax_f000_truncated_header_and_warpspeed_reenable(
    machine_context,
):
    result = eval_json(
        machine_context,
        """(() => {
            // 1. 4KB Ultimax ROMH loaded at $F000
            const ultimax = new Uint8Array(0x40 + 16 + 0x1000);
            const uv = new DataView(ultimax.buffer);
            Array.from('C64 CARTRIDGE   ').forEach((c, i) => ultimax[i] = c.charCodeAt(0));
            uv.setUint32(0x10, 0x40);
            uv.setUint16(0x14, 0x0100);
            uv.setUint16(0x16, 0);
            ultimax[0x18] = 1; ultimax[0x19] = 0;
            Array.from('CHIP').forEach((c, i) => ultimax[0x40 + i] = c.charCodeAt(0));
            uv.setUint32(0x44, 16 + 0x1000);
            uv.setUint16(0x4C, 0xF000);
            uv.setUint16(0x4E, 0x1000);
            ultimax[0x50 + 0x0FFC] = 0x34;
            ultimax[0x50 + 0x0FFD] = 0xF1;
            const c1 = new Cartridge();
            const loaded4k = c1.load(ultimax.buffer);
            const vec = loaded4k ? (c1.read(0xFFFC) | (c1.read(0xFFFD) << 8)) : null;

            // 2. Truncated CRT with valid 16-byte signature returns false cleanly
            const trunc = new Uint8Array(20);
            Array.from('C64 CARTRIDGE   ').forEach((c, i) => trunc[i] = c.charCodeAt(0));
            const truncLoaded = new Cartridge().load(trunc.buffer);

            // 3. WarpSpeed can re-enable after disable
            const m = regressionMachine();
            m.loadCartridge(regressionCRT(16, 0, 1));
            m.write(0xDF00, 0);
            const disabled = m.cartridge.enabled;
            m.write(0xDE00, 0);
            const reenabled = m.cartridge.enabled;
            return {vec, truncLoaded, disabled, reenabled};
        })()""",
    )
    assert result == {
        "vec": 0xF134,
        "truncLoaded": False,
        "disabled": False,
        "reenabled": True,
    }


def cartridge_probe(ctx, body, kind, exrom=0, game=0):
    """Run body with m, a machine holding a cartridge whose banks differ."""
    return eval_json(
        ctx,
        f"""(() => {{
            const m = regressionMachine();
            m.loadCartridge(regressionCRT({kind}, {exrom}, {game}));
            const lines = () => [m.cartridge.exrom, m.cartridge.game];
            {body}
        }})()""",
    )


def test_crt_header_length_of_32_is_read_as_64(machine_context):
    assert (
        eval_json(
            machine_context,
            """(() => {
            const crt = regressionCRT(0, 0, 0);
            new DataView(crt).setUint32(0x10, 0x20);
            const cartridge = new Cartridge();
            return [cartridge.load(crt), cartridge.read(0x8000)];
        })()""",
        )
        == [True, 0xA5]
    )


@pytest.mark.parametrize(
    ("kind", "register", "off", "on"),
    [
        (7, 0xDE00, 0x86, 0x00),  # Fun Play
        (8, 0xDF00, 0x04, 0x00),  # Super Games
        (19, 0xDE00, 0x80, 0x00),  # Magic Desk
    ],
)
def test_cartridge_register_switches_the_rom_back_on(
    machine_context, kind, register, off, on
):
    assert (
        cartridge_probe(
            machine_context,
            f"""
        const seen = [m.read(0x8000)];
        m.write({register}, {off}); seen.push(m.read(0x8000));
        m.write({register}, {on}); seen.push(m.read(0x8000));
        return seen;
        """,
            kind,
        )
        == [0xA5, 0, 0xA5]
    )


@pytest.mark.parametrize(
    ("kind", "register", "lock", "unlock"),
    [
        (8, 0xDF00, 0x0C, 0x00),  # Super Games: off and locked
        (1, 0xDE00, 0x04, 0x00),  # Action Replay: off
        (3, 0xDFFF, 0xF0, 0x40),  # Final Cartridge III: lines released, hidden
    ],
)
def test_locked_cartridge_register_waits_for_a_reset(
    machine_context, kind, register, lock, unlock
):
    assert (
        cartridge_probe(
            machine_context,
            f"""
        m.write({register}, {lock});
        m.write({register}, {unlock});
        const locked = m.read(0x8000);
        m.reset();
        m.write(1, 0x37);
        return [locked, m.read(0x8000)];
        """,
            kind,
        )
        == [0, 0xA5]
    )


def test_action_replay_register_sets_lines_bank_and_ram(machine_context):
    result = cartridge_probe(
        machine_context,
        """
        const seen = {reset: lines()};
        for (const value of [0x01, 0x02, 0x03]) {
            m.write(0xDE00, value);
            seen[value] = lines();
        }
        m.write(0xDE00, 0x18);
        seen.bank = m.cartridge.currentBank;
        m.write(0xDE00, 0x20);
        m.write(0x9F05, 0x77);
        seen.ram = [m.read(0x9F05), m.read(0xDF05), m.ram[0x9F05]];
        m.write(0xDF06, 0x66);
        seen.io2 = m.read(0x9F06);
        m.write(0xDE00, 0x00);
        seen.rom = [m.read(0x9F05), m.read(0xDF05)];
        return seen;
        """,
        1,
    )
    assert result == {
        "reset": [0, 1],
        "1": [0, 0],
        "2": [1, 1],
        "3": [1, 0],
        "bank": 3,
        "ram": [0x77, 0x77, 0x77],
        "io2": 0x66,
        "rom": [0xA5, 0xA5],
    }


@pytest.mark.parametrize(("kind", "at_a000"), [(9, 0x77), (1, 0x94)])
def test_only_atomic_power_puts_its_ram_at_a000(machine_context, kind, at_a000):
    """An Action Replay given $22 releases the lines, leaving BASIC there."""
    assert (
        cartridge_probe(
            machine_context,
            """
            m.write(0xDE00, 0x22);
            m.write(0xA000, 0x77);
            return m.read(0xA000);
            """,
            kind,
        )
        == at_a000
    )


def test_final_cartridge_iii_register_sets_bank_lines_and_nmi(machine_context):
    result = cartridge_probe(
        machine_context,
        """
        const seen = {reset: lines()};
        for (const value of [0x42, 0x50, 0x60, 0x70]) {
            m.write(0xDFFF, value);
            seen[value] = [m.cartridge.currentBank, ...lines()];
        }
        seen.nmi = [m.cia2.nmiLine];
        m.write(0xDFFF, 0x30); seen.nmi.push(m.cia2.nmiLine);
        m.write(0xDFFF, 0x70); seen.nmi.push(m.cia2.nmiLine);
        return seen;
        """,
        3,
    )
    assert result == {
        "reset": [0, 0],
        "66": [2, 0, 0],
        "80": [0, 1, 0],
        "96": [0, 0, 1],
        "112": [0, 1, 1],
        "nmi": [True, False, True],
    }


TOD_HELPERS = """
    const m = regressionMachine();
    const set = (base, h, min, s, t) => {
        m.write(base + 11, h); m.write(base + 10, min);
        m.write(base + 9, s); m.write(base + 8, t);
    };
    const get = base => [11, 10, 9, 8].map(reg => m.read(base + reg));
    const tenths = count => {
        for (let i = 0; i < count; i++) m.advanceHardware(98525);
    };
"""


@pytest.mark.parametrize("base", [0xDC00, 0xDD00])
@pytest.mark.parametrize(
    ("before", "after"),
    [
        ((0x09, 0x59, 0x59, 9), [0x10, 0, 0, 0]),
        ((0x11, 0x59, 0x59, 9), [0x92, 0, 0, 0]),
        ((0x91, 0x59, 0x59, 9), [0x12, 0, 0, 0]),
        ((0x01, 0x09, 0x59, 9), [0x01, 0x10, 0, 0]),
    ],
)
def test_time_of_day_clock_carries_in_bcd(machine_context, base, before, after):
    result = eval_json(
        machine_context,
        f"""(() => {{
            {TOD_HELPERS}
            m.write({base} + 14, 0x80);
            set({base}, ...{json.dumps(before)});
            tenths(1);
            return get({base});
        }})()""",
    )
    assert result == after


def test_time_of_day_divider_follows_cra_bit_7(machine_context):
    """PAL mains is 50 Hz: dividing by 6 runs the clock at 5/6 speed."""
    result = eval_json(
        machine_context,
        f"""(() => {{
            {TOD_HELPERS}
            m.write(0xDC0E, 0x80);
            m.write(0xDD0E, 0x00);
            set(0xDC00, 1, 0, 0, 0);
            set(0xDD00, 1, 0, 0, 0);
            tenths(60);
            return [get(0xDC00), get(0xDD00)];
        }})()""",
    )
    assert result == [[1, 0, 6, 0], [1, 0, 5, 0]]


def test_time_of_day_latches_on_hours_and_stops_while_being_set(machine_context):
    result = eval_json(
        machine_context,
        f"""(() => {{
            {TOD_HELPERS}
            m.write(0xDC0E, 0x80);
            set(0xDC00, 1, 0, 0, 0);
            m.read(0xDC0B);
            tenths(12);
            const latched = [m.read(0xDC09), m.read(0xDC08)];
            const live = [m.read(0xDC09), m.read(0xDC08)];
            m.write(0xDC0B, 2);
            tenths(12);
            const stopped = get(0xDC00);
            m.write(0xDC08, 0);
            tenths(3);
            return {{latched, live, stopped, restarted: get(0xDC00)}};
        }})()""",
    )
    assert result == {
        "latched": [0, 0],
        "live": [1, 2],
        "stopped": [2, 0, 1, 2],
        "restarted": [2, 0, 1, 3],
    }


def test_time_of_day_alarm_interrupts_on_both_cias(machine_context):
    result = eval_json(
        machine_context,
        f"""(() => {{
            {TOD_HELPERS}
            for (const base of [0xDC00, 0xDD00]) {{
                m.write(base + 14, 0x80);
                m.write(base + 15, 0x80);
                set(base, 1, 0, 0, 2);
                m.write(base + 15, 0);
                set(base, 1, 0, 0, 0);
                m.read(base + 13); // Setting the alarm passed through 1:00:00.0
                m.write(base + 13, 0x84);
            }}
            tenths(1);
            const before = [m.cia1.icrData, m.cia2.nmiLine];
            tenths(1);
            return {{before, clock: get(0xDC00), nmiLine: m.cia2.nmiLine,
                     icr: [m.read(0xDC0D), m.read(0xDD0D)]}};
        }})()""",
    )
    assert result == {
        "before": [0, True],
        "clock": [1, 0, 0, 2],
        "nmiLine": False,
        "icr": [0x84, 0x84],
    }


def test_moving_the_raster_compare_onto_the_current_line_matches(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.write(0xD011, 0x1B);
            m.write(0xD012, 200);
            m.advanceHardware(63 * 100);
            m.write(0xD019, 0xFF);
            const seen = [];
            for (const line of [101, 100, 100]) {
                m.write(0xD012, line);
                seen.push(m.vic.irqStatus & 1);
                m.write(0xD019, 0xFF);
            }
            return {line: m.vic.lastRasterLine, seen};
        })()""",
    )
    assert result == {"line": 100, "seen": [0, 1, 0]}


def build_crt(chips: list[tuple], hw_type: int = 0, exrom: int = 0, game: int = 0):
    """A CRT file from (bank, address, declared size, packet length, bytes) chips."""
    data = bytearray(b"C64 CARTRIDGE   " + (0x40).to_bytes(4, "big"))
    data += (0x100).to_bytes(2, "big") + hw_type.to_bytes(2, "big")
    data += bytes([exrom, game]) + bytes(0x40 - 0x1A)
    for bank, address, size, packet, rom in chips:
        data += b"CHIP" + packet.to_bytes(4, "big") + bytes(2)
        for word in (bank, address, size):
            data += word.to_bytes(2, "big")
        data += rom
    return list(data)


def boot_crt(context, data: list[int], setup: str = "") -> None:
    context.eval(
        f"""var m = new C64Machine({{audioEnabled: false}});
        var inserted = m.loadCartridge(new Uint8Array({data}).buffer);
        {setup}"""
    )


@pytest.mark.parametrize("packet", [0, 0x2000, 0x4010])
def test_a_wrong_chip_packet_length_does_not_lose_the_next_chip(
    machine_context, packet
):
    data = build_crt(
        [
            (0, 0x8000, 0x2000, packet, bytes([0x11]) * 0x2000),
            (0, 0xA000, 0x2000, 0x2010, bytes([0x22]) * 0x2000),
        ]
    )
    boot_crt(machine_context, data)
    assert machine_context.eval("inserted") is True
    assert machine_context.eval("m.read(0x9FFF)") == 0x11
    assert machine_context.eval("m.read(0xA000)") == 0x22


def test_a_chip_cut_short_at_8k_is_kept_and_an_odd_cut_is_refused(machine_context):
    whole = build_crt([(0, 0x8000, 0x4000, 0x4010, bytes([0x33]) * 0x2000)], game=1)
    boot_crt(machine_context, whole)
    assert machine_context.eval("inserted") is True
    assert machine_context.eval("m.read(0x9FFF)") == 0x33

    machine_context.eval(
        f"var refused = new Cartridge().load(new Uint8Array({whole[:-100]}).buffer)"
    )
    assert machine_context.eval("refused") is False


def test_a_bare_rom_dump_loads_only_with_the_autostart_mark(machine_context):
    rom = [0x09, 0x80, 0x09, 0x80, 0xC3, 0xC2, 0xCD, 0x38, 0x30] + [0xEA] * 0x1FF7
    boot_crt(machine_context, rom)
    assert machine_context.eval("inserted") is True
    assert machine_context.eval("m.read(0x8004)") == 0xC3

    rom[4] = 0
    machine_context.eval(
        f"var refused = new Cartridge().load(new Uint8Array({rom}).buffer)"
    )
    assert machine_context.eval("refused") is False


def test_a_cartridge_starts_from_power_on_ram_and_port(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            const without = [m.ram[0], m.ram[0x1040]];
            m.loadCartridge(regressionCRT());
            return {without, port: m.ram[0], stripes: [m.ram[0x1000], m.ram[0x1040]]};
        })()""",
    )
    assert result == {"without": [0x2F, 0], "port": 0, "stripes": [0, 0xFF]}


def test_the_vic_sees_ultimax_rom_and_no_character_rom(machine_context):
    result = eval_json(
        machine_context,
        """(() => {
            const m = regressionMachine();
            m.loadCartridge(regressionCRT());
            m.ram[0x1008] = 0x81;
            const ultimax = [vicFetch(m, 0x3000), vicFetch(m, 0x1008)];
            m.cartridge.setLines(0, 0);
            m.updateCartridgeMapping();
            m.ram[0x3000] = 0x42;
            return {ultimax, normal: [vicFetch(m, 0x3000), vicFetch(m, 0x1008)],
                glyph: rom_chars[8]};
        })()""",
    )
    assert result["ultimax"] == [0x5A, 0x81]
    assert result["normal"] == [0x42, result["glyph"]]


def test_epyx_fastload_hides_itself_and_io_brings_it_back(machine_context):
    rom = bytes([0x44]) * 0x2000
    data = build_crt([(0, 0x8000, 0x2000, 0x2010, rom)], hw_type=10, game=1)
    boot_crt(machine_context, data, "m.write(0x8000, 0x99);")
    result = eval_json(
        machine_context,
        """(() => {
            const on = m.read(0x8000);
            m.cpu.cycles += 1000;
            const hidden = m.read(0x8000);
            m.read(0xDE00);
            return [on, hidden, m.read(0x8000), m.read(0xDF00)];
        })()""",
    )
    assert result == [0x44, 0x99, 0x44, 0x44]


def test_westermann_drops_to_8k_on_an_io2_read(machine_context):
    data = build_crt([(0, 0x8000, 0x4000, 0x4010, bytes([0x55]) * 0x4000)], hw_type=11)
    boot_crt(machine_context, data, "m.write(1, 7); m.write(0, 0x2F);")
    result = eval_json(
        machine_context,
        "[m.read(0xA000), m.read(0xDF00), m.read(0xA000), m.read(0x8000)]",
    )
    assert result[0] == 0x55
    assert result[2] != 0x55
    assert result[3] == 0x55


def test_super_snapshot_5_mirrors_its_selected_bank_at_io1(machine_context):
    chips = [
        (bank, 0x8000, 0x4000, 0x4010, bytes([0x60 + bank]) * 0x4000)
        for bank in range(4)
    ]
    boot_crt(machine_context, build_crt(chips, hw_type=20, exrom=1, game=1))
    result = eval_json(
        machine_context,
        """(() => {
            const first = m.read(0xDE00);
            m.write(0xDE00, 0x06);
            return [first, m.read(0xDE00), m.read(0x8000)];
        })()""",
    )
    assert result == [0x60, 0x61, 0x61]
