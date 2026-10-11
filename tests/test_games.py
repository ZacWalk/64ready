"""The games on the Games page: each assembles, and plays on a real C64."""

import json
from pathlib import Path

import pytest

from tests.test_utils import STATIC_DIR, create_c64_context, load_js_modules

GAMES_DIR = STATIC_DIR / "games"
GAMES = json.loads((GAMES_DIR / "index.json").read_text(encoding="utf-8"))["examples"]
# The page tells players a saved game starts with SYS 2064.
GAME_START = 2064


def test_the_library_lists_every_game_file():
    listed = sorted(game["file"] for game in GAMES)
    assert listed == sorted(path.name for path in GAMES_DIR.glob("*.asm"))
    assert len({game["id"] for game in GAMES}) == len(GAMES)
    assert [game["id"] for game in GAMES] == [
        "nishikado",
        "rockfall",
        "shigeru",
        "karaja",
        "rat72",
    ]


def test_game_styles_use_generic_genres_not_third_party_titles():
    forbidden = (
        "r-type",
        "space invaders",
        "boulder dash",
        "mario",
        "giana",
        "pitfall",
        "international karate",
    )
    for game in GAMES:
        style = game["style"].lower()
        assert not any(name in style for name in forbidden), game["style"]


@pytest.fixture(scope="module")
def c64():
    ctx = create_c64_context()
    load_js_modules(ctx, ["assembler.js"])
    ctx.eval(
        """
        const READY = [18, 5, 1, 4, 25, 46];
        function atReady(machine) {
            for (let a = 0x400; a < 0x7e8 - READY.length; a++) {
                if (READY.every((code, i) => machine.peek(a + i) === code)) return true;
            }
            return false;
        }

        // Boot, enter the game as the lab does (like SYS, with I clear),
        // leave it on its title screen, then press fire to start a game.
        function playGame(source) {
            const result = new Assembler().assemble(source);
            if (!result.success) {
                return { errors: result.errors.map(e => `${e.lineNum}: ${e.message}`) };
            }
            const machine = new C64Machine({ audioEnabled: false });
            for (let frame = 0; frame < 300 && !atReady(machine); frame++) machine.runFrame();
            const cpu = machine.cpu;
            const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
            for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
            cpu.P &= ~(4 | 8);
            machine.loadCode(result.bytes, result.startAddress);
            cpu.PC = result.startAddress;

            const end = result.startAddress + result.bytes.length;
            const ownsIrq = () => {
                const vector = machine.peek(0x314) | (machine.peek(0x315) << 8);
                return vector >= result.startAddress && vector < end;
            };
            const screen = () => Array.from({ length: 1000 }, (_, i) => machine.peek(0x400 + i));
            const run = frames => {
                for (let i = 0; i < frames && !cpu.halted; i++) machine.runFrame();
            };

            run(100);
            const title = screen();
            const titleOwnsIrq = ownsIrq();
            machine.setJoystickButton(2, 'fire', true);
            run(5);
            machine.setJoystickButton(2, 'fire', false);
            run(150);
            const playing = screen();
            return {
                errors: [],
                start: result.startAddress,
                halted: cpu.halted,
                title,
                titleOwnsIrq,
                playingOwnsIrq: ownsIrq(),
                screenChanged: playing.some((code, i) => code !== title[i])
            };
        }
        """
    )
    return ctx


@pytest.mark.parametrize("game", GAMES, ids=[game["id"] for game in GAMES])
def test_game_assembles_and_plays(c64, game):
    source = (GAMES_DIR / game["file"]).read_text(encoding="utf-8")
    result = json.loads(c64.eval(f"JSON.stringify(playGame({json.dumps(source)}))"))
    assert result["errors"] == []
    assert result["start"] == GAME_START
    assert not result["halted"]
    # Each game runs from its own raster interrupt, title screen included...
    assert result["titleOwnsIrq"]
    # ...and fire starts a game that is still running.
    assert result["screenChanged"]
    assert result["playingOwnsIrq"]
    if game["id"] == "rat72":
        website_screen_codes = bytes(ord(char) & 0x3F for char in "ZACWALK.COM")
        assert website_screen_codes not in bytes(result["title"])


def test_rockfall_runstop_restarts_a_trapped_cave(c64):
    source = (GAMES_DIR / "rockfall.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const machine = new C64Machine({{ audioEnabled: false }});
                for (let f = 0; f < 300 && !atReady(machine); f++) machine.runFrame();
                const cpu = machine.cpu;
                const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                cpu.P &= ~(4 | 8);
                machine.loadCode(assembled.bytes, assembled.startAddress);
                cpu.PC = assembled.startAddress;
                const run = n => {{ for (let i = 0; i < n; i++) machine.runFrame(); }};
                run(60);
                machine.setJoystickButton(2, 'fire', true);
                run(4);
                machine.setJoystickButton(2, 'fire', false);
                run(20);
                const deadBefore = machine.ram[0x17];
                const livesBefore = machine.ram[0x29];
                // Press RUN/STOP (row 7, col 7) to abandon a trapped cave.
                machine.setKey(7, 7, true);
                run(5);
                machine.setKey(7, 7, false);
                const deadAfter = machine.ram[0x17];
                run(115);
                return {{ deadBefore, deadAfter, livesBefore, livesAfter: machine.ram[0x29] }};
            }})())"""
        )
    )
    assert result["deadBefore"] == 0
    assert result["deadAfter"] > 0
    assert result["livesAfter"] == result["livesBefore"] - 1


def test_nishikado_scales_late_wave_speed_and_allows_two_shots(c64):
    source = (GAMES_DIR / "nishikado.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                if (!assembled.success) throw new Error(assembled.errors.map(e => e.message).join('; '));
                const S = assembled.symbols;
                function startWave(waveNum) {{
                    const m = new C64Machine({{ audioEnabled: false }});
                    for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
                    const cpu = m.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    m.loadCode(assembled.bytes, assembled.startAddress);
                    cpu.PC = assembled.startAddress;
                    for (let f = 0; f < 40; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 4; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', false);
                    for (let f = 0; f < 10; f++) m.runFrame();
                    m.ram[S.WAVE] = waveNum;
                    return m;
                }}

                // Measure step_timer with 1 alien left on Wave 1 vs Wave 6.
                function lastAlienDelay(waveNum) {{
                    const m = startWave(waveNum);
                    for (let i = 1; i < 40; i++) m.ram[S.ALIVE + i] = 0;
                    m.ram[S.ALIVE] = 1;
                    m.ram[S.ALIVE_COUNT] = 1;
                    m.ram[S.STEP_TIMER] = 1;
                    m.runFrame();
                    return m.ram[S.STEP_TIMER];
                }}
                const wave1Delay = lastAlienDelay(1);
                const wave6Delay = lastAlienDelay(6);

                // Holding fire launches 2 simultaneous player shots (sprites 1 and 2).
                const m2 = startWave(1);
                m2.setJoystickButton(2, 'fire', true);
                let maxSimultaneous = 0;
                const shotMask = (1 << S.S_SHOT) | (1 << (S.S_SHOT + 1));
                for (let f = 0; f < 25; f++) {{
                    m2.runFrame();
                    const on = m2.ram[S.SPR_ON] & shotMask;
                    const count = ((on >> S.S_SHOT) & 1) + ((on >> (S.S_SHOT + 1)) & 1);
                    if (count > maxSimultaneous) maxSimultaneous = count;
                }}
                return {{ wave1Delay, wave6Delay, maxSimultaneous, maxShots: S.MAX_SHOTS }};
            }})())"""
        )
    )
    assert result["wave1Delay"] >= 8
    assert result["wave6Delay"] <= 2
    assert result["wave1Delay"] > result["wave6Delay"]
    assert result["maxShots"] == 2
    assert result["maxSimultaneous"] == 2


def test_karaja_still_moves_while_fire_stays_held_after_an_attack(c64):
    source = (GAMES_DIR / "karaja.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const machine = new C64Machine({{ audioEnabled: false }});
                for (let f = 0; f < 300 && !atReady(machine); f++) machine.runFrame();
                const cpu = machine.cpu;
                const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                cpu.P &= ~(4 | 8);
                machine.loadCode(assembled.bytes, assembled.startAddress);
                cpu.PC = assembled.startAddress;
                const run = n => {{ for (let i = 0; i < n; i++) machine.runFrame(); }};
                run(40);
                machine.setJoystickButton(2, 'fire', true);
                run(4);
                machine.setJoystickButton(2, 'fire', false);
                // Wait past the bow + calm koto start tune + gong pause (~160 frames)
                run(170);
                // Attack with fire, then keep fire held while pulling back (left).
                const xBefore = machine.ram[0xC040];
                machine.setJoystickButton(2, 'fire', true);
                run(20);
                machine.setJoystickButton(2, 'left', true);
                run(12);
                const xAfter = machine.ram[0xC040];
                machine.setJoystickButton(2, 'left', false);
                machine.setJoystickButton(2, 'fire', false);
                return {{ xBefore, xAfter }};
            }})())"""
        )
    )
    assert result["xAfter"] < result["xBefore"]


def test_shigeru_obstacle_runner_ropes_kappas_and_mirroring(c64):
    source = (GAMES_DIR / "shigeru.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                if (!assembled.success) throw new Error(assembled.errors.map(e => e.message).join('; '));
                const S = assembled.symbols;
                function startStage1() {{
                    const m = new C64Machine({{ audioEnabled: false }});
                    for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
                    const cpu = m.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    m.loadCode(assembled.bytes, assembled.startAddress);
                    cpu.PC = assembled.startAddress;
                    for (let f = 0; f < 40; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 4; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', false);
                    for (let f = 0; f < 220 && m.ram[S.GROUND_SPLIT] === 0; f++) m.runFrame();
                    return m;
                }}
                function warpCol(m, col) {{
                    m.ram[S.CHECKPOINT] = col;
                    m.ram[S.CHECK_COL] = col;
                    m.ram[S.HERO_STATE] = 1;
                    m.ram[S.STATE_TIMER] = 1;
                    for (let f = 0; f < 6; f++) m.runFrame();
                }}

                // 1. Coyote time jump + on-demand left-facing Karaja hero mirroring.
                const m1 = startStage1();
                m1.setJoystickButton(2, 'left', true);
                for (let f = 0; f < 6; f++) m1.runFrame();
                m1.setJoystickButton(2, 'left', false);
                const mirroredLeft = m1.ram[S.HERO_LAST_L] !== 0xFF;
                m1.ram[S.PY] -= 2;
                m1.ram[S.ON_GROUND] = 0;
                m1.ram[S.COYOTE] = 4;
                m1.ram[S.VY_LO] = 0;
                m1.ram[S.VY_HI] = 0;
                m1.ram[S.JUMP_ARMED] = 1;
                m1.setJoystickButton(2, 'up', true);
                for (let f = 0; f < 2; f++) m1.runFrame();
                const vyHi = m1.ram[S.VY_HI];
                m1.setJoystickButton(2, 'up', false);

                // 2. Swinging bamboo temple rope: grab mid-air (POSE_SWING) and vault cleanly onto far bank.
                const m2 = startStage1();
                warpCol(m2, 39);
                m2.setJoystickButton(2, 'right', true);
                let grabbed = false, swingPose = false, vaulted = false, landedFarBank = false;
                for (let f = 0; f < 130; f++) {{
                    const px = m2.ram[S.PX] | (m2.ram[S.PX + 1] << 8);
                    if (!grabbed && px >= 654 && m2.ram[S.ON_GROUND]) m2.setJoystickButton(2, 'up', true);
                    if (!grabbed && !m2.ram[S.ON_GROUND] && px >= 674) m2.setJoystickButton(2, 'up', false);
                    if (grabbed && !vaulted) {{
                        const tipX = m2.ram[S.ROPE_TIP_X] | (m2.ram[S.ROPE_TIP_X + 1] << 8);
                        if (tipX >= 742) m2.setJoystickButton(2, 'up', true);
                    }}
                    m2.runFrame();
                    if (m2.ram[S.ON_ROPE]) {{
                        grabbed = true;
                        if (m2.ram[S.HERO_POSE] === S.POSE_SWING) swingPose = true;
                    }} else if (grabbed && !vaulted) {{
                        vaulted = true;
                        m2.setJoystickButton(2, 'up', false);
                    }}
                    const pxNow = m2.ram[S.PX] | (m2.ram[S.PX + 1] << 8);
                    if (vaulted && pxNow >= 768 && m2.ram[S.ON_GROUND] && m2.ram[S.HERO_STATE] === 0) {{
                        landedFarBank = true;
                        break;
                    }}
                }}
                m2.setJoystickButton(2, 'right', false);

                // 3. Snapping river kappa: safe platform while closed, lethal when jaws snap open.
                const m3 = startStage1();
                warpCol(m3, 69);
                while ((m3.ram[S.FRAME_COUNT] & 0x7F) > 12) m3.runFrame();
                m3.setJoystickButton(2, 'right', true);
                let safeKappa = false;
                for (let f = 0; f < 55; f++) {{
                    const px = m3.ram[S.PX] | (m3.ram[S.PX + 1] << 8);
                    if (px >= 1138 && px <= 1146 && m3.ram[S.ON_GROUND]) m3.setJoystickButton(2, 'up', true);
                    if (px >= 1154) m3.setJoystickButton(2, 'up', false);
                    m3.runFrame();
                    if (px >= 1170 && px <= 1205 && m3.ram[S.ON_GROUND] && m3.ram[S.HERO_STATE] === 0) {{
                        safeKappa = true;
                        m3.setJoystickButton(2, 'right', false);
                        break;
                    }}
                }}
                let openKappaHurt = false;
                for (let f = 0; f < 110; f++) {{
                    m3.runFrame();
                    if (m3.ram[S.HERO_STATE] === 1) {{ openKappaHurt = true; break; }}
                }}

                // 4. Flaming brazier hazard & Torii shrine finish with BCD time bonus.
                const m4 = startStage1();
                warpCol(m4, 29);
                m4.setJoystickButton(2, 'right', true);
                let brazierHurt = false;
                for (let f = 0; f < 30; f++) {{
                    m4.runFrame();
                    if (m4.ram[S.HERO_STATE] === 1) {{ brazierHurt = true; break; }}
                }}
                warpCol(m4, 118);
                let toriiCleared = false;
                for (let f = 0; f < 40; f++) {{
                    m4.runFrame();
                    if (m4.ram[S.HERO_STATE] === 2) {{ toriiCleared = true; m4.runFrame(); break; }}
                }}
                const clearScoreHi = m4.ram[S.SCORE + 1];
                const clearScoreLo = m4.ram[S.SCORE];

                return {{
                    mirroredLeft, vyHi, grabbed, swingPose, vaulted, landedFarBank,
                    safeKappa, openKappaHurt, brazierHurt, toriiCleared,
                    clearScoreHi, clearScoreLo, numLevels: S.NUM_LEVELS,
                }};
            }})())"""
        )
    )
    assert result["mirroredLeft"]
    assert result["vyHi"] >= 0xF0
    assert (
        result["grabbed"]
        and result["swingPose"]
        and result["vaulted"]
        and result["landedFarBank"]
    )
    assert result["safeKappa"] and result["openKappaHurt"]
    assert result["brazierHurt"] and result["toriiCleared"]
    assert result["clearScoreHi"] == 0x11 and result["clearScoreLo"] == 0x50
    assert result["numLevels"] == 3


