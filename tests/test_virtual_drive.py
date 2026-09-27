"""The virtual 1541 on the real KERNAL: LOAD, SAVE, OPEN/CLOSE, GET#/PRINT#,
the command channel and LOAD"$", plus the machine features that came with
it (RESTORE, PAL/NTSC)."""

import json
from pathlib import Path

import pytest

from tests.test_disk_image import t64_image
from tests.test_utils import (
    C64_MACHINE_MODULES,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)

SAMPLE_DISKS = [
    Path(r"C:\collection\retro\c64\279_1942_1986_Elite.d64"),
    Path(r"C:\collection\retro\c64\Commando.d64"),
]

# Calls SETLFS (file 1, device 8, secondary address 1), SETNAM ("DATA" at
# $C050) and LOAD, then stores the flags, the end address X/Y and ST at
# $C040-$C043. The last byte is RTS; tests that step the CPU replace it
# with a JMP to itself.
LOADER = [
    0xA9,
    0x01,
    0xA2,
    0x08,
    0xA0,
    0x01,
    0x20,
    0xBA,
    0xFF,
    0xA9,
    0x04,
    0xA2,
    0x50,
    0xA0,
    0xC0,
    0x20,
    0xBD,
    0xFF,
    0xA9,
    0x00,
    0x20,
    0xD5,
    0xFF,
    0x08,
    0x8E,
    0x41,
    0xC0,
    0x8C,
    0x42,
    0xC0,
    0x68,
    0x8D,
    0x40,
    0xC0,
    0xA5,
    0x90,
    0x8D,
    0x43,
    0xC0,
    0x60,
]
LOADER_END = 0xC000 + len(LOADER) - 1


@pytest.fixture(scope="module")
def drive_ctx():
    ctx = create_mini_racer_context()
    load_js_modules(
        ctx,
        C64_MACHINE_MODULES
        + ["basic-tokenizer.js", "disk-image.js", "virtual-drive.js"],
    )
    ctx.eval(
        """
        function driveScreen(machine) {
            const rows = [];
            for (let row = 0; row < 25; row++) {
                let text = '';
                for (let col = 0; col < 40; col++) {
                    const code = machine.ram[0x400 + row * 40 + col] & 0x7F;
                    text += code >= 1 && code <= 26 ? String.fromCharCode(64 + code)
                        : code >= 32 && code < 64 ? String.fromCharCode(code) : ' ';
                }
                rows.push(text.trimEnd());
            }
            return rows.join('\\n');
        }
        function driveLastLine(machine) {
            return driveScreen(machine).split('\\n').filter((row) => row.length).pop() ?? '';
        }
        // BASIC is back when READY. is the last line printed
        function driveWaitReady(machine, maxFrames = 1500) {
            for (let frame = 0; frame < maxFrames; frame++) {
                machine.runFrame();
                if (machine.ram[0xC6] === 0 && driveLastLine(machine) === 'READY.') return frame;
            }
            return -1;
        }
        // Clear the screen (CLR) and type a line into BASIC
        function driveType(machine, text) {
            for (const ch of '\\x93' + text + '\\r') {
                while (machine.ram[0xC6] >= 10) machine.runFrame();
                machine.addKey(ch.charCodeAt(0));
                machine.runFrame();
            }
        }
        function driveCommand(machine, text) {
            driveType(machine, text);
            const frames = driveWaitReady(machine);
            return { frames, screen: driveScreen(machine) };
        }
        // A numbered line is stored without a READY.
        function driveEnterLines(machine, lines) {
            for (const line of lines) {
                driveType(machine, line);
                for (let i = 0; i < 5; i++) machine.runFrame();
            }
        }
        function driveBoot(image = null) {
            const machine = new C64Machine({ audioEnabled: false });
            const drive = new VirtualDrive();
            drive.attach(machine);
            if (image) drive.mount(image);
            for (let i = 0; i < 150; i++) machine.runFrame();
            return { machine, drive };
        }
        function basicPrg(source) {
            return new BASICTokenizer().tokenize(source).bytes;
        }
        function driveBytes(machine, from, length) {
            return Array.from({ length }, (_, i) => machine.peek(from + i));
        }
        function programInMemory(machine) {
            const end = machine.peek(0x2D) | (machine.peek(0x2E) << 8);
            return [0x01, 0x08, ...driveBytes(machine, 0x0801, end - 0x0801)];
        }
        """
    )
    return ctx


