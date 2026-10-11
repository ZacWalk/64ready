"""Lynx, zipcode, G64, D71 and D81 disks, and TAP tapes through the cassette deck."""

import json

import pytest

from tests.test_utils import create_crt_context, eval_json, load_js_modules

SECTORS = [21] * 17 + [19] * 7 + [18] * 6 + [17] * 5
GCR = [10, 11, 18, 19, 14, 15, 22, 23, 9, 25, 26, 27, 13, 29, 30, 21]


@pytest.fixture(scope="module")
def media():
    ctx = create_crt_context()
    load_js_modules(ctx, ["disk-image.js", "disk-formats.js", "datasette.js"])
    ctx.eval(
        """
        const contents = disk => disk.directory()
            .map(entry => [entry.text, entry.type, Array.from(disk.readFile(entry))]);
        const failure = action => { try { action(); return null; } catch (e) { return e.message; } };
        const PROGRAM = Uint8Array.from({ length: 700 }, (_, i) => i < 400 ? 7 : (i * 13) & 0xFF);
        """
    )
    return ctx


def load_bytes(ctx, name, data):
    ctx.eval(f"var {name} = new Uint8Array({json.dumps(list(data))});")


@pytest.fixture(scope="module")
def d64(media):
    """A disk with one program whose sectors are both flat and busy."""
    return bytes(
        eval_json(
            media,
            """(() => {
                const disk = D64Image.blank('ORIGINAL', '64');
                disk.writeFile('PROGRAM', PROGRAM, 'PRG');
                return Array.from(disk.toBytes());
            })()""",
        )
    )