def test_rat72_prioritises_down_shots_at_weapon_2_and_max_upgrade(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const S = assembled.symbols;
                function startPlaying() {{
                    const machine = new C64Machine({{ audioEnabled: false }});
                    for (let f = 0; f < 300 && !atReady(machine); f++) machine.runFrame();
                    const cpu = machine.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    machine.loadCode(assembled.bytes, assembled.startAddress);
                    cpu.PC = assembled.startAddress;
                    for (let f = 0; f < 100; f++) machine.runFrame();
                    machine.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 6; f++) machine.runFrame();
                    machine.setJoystickButton(2, 'fire', false);
                    for (let f = 0; f < 250 && (machine.ram[S.STATE] !== 2 || machine.ram[S.P_FLYIN]); f++) {{
                        machine.runFrame();
                    }}
                    return machine;
                }}

                // Weapon 2 (first upgrade) fires one straight shot and one downward shot.
                const m2 = startPlaying();
                const w2Shots = [];
                let w2Volleys = 0;
                const step2 = m2.cpu.step.bind(m2.cpu);
                m2.cpu.step = () => {{
                    if (m2.cpu.PC === S.VOLLEY) w2Volleys++;
                    if (m2.cpu.PC === S.AS_FREE && w2Volleys === 1) {{
                        const vy = m2.ram[S.T4] >= 128 ? m2.ram[S.T4] - 256 : m2.ram[S.T4];
                        w2Shots.push({{ vy }});
                    }}
                    return step2();
                }};
                m2.ram[S.P_WEAPON] = 2;
                m2.ram[S.P_PODS] = 0;
                m2.ram[S.P_COOL] = 0;
                m2.ram[S.P_INVULN] = 100;
                m2.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 10 && w2Volleys === 0; f++) m2.runFrame();

                // At weapon 4 + 2 pods firing continuously from the left edge, down shots
                // are never dropped and the 24-slot shot pool is used.
                const m4 = startPlaying();
                let downAttempted = 0;
                let downPlaced = 0;
                let maxActive = 0;
                let lastWasDown = false;
                const step4 = m4.cpu.step.bind(m4.cpu);
                m4.cpu.step = () => {{
                    if (m4.cpu.PC === S.AS_PLACE) {{
                        const vy = m4.ram[S.T4];
                        lastWasDown = m4.cpu.A === 1 && vy > 0 && vy < 128;
                        if (lastWasDown) downAttempted++;
                    }}
                    if (m4.cpu.PC === S.AS_FREE && lastWasDown) downPlaced++;
                    return step4();
                }};
                m4.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 200; f++) {{
                    m4.ram[S.P_INVULN] = 100;
                    m4.ram[S.P_WEAPON] = 4;
                    m4.ram[S.P_PODS] = 2;
                    m4.ram[S.P_X] = 50;
                    m4.ram[S.P_Y] = 100;
                    m4.runFrame();
                    let active = 0;
                    for (let i = 0; i < S.MAX_SHOTS; i++) if (m4.ram[S.S_KIND + i]) active++;
                    if (active > maxActive) maxActive = active;
                }}
                return {{ w2Shots, downAttempted, downPlaced, maxActive, maxShots: S.MAX_SHOTS }};
            }})())"""
        )
    )
    assert len(result["w2Shots"]) == 2
    assert any(shot["vy"] > 0 for shot in result["w2Shots"])
    assert any(shot["vy"] == 0 for shot in result["w2Shots"])
    assert result["maxShots"] == 24
    assert result["maxActive"] > 16
    assert result["downAttempted"] >= 20
    assert result["downPlaced"] == result["downAttempted"]


def test_rat72_music_stop_obj_cap_1up_popup_dying_boss_and_stage_10(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const S = assembled.symbols;
                function boot() {{
                    const machine = new C64Machine({{ audioEnabled: false }});
                    for (let f = 0; f < 300 && !atReady(machine); f++) machine.runFrame();
                    const cpu = machine.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    machine.loadCode(assembled.bytes, assembled.startAddress);
                    cpu.PC = assembled.startAddress;
                    return machine;
                }}
                function startPlaying(machine) {{
                    for (let f = 0; f < 100; f++) machine.runFrame();
                    machine.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 6; f++) machine.runFrame();
                    machine.setJoystickButton(2, 'fire', false);
                    for (let f = 0; f < 250 && (machine.ram[S.STATE] !== 2 || machine.ram[S.P_FLYIN]); f++) {{
                        machine.runFrame();
                    }}
                }}

                // 1. TUNE_STOP ($FE) actually reaches MUSIC_STOP and releases all voice gates.
                const m1 = boot();
                let icStop = 0;
                const step1 = m1.cpu.step.bind(m1.cpu);
                m1.cpu.step = () => {{
                    if (m1.cpu.PC === S.IC_STOP) icStop++;
                    return step1();
                }};
                startPlaying(m1);
                icStop = 0;
                const anyGate = () => m1.sid.voice.some(v => v.envelope().gate) ? 1 : 0;
                let playingBeforeStop = 0;
                for (let f = 0; f < 10; f++) {{
                    m1.runFrame();
                    if (anyGate()) playingBeforeStop = 1;
                }}
                m1.ram[S.TUNE_REQ] = S.TUNE_STOP;
                for (let f = 0; f < 5; f++) m1.runFrame();
                const playingAfterStop = anyGate();
                const tuneReqAfterStop = m1.ram[S.TUNE_REQ];

                // 2. put_here caps at MAX_OBJ (255) without wrapping during ST_WARNING.
                const m2 = boot();
                startPlaying(m2);
                m2.ram[S.SCROLL_X] = m2.ram[S.STAGE_LEN];
                m2.ram[S.SCROLL_X + 1] = m2.ram[S.STAGE_LEN + 1];
                for (let f = 0; f < 5; f++) m2.runFrame();
                m2.ram[S.S_TOP] = 24;
                for (let i = 0; i < 24; i++) {{
                    m2.ram[S.S_KIND + i] = 1;
                    m2.ram[S.S_X + i] = 40 + (i % 12) * 8;
                    m2.ram[S.S_Y + i] = 32 + 14 * 8 + Math.floor(i / 12) * 8;
                    m2.ram[S.S_VX + i] = 0;
                    m2.ram[S.S_VXF + i] = 0;
                    m2.ram[S.S_VY + i] = 0;
                    m2.ram[S.S_VYF + i] = 0;
                }}
                m2.ram[S.BL_N] = 30;
                const xsBase = m2.ram[S.XS_BASE];
                for (let i = 0; i < 30; i++) {{
                    m2.ram[S.BL_KIND + i] = 1;
                    m2.ram[S.BL_X + i] = xsBase + 3 + (i % 12) * 12;
                    m2.ram[S.BL_Y + i] = 32 + 16 * 8 + Math.floor(i / 12) * 8;
                    m2.ram[S.BL_VX + i] = 0;
                    m2.ram[S.BL_VXF + i] = 0;
                    m2.ram[S.BL_VY + i] = 0;
                    m2.ram[S.BL_VYF + i] = 0;
                }}
                let objWrapped = false;
                let peakObj = 0;
                const step2 = m2.cpu.step.bind(m2.cpu);
                m2.cpu.step = () => {{
                    const n = m2.ram[S.OBJ_N];
                    if (n > peakObj) peakObj = n;
                    if (m2.cpu.PC === S.PUT_HERE && n < m2.ram[S.CARD_N]) objWrapped = true;
                    return step2();
                }};
                for (let f = 0; f < 5; f++) m2.runFrame();

                // 3. Earning a 1UP via add_score_pop shows both 1UP and the score popup.
                const m3 = boot();
                startPlaying(m3);
                m3.ram[S.SCORE] = 0x00;
                m3.ram[S.SCORE + 1] = 0x95;
                m3.ram[S.SCORE + 2] = 0x01;
                m3.ram[S.SCORE + 3] = 0x00;
                m3.ram[S.P_INVULN] = 100;
                m3.ram[S.E_TOP] = 1;
                m3.ram[S.E_KIND] = 9;
                m3.ram[S.E_X] = m3.ram[S.P_X] + 25;
                m3.ram[S.E_Y] = m3.ram[S.P_Y] + 7;
                m3.ram[S.E_Y0] = m3.ram[S.P_Y] + 7;
                m3.ram[S.E_HP] = 1;
                m3.ram[S.E_DYING] = 0;
                m3.ram[S.E_GRP] = 0xFF;
                m3.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 15; f++) m3.runFrame();
                const popups = [];
                for (let i = 0; i < 4; i++) {{
                    if (m3.ram[S.U_T + i]) {{
                        const addr = m3.ram[S.U_LO + i] | (m3.ram[S.U_HI + i] << 8);
                        let s = '';
                        for (let k = 0; k < 8; k++) {{
                            const b = m3.ram[addr + k];
                            if (!b) break;
                            s += String.fromCharCode(b < 32 ? b + 64 : b);
                        }}
                        popups.push(s);
                    }}
                }}

                // 4. High-score table formats two-digit stage numbers (Loop 2+).
                const m4 = boot();
                for (let f = 0; f < 100; f++) m4.runFrame();
                m4.ram[S.HS_STAGE] = 12;
                m4.ram[S.CARD_DIRTY] = 1;
                for (let f = 0; f < 5; f++) m4.runFrame();
                const scrBase = m4.ram[S.FRONT] << 8;
                const stageLine = Array.from({{ length: 40 }}, (_, i) => {{
                    const c = m4.ram[scrBase + 11 * 40 + i];
                    return c >= 1 && c <= 26 ? String.fromCharCode(c + 64) : String.fromCharCode(c);
                }}).join('');

                // 5. Defeated boss no longer kills the ship, and clear_stage cancels respawn_in.
                const m5 = boot();
                startPlaying(m5);
                m5.ram[S.SCROLL_X] = m5.ram[S.STAGE_LEN];
                m5.ram[S.SCROLL_X + 1] = m5.ram[S.STAGE_LEN + 1];
                for (let f = 0; f < 220 && m5.ram[S.STATE] !== 4; f++) {{
                    m5.ram[S.P_INVULN] = 100;
                    m5.runFrame();
                }}
                for (let f = 0; f < 300 && m5.ram[S.BOSS_PHASE] !== 2; f++) {{
                    m5.ram[S.P_INVULN] = 100;
                    m5.runFrame();
                }}
                m5.ram[S.BOSS_PHASE] = 3;
                m5.ram[S.BOSS_DYING] = 130;
                m5.ram[S.P_INVULN] = 0;
                m5.ram[S.P_X] = m5.ram[S.BOSS_UX] + 10;
                m5.ram[S.P_Y] = 110;
                for (let f = 0; f < 10; f++) m5.runFrame();
                const aliveOnDyingBoss = m5.ram[S.P_ALIVE];
                m5.ram[S.LIVES] = 0;
                m5.ram[S.P_ALIVE] = 0;
                m5.ram[S.RESPAWN_IN] = 40;
                for (let f = 0; f < 80; f++) m5.runFrame();
                const stateAfterClear = m5.ram[S.STATE];
                const respawnAfterClear = m5.ram[S.RESPAWN_IN];

                return {{
                    playingBeforeStop,
                    icStop,
                    playingAfterStop,
                    tuneReqAfterStop,
                    objWrapped,
                    peakObj,
                    popups,
                    stageLine,
                    aliveOnDyingBoss,
                    stateAfterClear,
                    respawnAfterClear,
                }};
            }})())"""
        )
    )
    assert result["playingBeforeStop"] != 0
    assert result["icStop"] == 1
    assert result["playingAfterStop"] == 0
    assert result["tuneReqAfterStop"] == 0xFF
    assert not result["objWrapped"]
    assert result["peakObj"] == 255
    assert "1UP" in result["popups"]
    assert "500" in result["popups"]
    assert "STAGE 12" in result["stageLine"]
    assert result["aliveOnDyingBoss"] == 1
    assert result["stateAfterClear"] == 5
    assert result["respawnAfterClear"] == 0