def run(ctx, script):
    return eval_json(ctx, f"(() => {{ {script} }})()")


def test_load_dollar_and_list_show_the_directory(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('TEST DISK', '01');
        disk.writeFile('HELLO', basicPrg('10 PRINT "HELLO"'), 'PRG');
        disk.writeFile('NOTES', new Uint8Array(1000), 'SEQ');
        const { machine } = driveBoot(disk);
        const load = driveCommand(machine, 'LOAD"$",8');
        return { load, list: driveCommand(machine, 'LIST') };
        """,
    )
    assert result["load"]["frames"] >= 0
    assert "SEARCHING FOR $\nLOADING\nREADY." in result["load"]["screen"]
    assert (
        '0 "TEST DISK       " 01 2A\n1    "HELLO"            PRG\n4    "NOTES"            SEQ\n'
        "659 BLOCKS FREE.\nREADY." in result["list"]["screen"]
    )


def test_load_and_run_a_basic_program(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('PROGRAMS', '01');
        disk.writeFile('HELLO', basicPrg('10 PRINT "HELLO FROM DISK"'), 'PRG');
        const { machine, drive } = driveBoot(disk);
        const load = driveCommand(machine, 'LOAD"HELLO",8');
        return { load, run: driveCommand(machine, 'RUN'), status: drive.status, led: drive.ledOn };
        """,
    )
    assert "SEARCHING FOR HELLO\nLOADING\nREADY." in result["load"]["screen"]
    assert "HELLO FROM DISK" in result["run"]["screen"]
    assert result["status"] == "00, OK,00,00"
    # LOAD closed its file again
    assert result["led"] is False


def test_load_star_skips_separators_and_loads_to_the_file_address(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('STAR', '01');
        const separator = disk.writeFile('----------------', [0], 'SEQ');
        disk.bytes.set([0x80, 18, 0], separator.slot + 2);   // a DEL line pointing at the BAM
        disk.writeFile('NOTES', [1, 2, 3], 'SEQ');
        disk.writeFile('CODE', [0x00, 0xC0, 0xA9, 0x42, 0x60], 'PRG');
        disk.writeFile('LATER', [0x00, 0xC0, 0xEA, 0xEA, 0xEA], 'PRG');
        const { machine } = driveBoot(disk);
        const load = driveCommand(machine, 'LOAD"*",8,1');
        return { screen: load.screen, code: driveBytes(machine, 0xC000, 3) };
        """,
    )
    assert "SEARCHING FOR *\nLOADING\nREADY." in result["screen"]
    assert result["code"] == [0xA9, 0x42, 0x60]


def test_machine_code_loads_through_setlfs_setnam_and_load(drive_ctx):
    result = run(
        drive_ctx,
        f"""
        const disk = D64Image.blank('CODE', '01');
        const data = Array.from({{ length: 600 }}, (_, i) => (i * 13) & 0xFF);
        disk.writeFile('DATA', [0x00, 0x30, ...data], 'PRG');
        const {{ machine }} = driveBoot(disk);
        machine.loadCode({json.dumps(LOADER)}, 0xC000);
        machine.loadCode([0x44, 0x41, 0x54, 0x41], 0xC050);
        const sys = driveCommand(machine, 'SYS49152');
        return {{
            screen: sys.screen,
            loaded: JSON.stringify(driveBytes(machine, 0x3000, 600)) === JSON.stringify(data),
            results: driveBytes(machine, 0xC040, 4),
        }};
        """,
    )
    assert "SEARCHING FOR DATA\nLOADING\nREADY." in result["screen"]
    assert result["loaded"]
    flags, end_low, end_high, status = result["results"]
    assert flags & 0x01 == 0
    assert end_low | (end_high << 8) == 0x3000 + 600
    assert status == 0x40


def test_single_stepping_the_cpu_through_a_kernal_load(drive_ctx):
    loader = LOADER[:-1] + [0x4C, LOADER_END & 0xFF, LOADER_END >> 8]
    result = run(
        drive_ctx,
        f"""
        const disk = D64Image.blank('STEP', '01');
        disk.writeFile('DATA', [0x00, 0x30, 1, 2, 3, 4, 5], 'PRG');
        const {{ machine, drive }} = driveBoot(disk);
        machine.loadCode({json.dumps(loader)}, 0xC000);
        machine.loadCode([0x44, 0x41, 0x54, 0x41], 0xC050);
        machine.cpu.PC = 0xC000;
        let steps = 0;
        while (machine.cpu.PC !== {LOADER_END} && steps < 1000000) {{
            machine.cpu.step();
            steps++;
        }}
        return {{
            steps, data: driveBytes(machine, 0x3000, 5), results: driveBytes(machine, 0xC040, 4),
            activity: drive.activity,
        }};
        """,
    )
    assert result["steps"] < 1000000
    assert result["data"] == [1, 2, 3, 4, 5]
    assert result["results"][1:] == [0x05, 0x30, 0x40]
    assert result["activity"] > 7


def test_save_creates_then_refuses_then_replaces(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('SAVES', '01');
        const { machine, drive } = driveBoot(disk);
        let changes = 0;
        drive.onChange = (image) => { if (image === disk) changes++; };
        driveEnterLines(machine, ['10 PRINT"ONE"']);
        const first = programInMemory(machine);
        const save = driveCommand(machine, 'SAVE"NEW",8');
        const created = Array.from(disk.readFile('NEW'));
        driveEnterLines(machine, ['20 PRINT"TWO"']);
        const second = programInMemory(machine);
        driveCommand(machine, 'SAVE"NEW",8');
        const refused = { status: drive.status, file: Array.from(disk.readFile('NEW')) };
        driveCommand(machine, 'SAVE"@0:NEW",8');
        return {
            saveScreen: save.screen, createdMatches: JSON.stringify(created) === JSON.stringify(first),
            refusedStatus: refused.status, kept: JSON.stringify(refused.file) === JSON.stringify(first),
            replaced: JSON.stringify(Array.from(disk.readFile('NEW'))) === JSON.stringify(second),
            status: drive.status, changes, files: disk.directory().map((e) => e.text + ' ' + e.type),
        };
        """,
    )
    assert "SAVING NEW\nREADY." in result["saveScreen"]
    assert result["createdMatches"]
    # A 1541 refuses to overwrite and drops the data; only the error channel says so
    assert result["refusedStatus"] == "63,FILE EXISTS,00,00"
    assert result["kept"]
    assert result["replaced"]
    assert result["status"] == "00, OK,00,00"
    assert result["changes"] == 2
    assert result["files"] == ["NEW PRG"]