def lynx(files):
    header = b"\x01\x08\x0b\x08\x0a\x00\x97\x00\x00\x00\r 1  *LYNX XV\r"
    header += b" %d \r" % len(files)
    data = b""
    for name, kind, body in files:
        blocks = -(-len(body) // 254)
        used = len(body) - (blocks - 1) * 254 + 1
        header += name.ljust(16, b"\xa0") + b"\r %d \r%s\r %d \r" % (
            blocks,
            kind,
            used,
        )
        data += body.ljust(blocks * 254, b"\0")
    return header.ljust(254, b"\0") + data


def test_a_lynx_archive_opens_as_a_disk(media):
    files = [
        (b"FIRST", b"P", bytes(range(254)) + b"\x01\x02"),
        (b"A\rB", b"S", b"\x09" * 254),
    ]
    load_bytes(media, "archive", lynx(files))
    assert eval_json(media, "contents(lynxToD64(archive, 'X'))") == [
        ["FIRST", "PRG", list(files[0][2])],
        [
            eval_json(media, "petsciiToDisplayText([0x41, 13, 0x42])"),
            "SEQ",
            list(files[1][2]),
        ],
    ]
    assert "cut short" in media.eval(
        "failure(() => lynxToD64(archive.subarray(0, 600), 'X'))"
    )


def zipcode(image):
    """Pack a D64 as 1541 zipcode: flat, run-length and plain sectors."""
    parts = [bytearray(b"\xfe\x0364"), *(bytearray(b"\x00\x04") for _ in range(3))]
    at = 0
    for track, count in enumerate(SECTORS, 1):
        part = parts[(track > 8) + (track > 16) + (track > 25)]
        for sector in range(count):
            data = image[at : at + 256]
            at += 256
            unused = next((b for b in range(256) if b not in data), None)
            if len(set(data)) == 1:
                part += bytes([track | 0x40, sector, data[0]])
                continue
            packed = bytearray()
            i = 0
            while i < 256 and unused is not None:
                run = 1
                while i + run < 256 and run < 255 and data[i + run] == data[i]:
                    run += 1
                packed += bytes(
                    [unused, run, data[i]] if run > 3 else data[i : i + run]
                )
                i += run
            if unused is not None and len(packed) < 250:
                part += bytes([track | 0x80, sector, len(packed), unused]) + packed
            else:
                part += bytes([track, sector]) + data
    return parts


def test_a_zipcode_disk_unpacks_to_the_disk_it_was_made_from(media, d64):
    for i, part in enumerate(zipcode(d64), 1):
        load_bytes(media, f"part{i}", part)
    media.eval(
        "var joined = joinZipcodes([1, 2, 3, 4].map(n => ({"
        "name: `folder/${n}!demo.prg`, bytes: globalThis[`part${n}`] })))"
    )
    assert eval_json(media, "joined.map(file => file.name)") == ["demo.d64"]
    assert bytes(eval_json(media, "Array.from(joined[0].bytes)")) == d64


def gcr(data):
    return "".join(f"{GCR[b >> 4]:05b}{GCR[b & 15]:05b}" for b in data)


def g64(image, tracks, turn):
    """A G64 of some tracks, each turned so that it starts mid-sector."""
    body = bytearray()
    table = [0] * 84
    for track in tracks:
        bits = ""
        for sector in range(SECTORS[track - 1]):
            at = 256 * (sum(SECTORS[: track - 1]) + sector)
            data = image[at : at + 256]
            check = 0
            for byte in data:
                check ^= byte
            bits += "1" * 40
            bits += gcr([8, sector ^ track ^ 0x36 ^ 0x34, sector, track, 0x34, 0x36])
            bits += "01" * 36 + "1" * 40 + gcr([7, *data, check, 0, 0]) + "01" * 36
        bits += "01" * (-len(bits) % 8 // 2)
        bits = bits[turn:] + bits[:turn]
        table[2 * (track - 1)] = 12 + 84 * 8 + len(body)
        raw = int(bits, 2).to_bytes(len(bits) // 8, "big")
        body += len(raw).to_bytes(2, "little") + raw
    header = b"GCR-1541\0" + bytes([84, 0xF8, 0x1E])
    return header + b"".join(n.to_bytes(4, "little") for n in table) + bytes(336) + body


def test_a_g64_is_read_from_its_raw_signal(media, d64):
    # Turned by 1003 bits, a data block runs over the end of each track and
    # its bytes do not line up with the file's.
    load_bytes(media, "raw", g64(d64, range(1, 36), 1003))
    assert bytes(eval_json(media, "Array.from(g64ToD64(raw).toBytes())")) == d64
    load_bytes(media, "protectedDisk", g64(d64, [17], 0))
    assert "needs a real 1541" in media.eval("failure(() => g64ToD64(protectedDisk))")


def test_a_d71_reads_files_on_its_second_side(media):
    result = eval_json(
        media,
        """(() => {
            const bytes = new Uint8Array(2 * 683 * 256);
            const disk = D64Image.blank('TWO SIDES', '71');
            disk.writeFile('FAR', [1], 'PRG');
            bytes.set(disk.toBytes());
            const side2 = 683 * 256;
            bytes.set([0, 4, 10, 20, 30], side2);          // track 36 sector 0
            bytes.set([36, 0], (357 + 1) * 256 + 3);        // the entry's first sector
            const image = D71Image.fromBytes(bytes);
            return { kind: detectMedia('x', bytes), files: contents(image) };
        })()""",
    )
    assert result == {"kind": "d71", "files": [["FAR", "PRG", [10, 20, 30]]]}


def test_a_d81_reads_its_directory_and_files(media):
    result = eval_json(
        media,
        """(() => {
            const bytes = new Uint8Array(3200 * 256);
            const at = (track, sector) => ((track - 1) * 40 + sector) * 256;
            bytes.set([40, 3], at(40, 0));
            bytes.set([0, 255, 0x82, 80, 39, 0x42, 0x49, 0x47].concat(Array(13).fill(0xA0)), at(40, 3));
            bytes.set([1, 0], at(80, 39));
            bytes.set([0, 3, 5, 6], at(1, 0));
            const [[text, type, data]] = contents(D81Image.fromBytes(bytes));
            return [detectMedia('x', bytes), text, type, data.length, data.slice(-2)];
        })()""",
    )
    assert result == ["d81", "BIG", "PRG", 256, [5, 6]]


@pytest.mark.parametrize(
    ("version", "data", "pulses"),
    [
        (0, [0x30, 0, 0x42], [384, 20000, 528]),
        (1, [0x30, 0, 0x10, 0x27, 0x01, 0x42, 0, 1], [384, 75536, 528]),
    ],
)
def test_tap_pulse_lengths(media, version, data, pulses):
    load_bytes(media, "tap", b"C64-TAPE-RAW" + bytes([version] + [0] * 7 + data))
    assert eval_json(media, "Array.from(TapImage.fromBytes(tap).pulses)") == pulses


def test_a_tape_turns_with_play_and_the_motor(media):
    result = eval_json(
        media,
        """(() => {
            const m = new C64Machine({ audioEnabled: false });
            const deck = new Datasette();
            deck.attach(m);
            deck.insert(new TapImage(new Uint32Array(2000).fill(300), 600000));
            m.loadCode([0x4C, 0x00, 0x02], 0x0200);
            m.cpu.PC = 0x0200;
            m.cpu.P = 0x24;
            const run = cycles => { for (let i = 0; i < cycles; i += 3) m.step(); };
            const pulsed = () => (m.read(0xDC0D) & 0x10) !== 0;
            const result = { up: m.read(1) & 0x10 };
            m.write(1, 0x37);
            deck.play();
            result.down = m.read(1) & 0x10;
            run(3000);
            result.motorOff = [deck.elapsed, pulsed()];
            m.write(1, 0x17);
            run(3000);
            result.motorOn = [deck.index, pulsed(), pulsed()];
            const before = deck.elapsed;
            m.write(1, 0x37);
            run(60000);
            result.runOn = deck.elapsed - before;
            return result;
        })()""",
    )
    assert result["up"] == 0x10
    assert result["down"] == 0
    assert result["motorOff"] == [0, False]
    assert result["motorOn"] == [10, True, False]
    assert 32000 <= result["runOn"] < 32010


def test_a_tape_no_program_reads_does_not_count_as_loading(media):
    """Otherwise a game that leaves the motor on would run at warp speed."""
    result = eval_json(
        media,
        """(() => {
            const deck = new Datasette();
            let read = true;
            deck.attach({ attachDatasette() {}, triggerTapeEdge: () => read });
            deck.insert(new TapImage(new Uint32Array(3000).fill(300), 900000));
            deck.play();
            deck.setMotor(true);
            for (let i = 0; i < 1000; i++) deck.clock(300);
            const whileRead = deck.loading;
            read = false;
            for (let i = 0; i < 500; i++) deck.clock(300);
            return [whileRead, deck.loading, deck.running];
        })()""",
    )
    assert result == [True, False, True]


def test_a_tape_starts_from_power_on_ram(media):
    # Rick Dangerous's loader compares RAM with itself across a page, and
    # wipes itself if nothing differs.
    result = eval_json(
        media,
        """(() => {
            const m = new C64Machine({ audioEnabled: false });
            const deck = new Datasette();
            deck.attach(m);
            const flat = () => { m.reset(); return new Set(m.ram.subarray(0x4000, 0x8000)).size === 1; };
            const empty = flat();
            deck.insert(new TapImage(Uint32Array.of(300), 300));
            return [empty, flat()];
        })()""",
    )
    assert result == [True, False]