def test_rat72_cpu_stages_boss_cards_and_backdrop_asm(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const S = assembled.symbols;
                const machine = new C64Machine({{ audioEnabled: false }});
                for (let f = 0; f < 300 && !atReady(machine); f++) machine.runFrame();
                const cpu = machine.cpu;
                const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                cpu.P &= ~(4 | 8);
                machine.loadCode(assembled.bytes, assembled.startAddress);
                cpu.PC = assembled.startAddress;
                for (let f = 0; f < 60; f++) machine.runFrame();

                const stars = new Set(Array.from({{ length: 16 }}, (_, i) => S.C_STAR0 + i));
                const readRow = (row) => {{
                    const base = (machine.ram[S.FRONT] << 8) + row * 40;
                    return Array.from({{ length: 40 }}, (_, i) => {{
                        const c = machine.ram[base + i];
                        if (stars.has(c)) return ' ';
                        if (c >= 1 && c <= 26) return String.fromCharCode(c + 64);
                        if (c >= 0x20 && c <= 0x3F) return String.fromCharCode(c);
                        return ' ';
                    }}).join('');
                }};
                const glyph = (code) => Array.from({{ length: 8 }}, (_, i) => machine.ram[0x2000 + code * 8 + i]);

                const stages = [];
                for (let idx = 0; idx < 5; idx++) {{
                    // Enter ST_READY via a fresh stage transition so SETUP_STAGE + DRAW_STAGE_INTRO run.
                    if (idx === 0) {{
                        machine.setJoystickButton(2, 'fire', true);
                        for (let f = 0; f < 6; f++) machine.runFrame();
                        machine.setJoystickButton(2, 'fire', false);
                        for (let f = 0; f < 25 && machine.ram[S.STATE] !== 1; f++) machine.runFrame();
                    }} else {{
                        machine.ram[S.STAGE_INDEX] = idx - 1;
                        machine.ram[S.STAGE5] = idx - 1;
                        machine.ram[S.STATE] = 5; // ST_CLEAR -> start_stage for idx
                        machine.ram[S.STATE_T] = 200;
                        machine.ram[S.STATE_T + 1] = 2;
                        for (let f = 0; f < 30 && !(machine.ram[S.STATE] === 1 && machine.ram[S.STAGE5] === idx); f++) machine.runFrame();
                    }}
                    for (let f = 0; f < 40 && machine.ram[S.COPY_ROW] < 22; f++) machine.runFrame();
                    for (let f = 0; f < 6; f++) machine.runFrame();
                    let introChipTiles = 0;
                    const frontReady = machine.ram[S.FRONT] << 8;
                    for (let r = 7; r <= 10; r++) {{
                        for (let c = 0; c < 40; c++) {{
                            if (machine.ram[frontReady + r * 40 + c] >= S.C_PROP_POOL) introChipTiles++;
                        }}
                    }}
                    const introNonSolid = machine.ram[S.SOLID_LO + S.C_PROP_POOL] === 8;
                    const introTitle = readRow(12).trim();
                    const introLine1 = readRow(13).trim();
                    const introLine2 = readRow(14).trim();
                    const hudStage = readRow(23).trim();

                    // Clear the playfield to simulate reaching the open boss arena before WARNING/BOSS cards.
                    const front = machine.ram[S.FRONT] << 8;
                    for (let r = 1; r < 20; r++) {{
                        for (let c = 0; c < 40; c++) {{
                            machine.ram[front + r * 40 + c] = S.C_SKY;
                            machine.write(0xD800 + r * 40 + c, 9);
                        }}
                    }}
                    machine.ram[S.STATE] = 3; // ST_WARNING
                    machine.ram[S.STATE_T] = 10;
                    machine.ram[S.STATE_T + 1] = 0;
                    machine.ram[S.CARD_DIRTY] = 1;
                    for (let f = 0; f < 8; f++) machine.runFrame();
                    const warnSub = readRow(10).trim();
                    const warnBoss = readRow(12).trim();
                    const warnNote = readRow(14).trim();

                    // Boss card draws chip code, bar, and dim blue backdrop assembly fragments.
                    machine.ram[S.STATE] = 4; // ST_BOSS
                    machine.ram[S.BOSS_PHASE] = 2; // BP_FIGHT
                    machine.ram[S.BOSS_T] = 0;
                    machine.ram[S.CARD_DIRTY] = 1;
                    for (let f = 0; f < 8; f++) machine.runFrame();
                    let blueBackdrop = 0;
                    for (let r = 2; r < 20; r++) {{
                        for (let c = 0; c < 40; c++) {{
                            const ch = machine.ram[front + r * 40 + c];
                            const col = machine.peek(0xD800 + r * 40 + c) & 15;
                            if (col === 6 && ch >= 1 && ch < 0x40 && ch !== 0x20) blueBackdrop++;
                        }}
                    }}
                    const bossRow3 = readRow(3).trim();

                    machine.ram[S.STATE] = 5; // ST_CLEAR
                    machine.ram[S.BOSS_PHASE] = 0;
                    machine.ram[S.STATE_T] = 50;
                    machine.ram[S.STATE_T + 1] = 0;
                    machine.ram[S.CARD_DIRTY] = 1;
                    for (let f = 0; f < 8; f++) machine.runFrame();
                    const clearLine = readRow(8).trim();

                    stages.push({{
                        introChipTiles,
                        introNonSolid,
                        introTitle,
                        introLine1,
                        introLine2,
                        hudStage,
                        warnSub,
                        warnBoss,
                        warnNote,
                        bossRow3,
                        blueBackdrop,
                        clearLine,
                        eyeOpen: machine.ram[S.EYE_OPEN + idx],
                        animBytes: machine.ram[S.BOSS_ANIM_BYTES + idx],
                    }});
                }}
                return {{
                    stages,
                    dollarGlyph: glyph(0x24),
                    lbrackGlyph: glyph(0x1B),
                    rbrackGlyph: glyph(0x1D),
                    hashGlyph: glyph(0x23),
                    airHash: machine.ram[S.AIR + 0x23],
                    airDollar: machine.ram[S.AIR + 0x24],
                    airStars: Array.from({{ length: 16 }}, (_, i) => machine.ram[S.AIR + S.C_STAR0 + i]),
                }};
            }})())"""
        )
    )
    expected = [
        ("MOS 6502  1-2 MHZ  1975", "APPLE II, C64, BBC MICRO, NES", "MCS6502", "MOS 6502  DIP-40"),
        ("ZILOG Z80  4 MHZ  1976", "ZX SPECTRUM, AMSTRAD CPC, MSX", "Z80A CPU", "ZILOG Z80  DIP-40"),
        ("INTEL 8088  4.77 MHZ  1979", "IBM PC 5150, TANDY 1000, XT", "I8088", "INTEL 8088  CERDIP-40"),
        ("MOTOROLA 68000  8 MHZ  1979", "AMIGA 500, MACINTOSH, ATARI ST", "MC68000P8", "MOTOROLA 68000  DIP-64"),
        ("INTEL 80286  10 MHZ  1982", "IBM PC AT, 286 CLONES, OS/2", "80286-10", "INTEL 80286  PGA-68"),
    ]
    assert [
        (s["introTitle"], s["introLine2"], s["warnBoss"], s["warnNote"])
        for s in result["stages"]
    ] == expected
    assert all(s["introChipTiles"] >= 14 and s["introNonSolid"] for s in result["stages"])
    assert all(s["introLine1"] for s in result["stages"])
    assert all(
        s["warnSub"] == "A HUGE BOSS IS APPROACHING FAST" for s in result["stages"]
    )
    assert [s["clearLine"] for s in result["stages"]] == [
        f"{boss} DEFEATED" for _, _, boss, _ in expected
    ]
    assert all(s["blueBackdrop"] >= 31 for s in result["stages"])
    assert all(s["animBytes"] in (64, 128) for s in result["stages"])
    assert "LDA #$00" in result["stages"][0]["bossRow3"]
    assert "STA $D020" in result["stages"][0]["bossRow3"]
    assert "DJNZ LOOP" in result["stages"][1]["bossRow3"]
    assert "INT 21H" in result["stages"][2]["bossRow3"]
    assert "LEA $4000,A0" in result["stages"][3]["bossRow3"]
    assert "ENTER 8,0" in result["stages"][4]["bossRow3"]
    # Boss weak-spot open windows tighten monotonically across the 5 stages.
    opens = [s["eyeOpen"] for s in result["stages"]]
    assert opens == sorted(opens, reverse=True) and opens[0] > opens[-1]
    assert sum(1 for row in result["dollarGlyph"] if row) == 7
    assert sum(1 for row in result["lbrackGlyph"] if row) == 7
    assert sum(1 for row in result["rbrackGlyph"] if row) == 7
    assert sum(1 for row in result["hashGlyph"] if row) == 7
    assert result["airHash"] == 0
    assert result["airDollar"] == 0
    assert result["airStars"] == [1] * 16


def test_rat72_black_sky_hud_raster_stability_and_parallax(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const S = assembled.symbols;
                const m = new C64Machine({{ audioEnabled: false }});
                for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
                const cpu = m.cpu;
                const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                cpu.P &= ~(4 | 8);
                m.loadCode(assembled.bytes, assembled.startAddress);
                cpu.PC = assembled.startAddress;
                for (let f = 0; f < 80; f++) m.runFrame();
                m.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 6; f++) m.runFrame();
                m.setJoystickButton(2, 'fire', false);
                for (let f = 0; f < 220 && m.ram[S.STATE] !== 2; f++) m.runFrame();

                const starInit = Array.from({{ length: S.MAX_STARS }}, (_, i) =>
                    m.ram[S.STAR_X + i] | (m.ram[S.STAR_XH + i] << 8));

                let minHudLine = 999, maxHudLine = 0, hudBad = 0;
                const step = m.cpu.step.bind(m.cpu);
                m.cpu.step = () => {{
                    if (m.cpu.PC === S.IRQ_HUD) {{
                        const line = (m.vic.rasterCycle / m.rasterTiming.cyclesPerLine) | 0;
                        if (line < minHudLine) minHudLine = line;
                        if (line > maxHudLine) maxHudLine = line;
                    }}
                    return step();
                }};

                const w = m.vic.renderer.width;
                const bx = m.vic.renderer.borderX;
                m.setJoystickButton(2, 'fire', true);
                m.setJoystickButton(2, 'down', true);
                let starChanged = false;
                for (let f = 0; f < 100; f++) {{
                    m.ram[S.P_INVULN] = 100;
                    m.ram[S.P_WEAPON] = 4;
                    m.ram[S.P_PODS] = 2;
                    m.runFrame();
                    const fb = m.vic.frameBuffer;
                    const blackPx = fb[0];
                    // Row 21 (raster lines 219-226) stays pure black: no blue divider line and no playfield bleed.
                    for (let rl = 219; rl <= 226; rl++) {{
                        const cy = rl - 15;
                        for (let x = 0; x < 320; x++) {{
                            if (fb[cy * w + bx + x] !== blackPx) {{ hudBad++; break; }}
                        }}
                    }}
                    if (starInit.some((v, i) =>
                        (m.ram[S.STAR_X + i] | (m.ram[S.STAR_XH + i] << 8)) !== v)) starChanged = true;
                }}
                return {{
                    skies: Array.from({{ length: 5 }}, (_, i) => m.ram[S.LOOK_SKY + i]),
                    minHudLine,
                    maxHudLine,
                    hudBad,
                    starChanged,
                }};
            }})())"""
        )
    )
    assert result["skies"] == [0, 0, 0, 0, 0]
    assert result["minHudLine"] == 218
    assert result["maxHudLine"] == 218
    assert result["hudBad"] == 0
    assert result["starChanged"]