def test_scratch_through_the_command_channel(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('SCRATCH', '01');
        disk.writeFile('NEW', [1, 8, 0, 0], 'PRG');
        disk.writeFile('OTHER', [1, 8, 0, 0], 'PRG');
        const { machine, drive } = driveBoot(disk);
        let changes = 0;
        drive.onChange = () => changes++;
        driveCommand(machine, 'OPEN15,8,15,"S0:NEW":CLOSE15');
        return { status: drive.status, files: disk.directory().map((e) => e.text), changes };
        """,
    )
    assert result == {
        "status": "01, FILES SCRATCHED,01,00",
        "files": ["OTHER"],
        "changes": 1,
    }


def test_error_channel_reads_73_after_reset_then_ok(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('ERRORS', '01');
        disk.writeFile('HELLO', [1, 8, 0, 0], 'PRG');
        const { machine, drive } = driveBoot(disk);
        driveEnterLines(machine, [
            '10 OPEN15,8,15:INPUT#15,A,B$,C,D:CLOSE15',
            '20 PRINT A;"/";B$;"/";C;"/";D',
        ]);
        const afterReset = driveCommand(machine, 'RUN').screen;
        driveCommand(machine, 'OPEN2,8,2,"NOPE":CLOSE2');
        const notFound = drive.status;
        driveCommand(machine, 'OPEN2,8,2,"HELLO":CLOSE2');
        return { afterReset, notFound, afterSuccess: driveCommand(machine, 'RUN').screen };
        """,
    )
    assert " 73 /CBM DOS V2.6 1541/ 0 / 0" in result["afterReset"]
    assert result["notFound"] == "62,FILE NOT FOUND,00,00"
    assert " 0 /OK/ 0 / 0" in result["afterSuccess"]


def test_seq_files_through_print_input_and_get(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('SEQ', '01');
        const { machine } = driveBoot(disk);
        const program = [
            '10 OPEN2,8,2,"LOG,S,W":PRINT#2,"ALPHA":PRINT#2,"BETA":CLOSE2',
            '20 OPEN2,8,2,"LOG,S,R":INPUT#2,A$,B$:CLOSE2:PRINT A$;"+";B$',
            '30 OPEN2,8,2,"LOG":N=0',
            '40 GET#2,C$:N=N+1:IF ST=0 THEN 40',
            '50 CLOSE2:PRINT N;ST',
        ];
        driveEnterLines(machine, program);
        const screen = driveCommand(machine, 'RUN').screen;
        const log = disk.findFile('LOG');
        return { screen, type: log.type, data: Array.from(disk.readFile(log)) };
        """,
    )
    assert "ALPHA+BETA\n 11  64\n\nREADY." in result["screen"]
    assert result["type"] == "SEQ"
    assert result["data"] == list(b"ALPHA\rBETA\r")


def test_directory_read_with_open_and_get(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('LISTING', '01');
        disk.writeFile('HELLO', [1, 8, 0, 0], 'PRG');
        disk.writeFile('OTHER', [1, 8, 0, 0], 'PRG');
        const { machine } = driveBoot(disk);
        driveEnterLines(machine, [
            '10 OPEN1,8,0,"$"+F$:N=0',
            '20 GET#1,A$:N=N+1:IF ST=0 THEN 20',
            '30 CLOSE1:PRINT N',
        ]);
        const all = driveCommand(machine, 'RUN').screen;
        const filtered = driveCommand(machine, 'F$=":H*":GOTO 10').screen;
        return { all, filtered, sizes: [disk.directoryProgram().length, disk.directoryProgram('H*').length] };
        """,
    )
    # Secondary address 0 gets the LOAD"$" program, load address included
    assert result["sizes"] == [128, 96]
    assert " 128\n" in result["all"]
    assert " 96\n" in result["filtered"]