def test_rat72_stars_cross_cells_and_screen_flips_without_jumps_or_colour_trails(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const a = new Assembler().assemble({json.dumps(source)});
                if (!a.success) throw new Error(JSON.stringify(a.errors));
                const S = a.symbols;
                const m = new C64Machine({{ audioEnabled: false }});
                m.loadCode(a.bytes, a.startAddress);
                m.write(1, 0x35);
                function call(label) {{
                    m.cpu.P = 0x24;
                    m.cpu.SP = 0xFD;
                    m.ram[0x1FE] = 0xFE;
                    m.ram[0x1FF] = 3;
                    m.cpu.PC = S[label];
                    for (let n = 0; m.cpu.PC !== 0x3FF; n++) {{
                        if (n > 1000000) throw new Error(`Stuck in ${{label}}`);
                        m.cpu.step();
                    }}
                }}
                call('INIT_TABLES');
                for (let i = 0; i < S.MAX_STARS; i++) {{
                    m.ram[S.STAR_X + i] = m.ram[S.STAR_INIT_LO + i];
                    m.ram[S.STAR_XH + i] = m.ram[S.STAR_INIT_HI + i];
                }}
                m.ram[S.FRONT] = 4;
                call('FRONT_TABLES');
                m.ram[S.DISP_XSCROLL] = 7;
                const blocked = 0x400 + m.ram[S.STAR_ROWS] * 40 + 2;
                m.ram[blocked] = 0x80;
                m.write(0xD800 + blocked - 0x400, 9);
                call('DRAW_STARS');
                const occluded = m.ram[blocked] === 0x80 && m.peek(0xD800 + blocked - 0x400) === 9;
                call('ERASE_OBJECTS');
                m.ram[blocked] = S.C_SKY;
                for (let i = 0; i < 840; i++) m.write(0xD800 + i, 9);
                let positions = 0, flips = 0;
                for (let scroll = 0; scroll <= 1288; scroll++) {{
                    m.ram[S.SCROLL_X] = scroll & 255;
                    m.ram[S.SCROLL_X + 1] = scroll >> 8;
                    if (scroll) call('MOVE_STARS');
                    if (scroll && scroll % 8 === 0) {{
                        m.ram[S.FRONT] = m.ram[S.FRONT] === 4 ? 0x3C : 4;
                        call('FRONT_TABLES');
                        flips++;
                    }}
                    const fine = scroll & 7;
                    m.ram[S.DISP_XSCROLL] = 7 - fine;
                    call('DRAW_STARS');
                    const front = m.ram[S.FRONT] << 8;
                    for (let i = 0; i < S.MAX_STARS; i++) {{
                        const initial = m.ram[S.STAR_INIT_LO + i] | (m.ram[S.STAR_INIT_HI + i] << 8);
                        const divisor = i < S.MAX_STARS / 2 ? 4 : 2;
                        const expected = ((initial - Math.floor(scroll / divisor)) % 320 + 320) % 320;
                        const row = m.ram[S.STAR_ROWS + i];
                        const found = [];
                        for (let col = 0; col < 40; col++) {{
                            const code = m.ram[front + row * 40 + col];
                            if (code < S.C_STAR0 || code >= S.C_STAR0 + 16) continue;
                            const y = code < S.C_STAR0 + 8 ? 2 : 6;
                            const bits = m.ram[0x2000 + code * 8 + y];
                            if (bits !== (0x80 >> (code & 7))) throw new Error('Not a single-pixel star');
                            if (m.peek(0xD800 + row * 40 + col) !== 6) throw new Error('Star is too bright');
                            found.push(col * 8 + (code & 7) - fine);
                        }}
                        const visible = expected + fine < 320;
                        if (found.length !== Number(visible) || (visible && found[0] !== expected))
                            throw new Error(`Star ${{i}} at scroll ${{scroll}}: ${{found}}, expected ${{expected}}`);
                        positions++;
                    }}
                    call('ERASE_OBJECTS');
                    for (let i = 0; i < 840; i++) {{
                        if (m.ram[front + i] !== S.C_SKY || m.peek(0xD800 + i) !== 9)
                            throw new Error('Star left a character or colour trail');
                    }}
                }}
                const before = Array.from({{ length: 32 }}, (_, i) => m.ram[S.STAR_X + i]);
                m.ram[S.SCROLLING] = 0;
                call('SCROLL_WORLD');
                const stopped = before.every((v, i) => m.ram[S.STAR_X + i] === v);
                let resets = 0;
                for (let stage = 0; stage < 5; stage++) {{
                    m.ram[S.STAGE_INDEX] = stage;
                    call('SETUP_STAGE');
                    for (let i = 0; i < S.MAX_STARS; i++) {{
                        if (m.ram[S.STAR_X + i] !== m.ram[S.STAR_INIT_LO + i] ||
                            m.ram[S.STAR_XH + i] !== m.ram[S.STAR_INIT_HI + i])
                            throw new Error('Stage reset retained old star positions');
                    }}
                    resets++;
                }}
                return {{ occluded, stopped, positions, flips, resets }};
            }})())"""
        )
    )
    assert result["occluded"]
    assert result["stopped"]
    assert result["positions"] == 1289 * 16
    assert result["flips"] == 161
    assert result["resets"] == 5


def test_rat72_boss_fans_fire_normal_bullets(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const a = new Assembler().assemble({json.dumps(source)});
                if (!a.success) throw new Error(JSON.stringify(a.errors));
                const S = a.symbols;
                const m = new C64Machine({{ audioEnabled: false }});
                m.loadCode(a.bytes, a.startAddress);
                m.write(1, 0x35);
                const kinds = [];
                for (let boss = 0; boss < 5; boss++) {{
                    m.ram[S.BOSS_K] = boss;
                    m.ram[S.BL_N] = 0;
                    m.ram[S.RA_X] = 0;
                    m.ram[S.P_X] = 60;
                    m.ram[S.P_Y] = 100;
                    m.cpu.P = 0x24;
                    m.cpu.SP = 0xFD;
                    m.ram[0x1FE] = 0xFE;
                    m.ram[0x1FF] = 3;
                    m.cpu.PC = S.AT_FAN;
                    for (let n = 0; m.cpu.PC !== 0x3FF; n++) {{
                        if (n > 10000) throw new Error('Boss fan did not return');
                        m.cpu.step();
                    }}
                    kinds.push(Array.from({{ length: m.ram[S.BL_N] }},
                        (_, i) => m.ram[S.BL_KIND + i]));
                }}
                return kinds;
            }})())"""
        )
    )
    assert result == [[1] * 5 for _ in range(5)]