def test_command_channel_commands(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('COMMANDS', '01');
        disk.writeFile('OLD', [1, 8, 0, 0], 'PRG');
        const { machine } = driveBoot(disk);
        driveEnterLines(machine, [
            '10 OPEN15,8,15',
            '20 PRINT#15,"R0:NEWNAME=OLD":GOSUB 100',
            '30 PRINT#15,"X":GOSUB 100',
            '40 PRINT#15,"UJ":GOSUB 100',
            '50 PRINT#15,"N:FRESH,99":GOSUB 100',
            '60 CLOSE15:END',
            '100 INPUT#15,E,E$,T,S:PRINT E;E$:RETURN',
        ]);
        driveCommand(machine, 'RUN');
        return {
            screen: driveScreen(machine), name: disk.name, id: disk.id,
            files: disk.directory().length, free: disk.blocksFree,
        };
        """,
    )
    assert " 0 OK\n 31 SYNTAX ERROR\n 73 CBM DOS V2.6 1541\n 0 OK" in result["screen"]
    assert (result["name"], result["id"], result["files"], result["free"]) == (
        "FRESH",
        "99 2A",
        0,
        664,
    )


def test_a_tape_image_is_served_write_protected(drive_ctx):
    drive_ctx.eval(f"var tapeImage = new Uint8Array({json.dumps(list(t64_image()))});")
    result = run(
        drive_ctx,
        """
        const tape = T64Image.fromBytes(tapeImage);
        const { machine, drive } = driveBoot(tape);
        const load = driveCommand(machine, 'LOAD"SECOND",8,1').screen;
        const loaded = driveBytes(machine, 0xC000, 8);
        // As on a real C64, a direct-mode LOAD of machine code leaves BASIC's
        // end of program at $C008: NEW before using BASIC again.
        driveCommand(machine, 'NEW');
        driveCommand(machine, 'SAVE"X",8');
        const saved = drive.status;
        driveCommand(machine, 'LOAD"$",8');
        return { load, loaded, saved, readOnly: drive.readOnly, list: driveCommand(machine, 'LIST').screen };
        """,
    )
    assert "LOADING\nREADY." in result["load"]
    assert result["loaded"] == list(range(100, 108))
    assert result["readOnly"] and result["saved"] == "26,WRITE PROTECT ON,00,00"
    assert (
        '0 "MY TAPE         " T64\n1    "FIRST"            PRG\n1    "SECOND"'
        in result["list"]
    )
    assert "0 BLOCKS FREE." in result["list"]


def test_other_devices_are_not_present(drive_ctx):
    screen = run(
        drive_ctx,
        """
        const { machine } = driveBoot(D64Image.blank('ANY', '01'));
        return driveCommand(machine, 'LOAD"X",9').screen;
        """,
    )
    assert "?DEVICE NOT PRESENT  ERROR" in screen


def test_an_empty_drive_reports_file_not_found(drive_ctx):
    result = run(
        drive_ctx,
        """
        const { machine, drive } = driveBoot();
        return { screen: driveCommand(machine, 'LOAD"X",8').screen, status: drive.status };
        """,
    )
    assert "SEARCHING FOR X\n?FILE NOT FOUND  ERROR" in result["screen"]
    assert result["status"] == "74,DRIVE NOT READY,00,00"


def test_reset_keeps_the_disk_and_the_traps(drive_ctx):
    result = run(
        drive_ctx,
        """
        const disk = D64Image.blank('RESET', '01');
        disk.writeFile('HELLO', basicPrg('10 PRINT "STILL HERE"'), 'PRG');
        const { machine, drive } = driveBoot(disk);
        driveCommand(machine, 'LOAD"NOPE",8');
        const before = drive.status;
        machine.reset();
        const after = drive.status;
        for (let i = 0; i < 150; i++) machine.runFrame();
        driveCommand(machine, 'LOAD"HELLO",8');
        return {
            before, after, mounted: drive.image === disk, trap: machine.cpu.trap === drive.trap,
            run: driveCommand(machine, 'RUN').screen,
        };
        """,
    )
    assert result["before"] == "62,FILE NOT FOUND,00,00"
    assert result["after"] == "73,CBM DOS V2.6 1541,00,00"
    assert result["mounted"] and result["trap"]
    assert "STILL HERE" in result["run"]


def test_nothing_is_trapped_when_the_kernal_is_banked_out(drive_ctx):
    result = run(
        drive_ctx,
        """
        const { machine, drive } = driveBoot(D64Image.blank('BANKS', '01'));
        const cpu = machine.cpu;
        const stepAt = (port) => {
            machine.write(0x0001, port);
            machine.write(0xEE13, 0xA9);   // LDA #$42 in the RAM under ACPTR
            machine.write(0xEE14, 0x42);
            cpu.irqPending = cpu.nmiPending = false;
            cpu.P |= 0x04;
            cpu.SP = 0xF0;
            machine.write(0x01F1, 0x33);   // return address $1233, so RTS goes to $1234
            machine.write(0x01F2, 0x12);
            cpu.A = 0;
            cpu.PC = 0xEE13;
            machine.write(0x90, 0);
            const activity = drive.activity;
            cpu.step();
            return [cpu.PC, cpu.A, cpu.SP, machine.read(0x90), drive.activity - activity];
        };
        return { bankedOut: stepAt(0x35), bankedIn: stepAt(0x37) };
        """,
    )
    # RAM code at $EE13 runs as is; with the KERNAL mapped, ACPTR is replaced
    # (nobody is talking, so it times out: EOI and read timeout in ST)
    assert result["bankedOut"] == [0xEE15, 0x42, 0xF0, 0x00, 0]
    assert result["bankedIn"] == [0x1234, 0x0D, 0xF2, 0x42, 0]


def test_run_stop_restore_warm_starts_basic(drive_ctx):
    result = run(
        drive_ctx,
        """
        const { machine } = driveBoot();
        machine.loadCode([0x4C, 0x00, 0xC0], 0xC000);   // JMP * at $C000
        for (const ch of 'SYS49152\\r') machine.addKey(ch.charCodeAt(0));
        for (let i = 0; i < 30; i++) machine.runFrame();
        machine.setKey(7, 7, true);
        for (let i = 0; i < 10; i++) machine.runFrame();
        const stillLooping = machine.cpu.PC >= 0xC000 && machine.cpu.PC <= 0xC002;
        machine.pressRestore();
        const frames = driveWaitReady(machine, 200);
        machine.setKey(7, 7, false);
        return { stillLooping, frames, pc: machine.cpu.PC, screen: driveScreen(machine) };
        """,
    )
    # RUN/STOP alone cannot stop machine code; with RESTORE the NMI handler can
    assert result["stillLooping"]
    assert result["frames"] >= 0
    assert not 0xC000 <= result["pc"] <= 0xC002
    assert result["screen"].strip().startswith("READY.")


def test_ntsc_boots_and_fills_the_frame(drive_ctx):
    result = run(
        drive_ctx,
        """
        const machine = new C64Machine({ audioEnabled: false });
        machine.setVideoStandard('ntsc');
        machine.reset();
        for (let i = 0; i < 200; i++) machine.runFrame();
        const frame = machine.vic.frameBuffer;
        const width = FRAME_BUFFER_WIDTH;
        const border = frame[0];
        const bottomRows = frame.subarray(248 * width, FRAME_BUFFER_HEIGHT * width);
        const ntsc = {
            flag: machine.peek(0x02A6), rate: machine.frameRate, standard: machine.videoStandard,
            cycles: machine.cyclesPerFrame, ready: driveScreen(machine).includes('READY.'),
            bottomIsBorder: bottomRows.every((pixel) => pixel === border),
        };
        machine.setVideoStandard('pal');
        machine.reset();
        for (let i = 0; i < 150; i++) machine.runFrame();
        return { ntsc, pal: { flag: machine.peek(0x02A6), rate: machine.frameRate, cycles: machine.cyclesPerFrame } };
        """,
    )
    # The KERNAL measures the raster at boot: $02A6 is 0 on NTSC, 1 on PAL
    assert result["ntsc"]["flag"] == 0 and result["pal"]["flag"] == 1
    assert result["ntsc"]["rate"] == pytest.approx(1022727 / (65 * 263))
    assert result["pal"]["rate"] == pytest.approx(985248 / (63 * 312))
    assert (result["ntsc"]["cycles"], result["pal"]["cycles"]) == (17095, 19656)
    assert result["ntsc"]["standard"] == "ntsc" and result["ntsc"]["ready"]
    # 263 lines leave the bottom of the PAL-sized frame to the border
    assert result["ntsc"]["bottomIsBorder"]


@pytest.mark.parametrize("disk", SAMPLE_DISKS, ids=[disk.stem for disk in SAMPLE_DISKS])
def test_sample_disk_loads_and_runs(drive_ctx, disk):
    if not disk.exists():
        pytest.skip(f"{disk.name} not available")
    drive_ctx.eval(
        f"var sampleDisk = new Uint8Array({json.dumps(list(disk.read_bytes()))});"
    )
    result = run(
        drive_ctx,
        """
        const image = D64Image.fromBytes(sampleDisk);
        const { machine, drive } = driveBoot(image);
        const load = driveCommand(machine, 'LOAD"*",8,1');
        const before = Array.from(machine.vic.frameBuffer).join();
        for (const ch of 'RUN\\r') machine.addKey(ch.charCodeAt(0));
        for (let i = 0; i < 400; i++) machine.runFrame();
        return {
            load, halted: machine.cpu.halted,
            transferred: drive.activity >= image.readFile(image.findFile('*', { type: 'PRG' })).length,
            changed: Array.from(machine.vic.frameBuffer).join() !== before,
        };
        """,
    )
    assert result["load"]["frames"] >= 0
    assert "LOADING\nREADY." in result["load"]["screen"]
    assert result["transferred"]
    assert not result["halted"]
    assert result["changed"]


@pytest.mark.parametrize("name", ["A,B", "0:A", "$A", "@A", "#A", "?"])
def test_a_chosen_file_loads_whatever_its_name_means_to_dos(drive_ctx, name):
    """The visitor picked this entry, so LOAD must not search for it by name."""
    result = run(
        drive_ctx,
        f"""
        const chosen = basicPrg('10 PRINT "CHOSEN"');
        const disk = D64Image.blank('DISK', '01');
        disk.writeFile('OTHER', basicPrg('10 REM'), 'PRG');
        disk.writeFile('CHOSEN', chosen, 'PRG');
        const {{ machine, drive }} = driveBoot(disk);
        const name = {json.dumps(name)};
        drive.chooseFile([...name].map(c => c.charCodeAt(0)), disk.directory()[1]);
        driveCommand(machine, `LOAD"${{name}}",8`);
        const first = programInMemory(machine);
        driveCommand(machine, 'LOAD"*",8');
        return {{ first, chosen: Array.from(chosen), second: programInMemory(machine) }};
        """,
    )
    assert result["first"] == result["chosen"]
    assert result["second"] != result["chosen"]