def test_rat72_shots_and_bullets_draw_over_and_restore_backdrop_asm(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const a = new Assembler().assemble({json.dumps(source)});
                if (!a.success) throw new Error(JSON.stringify(a.errors));
                const S = a.symbols;
                const m = new C64Machine({{ audioEnabled: false }});
                m.loadCode(a.bytes, a.startAddress);
                m.write(1, 0x35);
                function call(label) {{
                    m.cpu.P = 0x24;
                    m.cpu.SP = 0xFD;
                    m.ram[0x1FE] = 0xFE;
                    m.ram[0x1FF] = 3;
                    m.cpu.PC = S[label];
                    for (let n = 0; m.cpu.PC !== 0x3FF; n++) {{
                        if (n > 1000000) throw new Error(`Stuck in ${{label}}`);
                        m.cpu.step();
                    }}
                }}
                call('INIT_TABLES');
                m.ram[S.FRONT] = 4;
                call('FRONT_TABLES');
                m.ram[S.XS_BASE] = 32;
                // Place a dim blue 'L' ($0C) at row 9, col 11 and a bright white 'L' at col 12.
                const blueCell = 9 * 40 + 11;
                const whiteCell = 9 * 40 + 12;
                m.ram[0x400 + blueCell] = 0x0C;
                m.write(0xD800 + blueCell, 6); // BLUE backdrop text
                m.ram[0x400 + whiteCell] = 0x0C;
                m.write(0xD800 + whiteCell, 1); // WHITE foreground card text

                // Shot over dim blue backdrop draws over it; shot over white card does not.
                m.ram[S.S_TOP] = 2;
                m.ram[S.S_KIND + 0] = 1;
                m.ram[S.S_X + 0] = 32 + 11 * 4 + 1;
                m.ram[S.S_Y + 0] = 32 + 9 * 8 + 2;
                m.ram[S.S_KIND + 1] = 1;
                m.ram[S.S_X + 1] = 32 + 12 * 4 + 1;
                m.ram[S.S_Y + 1] = 32 + 9 * 8 + 2;
                call('DRAW_SHOTS');
                const shotOverBlue = m.ram[0x400 + blueCell] >= S.C_SHOT0 && m.ram[0x400 + blueCell] < S.C_SHOT0 + 4;
                const shotKeptWhite = m.ram[0x400 + whiteCell] === 0x0C;
                call('ERASE_OBJECTS');
                const blueRestoredAfterShot = m.ram[0x400 + blueCell] === 0x0C && (m.peek(0xD800 + blueCell) & 15) === 6;

                // Enemy bullet over dim blue backdrop draws over it and restores cleanly.
                m.ram[S.BL_N] = 1;
                m.ram[S.BL_KIND + 0] = 1;
                m.ram[S.BL_X + 0] = 32 + 11 * 4 + 1;
                m.ram[S.BL_Y + 0] = 32 + 9 * 8 + 2;
                call('DRAW_BULLETS');
                const bulletOverBlue = m.ram[0x400 + blueCell] >= S.C_BULLET0 && m.ram[0x400 + blueCell] < S.C_SHOT0;
                call('ERASE_OBJECTS');
                const blueRestoredAfterBullet = m.ram[0x400 + blueCell] === 0x0C && (m.peek(0xD800 + blueCell) & 15) === 6;
                return {{
                    shotOverBlue,
                    shotKeptWhite,
                    blueRestoredAfterShot,
                    bulletOverBlue,
                    blueRestoredAfterBullet,
                    shotsAlive: [m.ram[S.S_KIND + 0], m.ram[S.S_KIND + 1]],
                    bulletsAlive: m.ram[S.BL_N],
                }};
            }})())"""
        )
    )
    assert result["shotOverBlue"]
    assert result["shotKeptWhite"]
    assert result["blueRestoredAfterShot"]
    assert result["bulletOverBlue"]
    assert result["blueRestoredAfterBullet"]
    assert result["shotsAlive"] == [1, 1]
    assert result["bulletsAlive"] == 1


def test_rat72_boss_centipede_legs_animate_and_walk_without_trails(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const a = new Assembler().assemble({json.dumps(source)});
                if (!a.success) throw new Error(JSON.stringify(a.errors));
                const S = a.symbols;
                const m = new C64Machine({{ audioEnabled: false }});
                m.loadCode(a.bytes, a.startAddress);
                m.write(1, 0x35);
                function call(label) {{
                    m.cpu.P = 0x24;
                    m.cpu.SP = 0xFD;
                    m.ram[0x1FE] = 0xFE;
                    m.ram[0x1FF] = 3;
                    m.cpu.PC = S[label];
                    for (let n = 0; m.cpu.PC !== 0x3FF; n++) {{
                        if (n > 1000000) throw new Error(`Stuck in ${{label}}`);
                        m.cpu.step();
                    }}
                }}
                call('INIT_TABLES');
                // Verify all 5 bosses cycle through 4 distinct centipede leg frames in CHARSET
                // and complete a full 12-step patrol loop back to their exact starting cell.
                const perStage = [];
                for (let k = 0; k < 5; k++) {{
                    m.ram[S.STAGE5] = k;
                    m.ram[S.WORLD_COL] = 100;
                    m.ram[S.WORLD_COL + 1] = 0;
                    m.ram[S.PLAY_CRAM] = 9;
                    m.ram[S.FRONT] = 4;
                    call('FRONT_TABLES');
                    call('LOAD_BOSS');
                    const animBytes = m.ram[S.BOSS_ANIM_BYTES + k];
                    const seen = new Set();
                    m.ram[S.BOSS_ANIM] = 0;
                    for (let f = 0; f < 16; f++) {{
                        m.ram[S.BOSS_T] = f;
                        call('BOSS_ANIM_TICK');
                        seen.add(Array.from({{ length: animBytes }}, (_, i) => m.ram[0x2000 + S.C_BOSS_FIRST * 8 + i]).join(','));
                    }}
                    // Walk through all 12 patrol steps at boss_stop and verify closed loop & clean screen.
                    m.ram[S.SCROLL_X] = m.ram[S.BOSS_STOP];
                    m.ram[S.SCROLL_X + 1] = m.ram[S.BOSS_STOP + 1];
                    m.ram[S.STATE] = 4; // ST_BOSS
                    m.ram[S.BOSS_PHASE] = 2; // BP_FIGHT
                    const startCol = m.ram[S.BOSS_COL] | (m.ram[S.BOSS_COL + 1] << 8);
                    const startRow = m.ram[S.BOSS_ROW];
                    let minScol = 99, maxRight = 0, minRow = 99, maxBot = 0;
                    for (let i = 0; i < 840; i++) m.ram[0x400 + i] = S.C_SKY;
                    for (let s = 0; s < 12; s++) {{
                        m.ram[S.BOSS_STEP_DX] = m.ram[S.BOSS_WALK_DX + s];
                        m.ram[S.BOSS_STEP_DY] = m.ram[S.BOSS_WALK_DY + s];
                        call('BOSS_APPLY_STEP');
                        const scol = (m.ram[S.BOSS_COL] | (m.ram[S.BOSS_COL + 1] << 8)) - ((m.ram[S.SCROLL_X] | (m.ram[S.SCROLL_X + 1] << 8)) >> 3);
                        const row = m.ram[S.BOSS_ROW];
                        if (scol < minScol) minScol = scol;
                        if (scol + m.ram[S.BOSS_W] - 1 > maxRight) maxRight = scol + m.ram[S.BOSS_W] - 1;
                        if (row < minRow) minRow = row;
                        if (row + m.ram[S.BOSS_H] - 1 > maxBot) maxBot = row + m.ram[S.BOSS_H] - 1;
                    }}
                    const endCol = m.ram[S.BOSS_COL] | (m.ram[S.BOSS_COL + 1] << 8);
                    const endRow = m.ram[S.BOSS_ROW];
                    // During ST_OVER, a boss must not walk over the GAME OVER card.
                    m.ram[S.STATE] = 6; // ST_OVER
                    m.ram[S.BOSS_STEP_DX] = 0xFF;
                    m.ram[S.BOSS_STEP_DY] = 0xFF;
                    call('BOSS_APPLY_STEP');
                    const frozeOnOver =
                        (m.ram[S.BOSS_COL] | (m.ram[S.BOSS_COL + 1] << 8)) === endCol &&
                        m.ram[S.BOSS_ROW] === endRow &&
                        m.ram[S.BOSS_STEP_DX] === 0 &&
                        m.ram[S.BOSS_STEP_DY] === 0;
                    perStage.push({{ frames: seen.size, closed: endCol === startCol && endRow === startRow, frozeOnOver, minScol, maxRight, minRow, maxBot }});
                }}
                return perStage;
            }})())"""
        )
    )
    for st in result:
        assert st["frames"] == 4
        assert st["closed"]
        assert st["frozeOnOver"]
        assert st["minScol"] >= 22
        assert st["maxRight"] <= 38
        assert st["minRow"] >= 4
        assert st["maxBot"] <= 16


def test_rat72_overrun_vsync_darter_clamp_skull_bounce_and_popup_top(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                const S = assembled.symbols;
                function startPlaying() {{
                    const m = new C64Machine({{ audioEnabled: false }});
                    for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
                    const cpu = m.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    m.loadCode(assembled.bytes, assembled.startAddress);
                    cpu.PC = assembled.startAddress;
                    for (let f = 0; f < 80; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 6; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', false);
                    for (let f = 0; f < 250 && m.ram[S.STATE] !== 2; f++) m.runFrame();
                    return m;
                }}

                // 1. Overrunning boss updates wait for the HUD split instead of running SCREEN_WORK mid-screen.
                const m1 = startPlaying();
                m1.ram[S.STAGE5] = 4;
                m1.ram[S.STAGE_INDEX] = 4;
                m1.ram[S.SCROLL_X] = m1.ram[S.STAGE_LEN];
                m1.ram[S.SCROLL_X + 1] = m1.ram[S.STAGE_LEN + 1];
                for (let f = 0; f < 450 && m1.ram[S.BOSS_PHASE] !== 2; f++) {{
                    m1.ram[S.P_INVULN] = 100;
                    m1.runFrame();
                }}
                let swInVisible = 0, updates = 0;
                const step1 = m1.cpu.step.bind(m1.cpu);
                m1.cpu.step = () => {{
                    if (m1.cpu.PC === S.SCREEN_WORK) {{
                        updates++;
                        const line = (m1.vic.rasterCycle / m1.rasterTiming.cyclesPerLine) | 0;
                        if (line >= 20 && line < 218) swInVisible++;
                    }}
                    return step1();
                }};
                m1.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 160; f++) {{
                    m1.ram[S.P_INVULN] = 100;
                    m1.ram[S.P_WEAPON] = 3;
                    m1.ram[S.P_PODS] = 2;
                    m1.ram[S.BOSS_HP] = 250;
                    m1.ram[S.BOSS_HP + 1] = 1;
                    m1.runFrame();
                }}

                // 2. Retreating darter clamps cleanly at -1.6 units ($FE.$66) without underflowing to $FD.
                const m2 = startPlaying();
                m2.ram[S.E_TOP] = 1;
                m2.ram[S.E_KIND] = S.K_DARTER;
                m2.ram[S.E_X] = 200;
                m2.ram[S.E_Y] = 100;
                m2.ram[S.E_ST] = 2;
                m2.ram[S.E_VX] = 0xFF;
                m2.ram[S.E_VXF] = 0x80;
                m2.ram[S.E_VY] = 0;
                m2.ram[S.E_VYF] = 0;
                for (let f = 0; f < 55; f++) {{
                    m2.ram[S.E_X] = 200;
                    m2.ram[S.P_INVULN] = 100;
                    m2.runFrame();
                }}
                const darterVx = m2.ram[S.E_VX];
                const darterVxf = m2.ram[S.E_VXF];

                // 3. Robot skull on the right 8 columns (pixel X >= 256) bounces off the floor.
                const m3 = startPlaying();
                m3.ram[S.SK_T] = 150;
                m3.ram[S.SK_X] = 172;
                m3.ram[S.SK_Y] = 120;
                m3.ram[S.SK_VX] = 0;
                m3.ram[S.SK_VXF] = 0;
                m3.ram[S.SK_VY] = 1;
                m3.ram[S.SK_VYF] = 0;
                m3.ram[S.SK_STILL] = 0;
                let skullMaxY = 0, skullBounced = false;
                for (let f = 0; f < 60; f++) {{
                    m3.ram[S.P_INVULN] = 100;
                    m3.runFrame();
                    if (m3.ram[S.SK_Y] > skullMaxY) skullMaxY = m3.ram[S.SK_Y];
                    if (m3.ram[S.SK_VY] >= 128) skullBounced = true;
                }}

                // 4. Popup near the top clamps at row 0 instead of underflowing to 255.
                m3.ram[S.U_T] = 50;
                m3.ram[S.U_ROW] = 1;
                m3.ram[S.U_COL] = 10;
                m3.ram[S.U_LO] = S.TXT_1UP & 255;
                m3.ram[S.U_HI] = S.TXT_1UP >> 8;
                let popupMaxRow = 0;
                for (let f = 0; f < 45; f++) {{
                    m3.ram[S.P_INVULN] = 100;
                    m3.runFrame();
                    if (m3.ram[S.U_T] > 0 && m3.ram[S.U_ROW] > popupMaxRow) popupMaxRow = m3.ram[S.U_ROW];
                }}

                return {{
                    updates, swInVisible, darterVx, darterVxf,
                    skullMaxY, skullBounced, popupMaxRow,
                }};
            }})())"""
        )
    )
    assert result["updates"] >= 40
    assert result["swInVisible"] == 0
    assert result["darterVx"] == 0xFE and result["darterVxf"] == 0x66
    assert result["skullBounced"] and result["skullMaxY"] < 200
    assert result["popupMaxRow"] <= 1


def test_rat72_burst_ring_vbl_beam_safety_and_grounded_shrine_guards(c64):
    source = (GAMES_DIR / "rat72.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const a = new Assembler().assemble({json.dumps(source)});
                if (!a.success) throw new Error(JSON.stringify(a.errors));
                const S = a.symbols;

                // 1. Spore BURST and boss AT_RING use precomputed velocity tables without
                // clobbering their t6 loop counters (exact bullet counts, no 25k-cycle freeze).
                const m0 = new C64Machine({{ audioEnabled: false }});
                m0.loadCode(a.bytes, a.startAddress);
                m0.write(1, 0x35);
                function call(m, label) {{
                    m.cpu.P = 0x24;
                    m.cpu.SP = 0xFD;
                    m.ram[0x1FE] = 0xFE;
                    m.ram[0x1FF] = 3;
                    m.cpu.PC = S[label];
                    const c0 = m.cpu.cycles;
                    for (let n = 0; m.cpu.PC !== 0x3FF; n++) {{
                        if (n > 1000000) throw new Error(`Stuck in ${{label}}`);
                        m.cpu.step();
                    }}
                    return m.cpu.cycles - c0;
                }}
                call(m0, 'INIT_TABLES');
                m0.ram[S.STAGE_INDEX] = 0;
                call(m0, 'DIFFICULTY');
                m0.ram[S.BL_N] = 0;
                m0.ram[S.E_X] = 100;
                m0.ram[S.E_Y] = 100;
                m0.ram[S.E_T] = 4;
                m0.cpu.X = 0;
                const burstCyc = call(m0, 'BURST');
                const burstBullets = m0.ram[S.BL_N];

                m0.ram[S.BL_N] = 0;
                m0.ram[S.BOSS_K] = 0;
                m0.ram[S.RA_X] = 0;
                const ringCyc = call(m0, 'AT_RING');
                const ringBullets = m0.ram[S.BL_N];

                // 2. Live Stage 1 play through the Apple II shrine:
                // - SCREEN_WORK commits VIC registers before IRQ_TOP (line 20)
                // - Visible screen/color writes stay ahead of the VIC raster beam
                // - Patrolling guard robots stay grounded flanking the retro PC (never on top of its monitor)
                const m1 = new C64Machine({{ audioEnabled: false }});
                for (let f = 0; f < 300 && !atReady(m1); f++) m1.runFrame();
                const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                for (let n = 20000; (m1.cpu.P & 4) && inRom(m1.cpu.PC) && n > 0; n--) m1.cpu.step();
                m1.cpu.P &= ~(4 | 8);
                m1.loadCode(a.bytes, a.startAddress);
                m1.cpu.PC = a.startAddress;
                for (let f = 0; f < 60; f++) m1.runFrame();
                m1.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 6; f++) m1.runFrame();
                m1.setJoystickButton(2, 'fire', false);
                for (let f = 0; f < 220 && m1.ram[S.STATE] !== 2; f++) m1.runFrame();

                const getRaster = () => (m1.vic.rasterCycle / m1.rasterTiming.cyclesPerLine) | 0;
                let commitLate = 0, visWrites = 0, beamRaces = 0, busySum = 0, busyN = 0, busyMax = 0;
                let t0 = -1;
                const step1 = m1.cpu.step.bind(m1.cpu);
                m1.cpu.step = () => {{
                    const pc = m1.cpu.PC;
                    if (pc === S.SCREEN_WORK) t0 = m1.cpu.cycles;
                    else if (pc === S.DRAW_OBJECTS && m1.ram[S.STATE] === 2) {{
                        const r = getRaster();
                        if (r >= 20 && r < 218) commitLate++;
                    }} else if (pc === S.WAIT_FRAME && t0 >= 0) {{
                        const dt = m1.cpu.cycles - t0;
                        busySum += dt; busyN++;
                        if (dt > busyMax) busyMax = dt;
                        t0 = -1;
                    }}
                    return step1();
                }};
                const origW = m1.write.bind(m1);
                m1.write = (addr, val) => {{
                    if (m1.ram[S.STATE] === 2) {{
                        const front = m1.ram[S.FRONT] << 8;
                        let off = -1;
                        if (addr >= front && addr < front + 840) off = addr - front;
                        else if (addr >= 0xD800 && addr < 0xD800 + 840) off = addr - 0xD800;
                        if (off >= 0) {{
                            visWrites++;
                            const row = (off / 40) | 0;
                            const r = getRaster();
                            if (r >= 50 + row * 8 && r < 218) beamRaces++;
                        }}
                    }}
                    return origW(addr, val);
                }};

                let shrineRobotsSeen = 0, robotClimbedMonitor = 0;
                for (let f = 0; f < 1050; f++) {{
                    m1.ram[S.P_INVULN] = 100;
                    m1.ram[S.LIVES] = 5;
                    const py = m1.ram[S.P_Y];
                    m1.setJoystickButton(2, 'fire', (f % 90) < 40);
                    m1.setJoystickButton(2, 'up', py > 86);
                    m1.setJoystickButton(2, 'down', py < 82);
                    m1.runFrame();
                    const sc = m1.ram[S.SCROLL_X] | (m1.ram[S.SCROLL_X + 1] << 8);
                    if (sc >= 430 && sc <= 520) {{
                        for (let i = 0; i < S.MAX_ENEMIES; i++) {{
                            if (m1.ram[S.E_KIND + i] === S.K_ROBOT && m1.ram[S.E_X + i] >= 36 && m1.ram[S.E_X + i] <= 184) {{
                                shrineRobotsSeen++;
                                if (m1.ram[S.E_Y0 + i] < 176) robotClimbedMonitor++;
                            }}
                        }}
                    }}
                }}
                return {{
                    burstBullets, burstCyc, ringBullets, ringCyc,
                    commitLate, visWrites, beamRaces,
                    meanBusy: Math.round(busySum / Math.max(1, busyN)),
                    busyMax, shrineRobotsSeen, robotClimbedMonitor,
                }};
            }})())"""
        )
    )
    assert result["burstBullets"] == 6 and result["burstCyc"] < 2500
    assert result["ringBullets"] == 10 and result["ringCyc"] < 3500
    assert result["commitLate"] <= 2
    assert result["visWrites"] > 20000
    assert result["beamRaces"] / result["visWrites"] < 0.002
    assert result["meanBusy"] < 16500
    assert result["busyMax"] < 38000
    assert result["shrineRobotsSeen"] > 20
    assert result["robotClimbedMonitor"] == 0


def test_rat72_all_floor_robots_and_roof_turrets_have_horizontal_firing_pockets():
    import sys

    rat72_dir = Path(__file__).resolve().parent.parent / "tools" / "rat72"
    zacwalk_dir = Path(__file__).resolve().parent.parent.parent / "zacwalk"
    if not zacwalk_dir.exists():
        pytest.skip("Sibling zacwalk repository not present")
    sys.path.insert(0, str(rat72_dir))
    try:
        import convert as cv
    finally:
        sys.path.pop(0)

    web = cv.fetch_web_data(zacwalk_dir)
    props = [
        cv.convert_hardware(
            k,
            web["hardware"][k],
            web["hwPalette"],
            max_chars=18 if k in cv.HW_STAGE else 14,
            bottom_align=True,
            max_h=48,
        )
        for k in web["propKinds"]
    ]
    for s_obj in web["stages"]:
        st = cv.convert_stage(s_obj, props)
        ncols = st["ncols"]
        floor_px = [st["F"][c] * 8 for c in range(ncols)]
        ceil_px = [st["C"][c] * 8 for c in range(ncols)]
        for sp in st["props"]:
            p = props[sp["id"]]
            for pc in range(p["cols"]):
                c = sp["col"] + pc
                if 0 <= c < ncols:
                    floor_px[c] = max(floor_px[c], (sp["base_rows"] + p["rows"]) * 8)

        def best_pocket(tx: int, ty: int, hw: int, hh: int) -> int:
            best = cur = 0
            for wx in range(max(0, tx - 220), tx - 44 + 1, 4):
                ok = False
                for py in range(2, 168 - 14 + 1, 2):
                    sy = py + 7
                    if abs(sy - ty) >= hh + 2:
                        continue
                    if any(
                        0 <= (wx + dx) // 8 < ncols
                        and (
                            py + dy < ceil_px[(wx + dx) // 8]
                            or py + dy >= 168 - floor_px[(wx + dx) // 8]
                        )
                        for dx, dy in ((28, 7), (10, -1), (12, 14), (3, 7))
                    ):
                        continue
                    if any(
                        0 <= x // 8 < ncols
                        and (sy < ceil_px[x // 8] or sy >= 168 - floor_px[x // 8])
                        for x in range(wx + 30, tx - hw - 1, 4)
                    ):
                        continue
                    ok = True
                    break
                if ok:
                    cur += 4
                    best = max(best, cur)
                else:
                    cur = 0
            return best

        for w in st["waves"]:
            if w["kind"] not in (cv.KIND_IDS["robots"], cv.KIND_IDS["turrets"]):
                continue
            is_robot = w["kind"] == cv.KIND_IDS["robots"]
            for i in range(w["aux"], w["aux"] + w["count"]):
                wx, h = st["spots"][i]
                gap = (
                    best_pocket(wx, 168 - h - 15, 5, 14)
                    if is_robot
                    else best_pocket(wx, h + 5, 6, 5)
                )
                assert (
                    gap >= 48
                ), f"C64 stage {st['index']+1} {'robot' if is_robot else 'turret'} at wx={wx} has only {gap}px firing pocket"


def test_other_games_have_intro_music_start_jingles_and_sfx_gameplay(c64):
    sources = {
        name: (GAMES_DIR / name).read_text(encoding="utf-8")
        for name in (
            "shigeru.asm",
            "karaja.asm",
            "rockfall.asm",
            "nishikado.asm",
        )
    }
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const sources = {json.dumps(sources)};
                function bootGame(src) {{
                    const r = new Assembler().assemble(src);
                    if (!r.success) throw new Error(r.errors.map(e => e.message).join('; '));
                    const m = new C64Machine({{ audioEnabled: true }});
                    const buf = new Float32Array(2048);
                    for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
                    const cpu = m.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    m.loadCode(r.bytes, r.startAddress);
                    cpu.PC = r.startAddress;
                    for (let f = 0; f < 40; f++) m.runFrame(buf);
                    return {{ m, S: r.symbols, buf }};
                }}
                function measureTitle(m, S, buf, frames) {{
                    let prevPos = -1, cur = [], notes = [];
                    let v1Hits = 0, v2Hits = 0;
                    const flts = new Set(), pws = new Set();
                    for (let f = 0; f < frames; f++) {{
                        m.runFrame(buf);
                        const p = m.ram[S.V1_POS];
                        const e0 = m.sid.voice[0].envelope().output();
                        if (m.sid.voice[1].envelope().output() >= 230) v1Hits++;
                        if (m.sid.voice[2].envelope().output() >= 180) v2Hits++;
                        flts.add(m.ram[S.MUS_FLT]);
                        pws.add(m.ram[S.V1_PW_HI]);
                        if (p !== prevPos) {{
                            if (cur.length) notes.push(cur);
                            cur = [e0];
                            prevPos = p;
                        }} else cur.push(e0);
                    }}
                    const delayed = notes.filter(a => a.length > 2 && a[0] < 180 && Math.max(...a) >= 200).length;
                    return {{ notes: notes.length, delayed, v1Hits, v2Hits, fltCount: flts.size, pwCount: pws.size }};
                }}
                function probeIntroJingleGameplay(name, jingleWindow) {{
                    const g = bootGame(sources[name]);
                    const title = measureTitle(g.m, g.S, g.buf, 360);
                    g.m.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 6; f++) g.m.runFrame(g.buf);
                    g.m.setJoystickButton(2, 'fire', false);
                    let jOn = 0, jEnded = false, jDelayed = 0, prevPos = -1, cur = [];
                    let jTempo = 0, jBreath = 0, fadeFrames = 0, fadeStartEnv = -1, fadeEndEnv = -1;
                    const jNotes = new Set();
                    for (let f = 0; f < jingleWindow; f++) {{
                        g.m.runFrame(g.buf);
                        if (g.m.ram[g.S.MUSIC_ON]) {{
                            jOn++;
                            if (!jTempo) jTempo = g.m.ram[g.S.MUS_TEMPO];
                            const p = g.m.ram[g.S.V1_POS];
                            if (p === 0) jBreath++;
                            jNotes.add(p);
                            const e0 = g.m.sid.voice[0].envelope().output();
                            if (g.m.ram[g.S.MUS_FADE]) {{
                                fadeFrames++;
                                if (fadeStartEnv < 0) fadeStartEnv = e0;
                                fadeEndEnv = e0;
                            }}
                            if (p !== prevPos) {{
                                if (cur.length > 2 && cur[0] < 180 && Math.max(...cur) >= 200) jDelayed++;
                                cur = [e0];
                                prevPos = p;
                            }} else cur.push(e0);
                        }} else if (jOn > 0) {{
                            jEnded = true;
                        }}
                    }}
                    let playMusic = 0, playFilter = 0;
                    for (let f = 0; f < 90; f++) {{
                        g.m.runFrame(g.buf);
                        if (g.m.ram[g.S.MUSIC_ON]) playMusic++;
                        if (g.m.sid.filter.filt) playFilter++;
                    }}
                    return {{
                        title, jOn, jEnded, jNotes: jNotes.size, jDelayed,
                        jTempo, jBreath, fadeFrames, fadeStartEnv, fadeEndEnv,
                        playMusic, playFilter,
                    }};
                }}

                const sh = probeIntroJingleGameplay('shigeru.asm', 165);
                const kj = probeIntroJingleGameplay('karaja.asm', 165);
                const rf = probeIntroJingleGameplay('rockfall.asm', 155);

                // Nishikado stays minimal: no music engine, 6581 LP filter on the voice-3 march.
                const nk = bootGame(sources['nishikado.asm']);
                const nkHasMusic = 'MUSIC_ON' in nk.S;
                nk.m.setJoystickButton(2, 'fire', true);
                for (let f = 0; f < 6; f++) nk.m.runFrame(nk.buf);
                nk.m.setJoystickButton(2, 'fire', false);
                for (let f = 0; f < 25; f++) nk.m.runFrame(nk.buf);
                const nkGameFilter = nk.m.sid.filter.filt;

                return {{ sh, kj, rf, nkHasMusic, nkGameFilter }};
            }})())"""
        )
    )
    for key in ("sh", "kj", "rf"):
        g = result[key]
        m = g["title"]
        assert m["notes"] >= 20, (key, m)
        assert m["delayed"] == 0, (key, m)
        assert m["v1Hits"] >= 30 and m["v2Hits"] >= 20, (key, m)
        assert m["fltCount"] >= 4 and m["pwCount"] >= 3, (key, m)
        assert g["jOn"] >= 80 and g["jEnded"] and g["jNotes"] >= 5, (key, g)
        assert g["jDelayed"] == 0, (key, g)
        # Calm start tempo (>= 9 frames/8th), gentle lead-in breath, and smooth fade-out to silence.
        assert g["jTempo"] >= 9 and g["jBreath"] >= 8, (key, g)
        assert (
            g["fadeFrames"] >= 30 and g["fadeStartEnv"] >= 40 and g["fadeEndEnv"] <= 10
        ), (key, g)
        assert g["playMusic"] == 0 and g["playFilter"] == 0, (key, g)
    assert not result["nkHasMusic"]
    assert result["nkGameFilter"] == 0x84


def test_karaja_ik_combat_and_active_opponent(c64):
    source = (GAMES_DIR / "karaja.asm").read_text(encoding="utf-8")
    result = json.loads(
        c64.eval(
            f"""JSON.stringify((() => {{
                const assembled = new Assembler().assemble({json.dumps(source)});
                if (!assembled.success) throw new Error(assembled.errors.map(e => e.message).join('; '));
                const S = assembled.symbols;
                function startBout() {{
                    const m = new C64Machine({{ audioEnabled: false }});
                    for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
                    const cpu = m.cpu;
                    const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
                    for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
                    cpu.P &= ~(4 | 8);
                    m.loadCode(assembled.bytes, assembled.startAddress);
                    cpu.PC = assembled.startAddress;
                    for (let f = 0; f < 40; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', true);
                    for (let f = 0; f < 5; f++) m.runFrame();
                    m.setJoystickButton(2, 'fire', false);
                    let sawBow = false;
                    for (let f = 0; f < 166; f++) {{
                        m.runFrame();
                        if (m.ram[S.F_POSE] === S.POSE_BOW) sawBow = true;
                    }}
                    m._sawBow = sawBow;
                    return m;
                }}

                // 1. Even on White Belt, the opponent closes in quickly and scores on an idle player.
                const m1 = startBout();
                const sawBow = m1._sawBow;
                let firstAttack = -1, cpuAttacks = 0, prevAct = 0;
                for (let f = 0; f < 240; f++) {{
                    m1.runFrame();
                    const act = m1.ram[S.F_ACT + 1];
                    if (act >= 1 && act <= 5 && act !== prevAct) {{
                        cpuAttacks++;
                        if (firstAttack < 0) firstAttack = f;
                    }}
                    prevAct = act;
                }}
                const cpuPoints = m1.ram[S.F_POINTS + 1];

                // 2. Flying jump kick (Up+Right+Fire) and inverted somersault backflip (Left+Fire).
                const m2 = startBout();
                const flyX0 = m2.ram[S.F_X];
                m2.setJoystickButton(2, 'up', true);
                m2.setJoystickButton(2, 'right', true);
                m2.setJoystickButton(2, 'fire', true);
                let flyAct = false, flyPose = false, flyMaxY = 0, flyShadow = false;
                for (let f = 0; f < 24; f++) {{
                    m2.runFrame();
                    if (f === 4) {{
                        m2.setJoystickButton(2, 'up', false);
                        m2.setJoystickButton(2, 'right', false);
                        m2.setJoystickButton(2, 'fire', false);
                    }}
                    if (m2.ram[S.F_ACT] === S.A_FLY) flyAct = true;
                    if (m2.ram[S.F_POSE] === S.POSE_FLY) flyPose = true;
                    if (m2.ram[S.F_Y] > flyMaxY) flyMaxY = m2.ram[S.F_Y];
                    if (m2.ram[S.SHADOW_COL] !== 0xFF) flyShadow = true;
                }}
                const flyDeltaX = m2.ram[S.F_X] - flyX0;
                const p2Mirrored = m2.ram[S.P2_LAST_POSE] !== 0xFF;

                const m2b = startBout();
                const flipX0 = m2b.ram[S.F_X];
                m2b.setJoystickButton(2, 'left', true);
                m2b.setJoystickButton(2, 'fire', true);
                let flipAct = false, flipInverted = false, flipMaxY = 0;
                for (let f = 0; f < 16; f++) {{
                    m2b.runFrame();
                    if (f === 4) {{
                        m2b.setJoystickButton(2, 'left', false);
                        m2b.setJoystickButton(2, 'fire', false);
                    }}
                    if (m2b.ram[S.F_ACT] === S.A_FLIP) flipAct = true;
                    if (m2b.ram[S.F_POSE] === S.POSE_FLIP2) flipInverted = true;
                    if (m2b.ram[S.F_Y] > flipMaxY) flipMaxY = m2b.ram[S.F_Y];
                }}
                const flipDeltaX = m2b.ram[S.F_X] - flipX0;

                // 3. Simultaneous strikes clash: both fighters flash, spark bursts, and smoothly recoil apart.
                const m3 = startBout();
                m3.ram[S.F_X] = 110;
                m3.ram[S.F_X + 1] = 132;
                m3.ram[S.F_ACT + 1] = S.A_PUNCH;
                m3.ram[S.F_TIMER + 1] = 10;
                m3.ram[S.F_HIT_DONE + 1] = 0;
                m3.setJoystickButton(2, 'fire', true);
                let clashed = false, clashSpark = false, clashDist = 0;
                for (let f = 0; f < 12; f++) {{
                    m3.runFrame();
                    if (f === 2) m3.setJoystickButton(2, 'fire', false);
                    if (m3.ram[S.F_FLASH] > 0 && m3.ram[S.F_FLASH + 1] > 0) {{
                        clashed = true;
                        if (m3.ram[S.SPARK_T] > 0) clashSpark = true;
                        clashDist = Math.max(clashDist, m3.ram[S.F_X + 1] - m3.ram[S.F_X]);
                    }}
                }}

                return {{
                    sawBow, firstAttack, cpuAttacks, cpuPoints,
                    flyAct, flyPose, flyMaxY, flyDeltaX, flyShadow, p2Mirrored,
                    flipAct, flipInverted, flipMaxY, flipDeltaX,
                    clashed, clashSpark, clashDist,
                }};
            }})())"""
        )
    )
    assert result["sawBow"]
    assert 0 <= result["firstAttack"] <= 60
    assert result["cpuAttacks"] >= 2 and result["cpuPoints"] >= 2
    assert (
        result["flyAct"]
        and result["flyPose"]
        and result["flyShadow"]
        and result["p2Mirrored"]
        and result["flyMaxY"] >= 12
        and result["flyDeltaX"] > 0
    )
    assert (
        result["flipAct"]
        and result["flipInverted"]
        and result["flipMaxY"] >= 8
        and result["flipDeltaX"] < 0
    )
    assert result["clashed"] and result["clashSpark"] and result["clashDist"] >= 30


@pytest.fixture(scope="module")
def game_probe(c64):
    """probeGame(source): a running game whose routines can be called directly."""
    c64.eval(
        """
        function probeGame(source, frames) {
            const assembled = new Assembler().assemble(source);
            const S = assembled.symbols;
            const m = new C64Machine({ audioEnabled: false });
            const cpu = m.cpu;
            for (let f = 0; f < 300 && !atReady(m); f++) m.runFrame();
            const inRom = pc => (pc >= 0xA000 && pc < 0xC000) || pc >= 0xE000;
            for (let n = 20000; (cpu.P & 4) && inRom(cpu.PC) && n > 0; n--) cpu.step();
            cpu.P &= ~(4 | 8);
            m.loadCode(assembled.bytes, assembled.startAddress);
            cpu.PC = assembled.startAddress;
            const run = n => { for (let i = 0; i < n; i++) m.runFrame(); };
            const press = (button, down) => m.setJoystickButton(2, button, down);
            // JSR name with interrupts off; counts the calls it makes to `watch`.
            const call = (name, X = 0, watch = null) => {
                const saved = [cpu.PC, cpu.SP, cpu.P, cpu.A, cpu.X, cpu.Y];
                const back = 0x02A7;
                m.ram[0x100 + cpu.SP] = (back - 1) >> 8;
                m.ram[0x100 + ((cpu.SP - 1) & 255)] = (back - 1) & 255;
                cpu.SP = (cpu.SP - 2) & 255;
                cpu.P = (cpu.P | 4) & ~8;
                cpu.X = X;
                cpu.PC = S[name];
                let calls = 0;
                for (let n = 0; n < 50000 && cpu.PC !== back; n++) {
                    if (watch && cpu.PC === S[watch]) calls++;
                    cpu.step();
                }
                if (cpu.PC !== back) throw new Error(name + ' did not return');
                [cpu.PC, cpu.SP, cpu.P, cpu.A, cpu.X, cpu.Y] = saved;
                return calls;
            };
            run(frames);
            return { m, S, ram: m.ram, run, press, call };
        }
        """
    )

    def probe(filename, frames, body):
        source = (GAMES_DIR / filename).read_text(encoding="utf-8")
        return json.loads(
            c64.eval(
                "JSON.stringify((() => { const { m, S, ram, run, press, call } ="
                f" probeGame({json.dumps(source)}, {frames}); {body} }})())"
            )
        )

    return probe


def test_rat72_title_takes_fire_after_256_frames(game_probe):
    state = game_probe(
        "rat72.asm",
        80,
        """
        ram[S.STATE_T] = 2; ram[S.STATE_T + 1] = 1;
        const title = ram[S.STATE];
        press('fire', true); run(6); press('fire', false); run(24);
        return { title, after: ram[S.STATE] };
        """,
    )
    assert state["after"] != state["title"]


RAT72_PLAY = """
    press('fire', true); run(6); press('fire', false);
    for (let f = 0; f < 250 && ram[S.STATE] !== S.ST_PLAY; f++) run(1);
"""


def test_rat72_last_ship_lost_as_the_stage_ends_is_game_over(game_probe):
    result = game_probe(
        "rat72.asm",
        80,
        RAT72_PLAY
        + """
        ram[S.SCROLL_X] = ram[S.STAGE_LEN];
        ram[S.SCROLL_X + 1] = ram[S.STAGE_LEN + 1];
        ram[S.LIVES] = 0; ram[S.P_ALIVE] = 0; ram[S.RESPAWN_IN] = 1;
        call('DO_PLAY');
        return { state: ram[S.STATE], over: S.ST_OVER };
        """,
    )
    assert result["state"] == result["over"]


def test_rat72_burst_never_fires_more_than_ten_bullets(game_probe):
    counts = game_probe(
        "rat72.asm",
        80,
        RAT72_PLAY
        + """
        return [0, 3, 4, 9].map(stage => {
            ram[S.STAGE_INDEX] = stage;
            return call('BURST', 0, 'SHOOT');
        });
        """,
    )
    assert counts == [6, 9, 10, 10]


def test_rat72_skulls_are_thrown_back_and_vanish_at_the_edge(game_probe):
    result = game_probe(
        "rat72.asm",
        80,
        RAT72_PLAY
        + """
        const throwSkull = (aux, x) => {
            for (let i = 0; i < 4; i++) ram[S.SK_T + i] = 0;
            ram[S.E_AUX] = aux; ram[S.E_X] = x; ram[S.E_Y] = 90;
            call('WRECK', 0);
            const k = [0, 1, 2, 3].find(i => ram[S.SK_T + i]);
            ram[S.SCROLLING] = 0;
            return k;
        };
        const drift = aux => {
            const k = throwSkull(aux, 100);
            for (let f = 0; f < 10; f++) call('UPDATE_EFFECTS');
            return ram[S.SK_X + k] - 100;
        };
        const faceLeft = drift(0xFF), faceRight = drift(1);
        const k = throwSkull(1, 1);
        for (let f = 0; f < 10; f++) call('UPDATE_EFFECTS');
        return { faceLeft, faceRight, gone: ram[S.SK_T + k] === 0 };
        """,
    )
    assert result == {"faceLeft": 5, "faceRight": -5, "gone": True}


def test_rat72_left_over_snake_links_do_not_join_the_next_snake(game_probe):
    result = game_probe(
        "rat72.asm",
        80,
        RAT72_PLAY
        + """
        ram[S.EX] = 0; ram[S.E_X] = 50; ram[S.E_Y] = 60; ram[S.E_AUX] = 3;
        ram[S.SNAKE_ON] = 0;
        call('MV_FOLLOW', 0);
        ram[S.SNAKE_ON] = 1;
        for (let i = 0; i < 128; i++) { ram[S.TRAIL_X + i] = 199; ram[S.TRAIL_Y + i] = 120; }
        call('MV_FOLLOW', 0);
        return [ram[S.E_X], ram[S.E_Y]];
        """,
    )
    assert result[0] <= 50 and result[1] == 60


# Karaja: past the title, the bow and the pause before the first bout.
KARAJA_BOUT = "press('fire', true); run(4); press('fire', false); run(170);"


def test_karaja_flying_kick_strikes_only_in_its_own_window(game_probe):
    timers = game_probe(
        "karaja.asm",
        40,
        KARAJA_BOUT
        + """
        const timers = [];
        const step = m.cpu.step.bind(m.cpu);
        m.cpu.step = () => {
            if (m.cpu.PC === S.RESOLVE_ATTACK && m.cpu.X === 0) timers.push(ram[S.F_TIMER]);
            return step();
        };
        press('up', true); press('right', true); press('fire', true); run(2);
        press('up', false); press('right', false); press('fire', false); run(24);
        return timers;
        """,
    )
    assert timers and max(timers) <= 13


def test_karaja_rearms_fire_during_a_move(game_probe):
    armed = game_probe(
        "karaja.asm",
        40,
        KARAJA_BOUT
        + """
        press('fire', true); run(3);
        const held = ram[S.FIRE_ARMED];
        press('fire', false); run(2);
        return { held, busy: ram[S.F_TIMER] > 0, released: ram[S.FIRE_ARMED] };
        """,
    )
    assert armed == {"held": 0, "busy": True, "released": 1}


def test_karaja_spark_and_shadow_stay_with_fighters_at_the_right_edge(game_probe):
    result = game_probe(
        "karaja.asm",
        40,
        KARAJA_BOUT
        + """
        ram[S.F_X] = 216; ram[S.F_X + 1] = 238; ram[S.F_Y + 1] = 10;
        m.cpu.Y = 19;
        call('TRIGGER_SPARK');
        call('PLACE_FIGHTERS');
        return [ram[S.SPARK_COL_X], ram[S.SHADOW_COL + 1]];
        """,
    )
    assert result == [32, 32]


def test_nishikado_shot_hits_an_alien_that_steps_onto_it(game_probe):
    result = game_probe(
        "nishikado.asm",
        40,
        """
        press('fire', true); run(4); press('fire', false); run(60);
        // The bottom-left alien, with a shot's tip in the top line of its cell:
        // one step up would take the tip out of it.
        const row = ram[S.FTOP] + 8, col = ram[S.FX];
        const code = ram[0x400 + row * 40 + col];
        const before = ram[S.ALIVE_COUNT];
        const x = col * 8 + 24;
        ram[S.SPR_XLO + S.S_SHOT] = x & 255;
        ram[S.SPR_XHI + S.S_SHOT] = x >> 8;
        ram[S.SPR_Y + S.S_SHOT] = 50 + row * 8;
        ram[S.SPR_ON] |= 1 << S.S_SHOT;
        call('MOVE_SHOT');
        return {
            onAlien: code >= S.C_ALIEN_A && code < S.C_BANG,
            hits: before - ram[S.ALIVE_COUNT],
            hitCell: ram[0x400 + row * 40 + col] !== code,
            shotGone: !(ram[S.SPR_ON] & (1 << S.S_SHOT)),
        };
        """,
    )
    assert result == {"onAlien": True, "hits": 1, "hitCell": True, "shotGone": True}


def test_rockfall_nothing_moves_once_the_player_is_out(game_probe):
    scans = game_probe(
        "rockfall.asm",
        100,
        """
        press('fire', true); run(5); press('fire', false); run(150);
        const scans = { alive: 0, out: 0 };
        let mode = 'alive';
        const step = m.cpu.step.bind(m.cpu);
        m.cpu.step = () => {
            if (m.cpu.PC === S.SCAN_CAVE) scans[mode]++;
            // As if this turn's move had reached the exit.
            if (mode === 'out' && m.cpu.PC === S.MOVE_PLAYER) ram[S.DONE] = 1;
            return step();
        };
        run(30);
        mode = 'out';
        run(12);
        return scans;
        """,
    )
    assert scans["alive"] > 0
    assert scans["out"] == 0


SHIGERU_START = """
    press('fire', true); run(4); press('fire', false);
    for (let f = 0; f < 220 && !ram[S.GROUND_SPLIT]; f++) run(1);
    // Clears the stage before `level` (0-2), then waits for play to begin.
    const goToLevel = level => {
        ram[S.LEVEL] = level - 1; ram[S.HERO_STATE] = 2; ram[S.STATE_TIMER] = 1;
        for (let f = 0; f < 10 && ram[S.GROUND_SPLIT]; f++) run(1);
        for (let f = 0; f < 300 && !ram[S.GROUND_SPLIT]; f++) run(1);
        run(2);
    };
    const respawn = () => {
        ram[S.HERO_STATE] = 1; ram[S.STATE_TIMER] = 1;
        for (let f = 0; f < 20 && ram[S.HERO_STATE]; f++) run(1);
    };
"""


def test_shigeru_checkpoint_restart_leaves_time_to_react(game_probe):
    frames = game_probe(
        "shigeru.asm",
        40,
        SHIGERU_START
        + """
        goToLevel(2);
        ram[S.CHECKPOINT] = ram[S.CHECK_COL] = 59;
        respawn();
        if (ram[S.LEVEL] !== 2 || ram[S.HERO_STATE]) throw new Error(`level ${ram[S.LEVEL]}, state ${ram[S.HERO_STATE]}`);
        let n = 0;
        while (n < 100 && !ram[S.HERO_STATE]) { run(1); n++; }
        return n;
        """,
    )
    assert frames >= 40


def test_shigeru_running_out_of_time_restarts_the_clock(game_probe):
    result = game_probe(
        "shigeru.asm",
        40,
        SHIGERU_START
        + """
        const clock = () => ram[S.TIME_LO] | (ram[S.TIME_HI] << 8);
        ram[S.TIME_LO] = 0x77; ram[S.TIME_HI] = 0; ram[S.SECOND] = 40;
        respawn();
        const kept = clock();
        ram[S.TIME_LO] = 1; ram[S.SECOND] = 1;
        for (let f = 0; f < 10 && !ram[S.HERO_STATE]; f++) run(1);
        const timedOut = ram[S.HERO_STATE];
        respawn();
        return { kept, timedOut, restarted: clock() === S.STAGE_TIME };
        """,
    )
    assert result == {"kept": 0x77, "timedOut": 1, "restarted": True}


def test_shigeru_every_twentieth_relic_and_the_last_life_are_counted(game_probe):
    result = game_probe(
        "shigeru.asm",
        40,
        SHIGERU_START
        + """
        const gained = [0x18, 0x19, 0x99].map(relics => {
            ram[S.LIVES] = 3; ram[S.RELICS] = relics;
            call('GOT_RELIC');
            return ram[S.LIVES] - 3;
        });
        ram[S.LIVES] = 1;
        respawn();
        return { gained, lives: ram[S.LIVES], shown: ram[S.SCREEN + 40 + 37] - 48 };
        """,
    )
    assert result == {"gained": [0, 1, 1], "lives": 0, "shown": 0}


def test_shigeru_rope_stays_until_it_has_left_the_screen(game_probe):
    result = game_probe(
        "shigeru.asm",
        40,
        SHIGERU_START
        + """
        ram[S.ROPE_COUNT] = 1; ram[S.ROPE_COL] = 40;
        return [-40, -16, 0, 200, 340].map(x => {
            const cam = 39 * 16 - x;
            ram[S.CAM_X] = cam & 255; ram[S.CAM_X + 1] = cam >> 8;
            call('UPDATE_ROPE');
            return ram[S.ROPE_ACTIVE];
        });
        """,
    )
    assert result == [0, 1, 1, 1, 0]


def test_shigeru_every_obstacle_finds_a_free_slot(game_probe):
    missed = game_probe(
        "shigeru.asm",
        40,
        SHIGERU_START
        + """
        const missed = [];
        for (let level = 0; level < 3; level++) {
            if (level) goToLevel(level);
            // Run through at full speed, out of reach of everything.
            for (let f = 0; f < 1100 && ram[S.LEVEL] === level; f++) {
                const px = ram[S.PX] | (ram[S.PX + 1] << 8);
                if (px > 1900) break;
                const next = px + 2;
                ram[S.PX] = next & 255; ram[S.PX + 1] = next >> 8;
                ram[S.PY] = 60; ram[S.VY_LO] = ram[S.VY_HI] = 0;
                run(1);
            }
            for (let i = 0; i < ram[S.SPAWN_COUNT]; i++)
                if (!ram[S.SPAWN_USED + i]) missed.push([level + 1, ram[S.SPAWN_COL + i]]);
        }
        return missed;
        """,
    )
    assert missed == []
