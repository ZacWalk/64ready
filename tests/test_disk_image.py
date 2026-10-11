"""Disk and tape images for the virtual 1541: D64 layout, DOS allocation and
the LOAD"$" listing, T64 and P00 containers, media detection and zip reading."""

import io
import json
import zipfile
from pathlib import Path

import pytest

from tests.test_utils import create_mini_racer_context, eval_json, load_js_modules

ELITE_1942 = Path(r"C:\collection\retro\c64\279_1942_1986_Elite.d64")
COMMANDO = Path(r"C:\collection\retro\c64\Commando.d64")


@pytest.fixture(scope="module")
def images():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["disk-image.js", "archive.js"])
    ctx.eval(
        """
        function filled(length, seed) {
            return Uint8Array.from({ length }, (_, i) => (i * 7 + seed) & 0xFF);
        }
        function sameBytes(a, b) {
            return a.length === b.length && a.every((value, i) => value === b[i]);
        }
        function chainOf(image, entry) {
            const links = [];
            let track = entry.track, sector = entry.sector;
            while (track !== 0) {
                links.push(track + '/' + sector);
                const offset = image.sectorOffset(track, sector);
                [track, sector] = [image.bytes[offset], image.bytes[offset + 1]];
            }
            return links;
        }
        function diskErrorCode(action) {
            try { action(); return null; } catch (error) { return error.code ?? String(error); }
        }
        """
    )
    return ctx


def load_bytes(ctx, name, data):
    ctx.eval(f"var {name} = new Uint8Array({json.dumps(list(data))});")


def test_blank_disk_is_formatted_as_by_a_1541(images):
    disk = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('TEST DISK', '01');
            const bam = disk.sectorOffset(18, 0);
            const dir = disk.sectorOffset(18, 1);
            return {
                free: disk.blocksFree, name: disk.name, id: disk.id,
                files: disk.directory().length, size: disk.toBytes().length,
                bamHeader: Array.from(disk.bytes.slice(bam, bam + 4)),
                track18: Array.from(disk.bytes.slice(bam + 72, bam + 76)),
                padding: Array.from(disk.bytes.slice(bam + 0x99, bam + 0xAB)),
                dirLink: Array.from(disk.bytes.slice(dir, dir + 2)),
            };
        })()""",
    )
    assert disk["free"] == 664
    assert (disk["name"], disk["id"], disk["files"], disk["size"]) == (
        "TEST DISK",
        "01 2A",
        0,
        174848,
    )
    assert disk["bamHeader"] == [18, 1, 0x41, 0]
    # Track 18: 17 free, sectors 0 (BAM) and 1 (directory) in use
    assert disk["track18"] == [17, 0xFC, 0xFF, 0x07]
    assert disk["padding"] == [0xA0] * 9 + [0x30, 0x31, 0xA0, 0x32, 0x41] + [0xA0] * 4
    assert disk["dirLink"] == [0, 0xFF]


def test_files_round_trip_across_many_sectors(images):
    result = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('RT', '01');
            const big = filled(40000, 3);
            const entry = disk.writeFile('BIG', big, 'SEQ');
            const small = disk.writeFile('SMALL', filled(300, 9), 'PRG');
            const reloaded = D64Image.fromBytes(disk.toBytes());
            const chain = chainOf(reloaded, entry);
            return {
                same: sameBytes(reloaded.readFile(reloaded.findFile('BIG')), big),
                sameSmall: sameBytes(reloaded.readFile('SMALL'), filled(300, 9)),
                blocks: entry.blocks, free: reloaded.blocksFree,
                chainLength: chain.length, distinct: new Set(chain).size,
                onDirectoryTrack: chain.filter((link) => link.startsWith('18/')).length,
                firstBlocks: chain.slice(0, 6), smallStart: [small.track, small.sector],
                empty: Array.from(disk.readFile(disk.writeFile('EMPTY', [], 'SEQ'))),
            };
        })()""",
    )
    assert result["same"] and result["sameSmall"]
    assert result["blocks"] == 158 == result["chainLength"] == result["distinct"]
    assert result["free"] == 664 - 158 - 2
    assert result["onDirectoryTrack"] == 0
    # DOS 2.6 steps 10 sectors, and one more back when it wraps past the end
    assert result["firstBlocks"] == ["17/0", "17/10", "17/20", "17/8", "17/18", "17/6"]
    # The next file starts on the track nearest the directory with room,
    # trying below it first: BIG filled track 17
    assert result["smallStart"] == [19, 0]
    # DOS closes an empty file with a single carriage return
    assert result["empty"] == [13]


def test_directory_entries_describe_each_file(images):
    entries = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('ENTRIES', '01');
            disk.writeFile('HELLO', [0x01, 0x08, 1, 2, 3], 'PRG');
            disk.writeFile('notes', filled(600, 1), 'SEQ');
            disk.writeFile('MC', [0x00, 0xC0, 0x60], 'USR');
            return disk.directory().map((e) => ({
                name: Array.from(e.name), text: e.text, type: e.type, closed: e.closed,
                locked: e.locked, blocks: e.blocks, at: [e.track, e.sector], load: e.loadAddress,
            }));
        })()""",
    )
    assert entries == [
        {
            "name": [72, 69, 76, 76, 79],
            "text": "HELLO",
            "type": "PRG",
            "closed": True,
            "locked": False,
            "blocks": 1,
            "at": [17, 0],
            "load": 0x0801,
        },
        {
            "name": [78, 79, 84, 69, 83],
            "text": "NOTES",
            "type": "SEQ",
            "closed": True,
            "locked": False,
            "blocks": 3,
            "at": [17, 1],
            "load": None,
        },
        {
            "name": [77, 67],
            "text": "MC",
            "type": "USR",
            "closed": True,
            "locked": False,
            "blocks": 1,
            "at": [17, 3],
            "load": None,
        },
    ]


def test_names_match_patterns_as_on_a_1541(images):
    matches = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('PATTERNS', '01');
            for (const name of ['HELLO', 'HELP', 'HE']) disk.writeFile(name, [1, 8, 0], 'PRG');
            const find = (pattern) => disk.findFile(pattern)?.text ?? null;
            return Object.fromEntries(['*', 'HE*', 'HEL?', '?ELP', 'HE', 'HE?', 'HELLO*', 'HELL', 'HELLO?']
                .map((pattern) => [pattern, find(pattern)]));
        })()""",
    )
    assert matches == {
        "*": "HELLO",
        "HE*": "HELLO",
        "HEL?": "HELP",
        "?ELP": "HELP",
        "HE": "HE",
        # '?' never matches past the end of a name, and a name must end with the pattern
        "HE?": None,
        "HELLO*": "HELLO",
        "HELL": None,
        "HELLO?": None,
    }


def test_scratch_and_rename(images):
    result = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('SCRATCH', '01');
            for (const name of ['A', 'B', 'C', 'KEEP']) disk.writeFile(name, filled(1000, 1), 'SEQ');
            const locked = disk.findFile('KEEP');
            disk.bytes[locked.slot + 2] |= 0x40;
            const scratched = disk.scratch(['A', 'C', 'K*']);
            const afterScratch = disk.directory().map((e) => e.text);
            const free = disk.blocksFree;
            disk.rename('BEE', 'B');
            return {
                scratched, afterScratch, free,
                afterRename: disk.directory().map((e) => e.text),
                renamedData: sameBytes(disk.readFile('BEE'), filled(1000, 1)),
                exists: diskErrorCode(() => disk.rename('KEEP', 'BEE')),
                missing: diskErrorCode(() => disk.rename('NEW', 'GONE')),
                reused: disk.writeFile('D', [1], 'SEQ').slot === locked.slot - 96,
            };
        })()""",
    )
    # Locked files survive S:
    assert result["scratched"] == 2
    assert result["afterScratch"] == ["B", "KEEP"]
    assert result["free"] == 664 - 8
    assert result["afterRename"] == ["BEE", "KEEP"]
    assert result["renamedData"]
    assert (result["exists"], result["missing"]) == (63, 62)
    # A new file takes the first free directory slot
    assert result["reused"]


def test_disk_full_leaves_the_disk_unchanged(images):
    result = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('FULL', '01');
            const tooBig = diskErrorCode(() => disk.writeFile('BIG', filled(665 * 254, 0), 'PRG'));
            const untouched = sameBytes(disk.toBytes(), D64Image.blank('FULL', '01').toBytes());
            disk.writeFile('ALL', filled(664 * 254, 0), 'PRG');
            const before = disk.toBytes();
            const oneMore = diskErrorCode(() => disk.writeFile('ONE', [1], 'SEQ'));
            const fullDisk = disk.blocksFree;

            const many = D64Image.blank('MANY', '01');
            let written = 0;
            while (diskErrorCode(() => many.writeFile('F' + written, [written & 0xFF], 'SEQ')) === null) written++;
            return {
                tooBig, untouched, oneMore, fullDisk, written,
                unchanged: sameBytes(before, disk.toBytes()),
                dirSectors: many.directorySectors().map(([t, s]) => s),
            };
        })()""",
    )
    assert (result["tooBig"], result["oneMore"]) == (72, 72)
    assert result["untouched"] and result["unchanged"]
    assert result["fullDisk"] == 0
    # 18 directory blocks of 8 entries, linked with the 1541's interleave of 3
    assert result["written"] == 144
    assert result["dirSectors"] == [
        1,
        4,
        7,
        10,
        13,
        16,
        2,
        5,
        8,
        11,
        14,
        17,
        3,
        6,
        9,
        12,
        15,
        18,
    ]


def listing_line(blocks, text):
    assert len(text) == 27
    return [1, 1, blocks & 0xFF, blocks >> 8] + list(text.encode("latin-1")) + [0]


def test_a_zero_byte_in_a_name_does_not_end_its_directory_line(images):
    """$00 is a legal byte in a name, but it ends a line of BASIC."""
    lengths = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank([0x41, 0x00, 0x42], '01');
            disk.writeFile([0x41, 0x00, 0x42], [1, 8], 'PRG');
            disk.writeFile([0x43, 0xA0, 0x80], [1, 8], 'PRG');
            const program = disk.directoryProgram();
            const lengths = [];
            for (let at = 2; program[at];) {
                const end = program.indexOf(0, at + 4);
                lengths.push(end - at - 4);
                at = end + 1;
            }
            return lengths;
        })()""",
    )
    assert lengths[1:3] == [27, 27]
    assert len(lengths) == 4


def test_directory_program_matches_the_1541_layout(images):
    program = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('TEST DISK', '01');
            disk.writeFile('HELLO', [0x01, 0x08, 0, 0], 'PRG');
            disk.writeFile('DATA FILE', filled(12 * 254, 0), 'SEQ');
            // The "NAME",8,1 trick: the rest of the name follows a shifted space
            disk.writeFile([0x47, 0x41, 0x4D, 0x45, 0xA0, 0x2C, 0x38, 0x2C, 0x31], filled(120 * 254, 0), 'PRG');
            const temp = disk.writeFile('TEMP', [1], 'USR');
            disk.bytes[temp.slot + 2] &= 0x7F;
            const locked = disk.writeFile('LOCKED', [1, 8], 'PRG');
            disk.bytes[locked.slot + 2] |= 0x40;
            return {
                all: Array.from(disk.directoryProgram()),
                hOnly: Array.from(disk.directoryProgram('H*')),
                seqOnly: Array.from(disk.directoryProgram('*=S')),
                free: disk.blocksFree,
            };
        })()""",
    )
    header = [0x01, 0x04, 0x01, 0x01, 0x00, 0x00, 0x12, 0x22]
    header += list(b"TEST DISK       ") + [0x22, 0x20] + list(b"01 2A") + [0x00]
    footer = [1, 1, program["free"] & 0xFF, program["free"] >> 8]
    footer += list(b"BLOCKS FREE.") + [0x20] * 13 + [0, 0, 0]
    hello = listing_line(1, '   "HELLO"            PRG  ')
    data = listing_line(12, '  "DATA FILE"        SEQ   ')
    game = listing_line(120, ' "GAME",8,1         PRG    ')
    temp = listing_line(1, '   "TEMP"            *USR  ')
    locked = listing_line(1, '   "LOCKED"           PRG< ')
    assert program["free"] == 664 - 1 - 12 - 120 - 1 - 1
    assert program["all"] == header + hello + data + game + temp + locked + footer
    assert program["hOnly"] == header + hello + footer
    assert program["seqOnly"] == header + data + footer
    # Every record is 32 bytes; the first carries the $0401 load address
    assert len(program["all"]) == 32 * 7


def test_40_track_and_error_byte_images(images):
    result = eval_json(
        images,
        """(() => {
            const base = D64Image.blank('FORTY', '40');
            base.writeFile('FILE', filled(500, 5), 'SEQ');
            const withErrors = new Uint8Array(175531);
            withErrors.set(base.toBytes());
            const forty = new Uint8Array(196608);
            forty.set(base.toBytes());
            const image = D64Image.fromBytes(forty);
            // Chain the file's last block on into track 36, which DOS 2.6 never allocates
            const entry = image.findFile('FILE');
            const offset = image.sectorOffset(17, 10);
            image.bytes.set([36, 0], offset);
            image.bytes.set([0, 3, 0xAA, 0xBB], image.sectorOffset(36, 0));
            return {
                errors: D64Image.fromBytes(withErrors).readFile('FILE').length,
                tracks: image.tracks, free: image.blocksFree,
                tail: Array.from(image.readFile(entry).slice(-3)),
                badSize: String(diskErrorCode(() => D64Image.fromBytes(new Uint8Array(1000)))),
            };
        })()""",
    )
    assert result["errors"] == 500
    assert (result["tracks"], result["free"]) == (40, 662)
    assert result["tail"][-2:] == [0xAA, 0xBB]
    assert "Not a D64" in result["badSize"]


def t64_image():
    """Two files; the first has the $C3C6 end address many T64 tools wrote."""
    header = bytearray(64)
    header[0:20] = b"C64S tape image file"
    header[0x20:0x22] = (0x0101).to_bytes(2, "little")
    header[0x22:0x24] = (2).to_bytes(2, "little")
    header[0x24:0x26] = (2).to_bytes(2, "little")
    header[0x28:0x40] = b"MY TAPE".ljust(24)
    first_data = bytes(range(10, 30))
    second_data = bytes(range(100, 108))
    entries = bytearray(64)
    for index, (start, end, offset, name) in enumerate(
        [(0x0801, 0xC3C6, 128, b"FIRST"), (0xC000, 0xC008, 128 + 20, b"SECOND")]
    ):
        at = 32 * index
        entries[at] = 1
        entries[at + 1] = 0x82
        entries[at + 2 : at + 4] = start.to_bytes(2, "little")
        entries[at + 4 : at + 6] = end.to_bytes(2, "little")
        entries[at + 8 : at + 12] = offset.to_bytes(4, "little")
        entries[at + 16 : at + 32] = name.ljust(16)
    return bytes(header + entries + first_data + second_data)


def test_t64_lengths_come_from_the_data_not_the_end_address(images):
    load_bytes(images, "tapeBytes", t64_image())
    tape = eval_json(
        images,
        """(() => {
            const tape = T64Image.fromBytes(tapeBytes);
            const listing = Array.from(tape.directoryProgram());
            return {
                name: tape.name, writable: tape.writable,
                files: tape.directory().map((e) => [e.text, e.type, e.blocks, e.loadAddress]),
                first: Array.from(tape.readFile('FIRST')),
                second: Array.from(tape.readFile(tape.findFile('S*'))),
                header: listing.slice(6, 32), footerFree: listing.slice(-30, -28),
                write: diskErrorCode(() => tape.writeFile('X', [1], 'PRG')),
            };
        })()""",
    )
    assert tape["name"] == "MY TAPE"
    assert tape["files"] == [["FIRST", "PRG", 1, 0x0801], ["SECOND", "PRG", 1, 0xC000]]
    assert tape["first"] == [0x01, 0x08] + list(range(10, 30))
    assert tape["second"] == [0x00, 0xC0] + list(range(100, 108))
    assert tape["header"] == [0x12, 0x22] + list(b"MY TAPE         ") + [
        0x22,
        0x20,
    ] + list(b"T64  ") + [0]
    assert tape["footerFree"] == [0, 0]
    assert (tape["writable"], tape["write"]) == (False, 26)


def test_images_copy_buffer_like_input(images):
    load_bytes(images, "tapeCopy", t64_image())
    result = eval_json(
        images,
        """(() => {
            // Like a Node Buffer: a view into a shared pool whose slice() does not copy
            class PooledBytes extends Uint8Array {
                slice(start, end) { return this.subarray(start, end); }
            }
            const pooled = (bytes) => {
                const view = new PooledBytes(new ArrayBuffer(bytes.length + 64), 64, bytes.length);
                view.set(bytes);
                return view;
            };
            const tape = T64Image.fromBytes(pooled(tapeCopy));
            const source = pooled(D64Image.blank('ORIGINAL', '01').toBytes());
            const disk = D64Image.fromBytes(source);
            source.fill(0);
            return { files: tape.directory().map((e) => e.text), disk: disk.name };
        })()""",
    )
    assert result == {"files": ["FIRST", "SECOND"], "disk": "ORIGINAL"}


def test_p00_and_media_detection(images):
    p00 = (
        b"C64File\x00"
        + b"HELLO".ljust(16, b"\x00")
        + b"\x00\x00"
        + bytes([0x01, 0x08, 0xAA])
    )
    load_bytes(images, "p00Bytes", p00)
    load_bytes(images, "t64Bytes", t64_image())
    result = eval_json(
        images,
        """(() => {
            const parsed = parseP00(p00Bytes);
            const d64 = D64Image.blank('X', '01').toBytes();
            return {
                name: parsed.name, prg: Array.from(parsed.prg),
                kinds: [
                    detectMedia('game.p00', p00Bytes),
                    detectMedia('renamed.bin', p00Bytes),
                    detectMedia('tape.t64', t64Bytes),
                    detectMedia('disk.D64', d64),
                    detectMedia('noextension', d64),
                    detectMedia('archive.zip', [0x50, 0x4B, 0x03, 0x04, 0]),
                    detectMedia('cart.bin', Array.from('C64 CARTRIDGE   ', (c) => c.charCodeAt(0))),
                    detectMedia('PROGRAM.PRG', [0x01, 0x08, 0x00]),
                    detectMedia('game.p01', [0, 0, 0]),
                    detectMedia('notes.txt', [0x41, 0x42]),
                    detectMedia('empty.prg', []),
                    detectMedia('tape.tap', Array.from('C64-TAPE-RAW', (c) => c.charCodeAt(0))),
                ],
            };
        })()""",
    )
    assert (result["name"], result["prg"]) == ("HELLO", [0x01, 0x08, 0xAA])
    assert result["kinds"] == [
        "p00",
        "p00",
        "t64",
        "d64",
        "d64",
        "zip",
        "crt",
        "prg",
        "p00",
        None,
        None,
        "tap",
    ]


def test_disks_cut_short_or_with_extra_tracks_still_open(images):
    result = eval_json(
        images,
        """(() => {
            const disk = D64Image.blank('X', '01');
            disk.writeFile('GAME', [0x01, 0x08, 0xAA], 'PRG');
            const bytes = disk.toBytes();
            const long = new Uint8Array(205312);
            long.set(bytes);
            const short = D64Image.fromBytes(bytes.slice(0, 152064));
            const refused = size => {
                try { D64Image.fromBytes(new Uint8Array(size)); return false; } catch { return true; }
            };
            return {
                names: [short, D64Image.fromBytes(long)].map(i => i.directory().map(e => e.text)),
                saved: short.toBytes().length,
                lastSector: D64Image.fromBytes(long).sectorOffset(42, 16),
                refused: [refused(152000), refused(256 * 300)],
            };
        })()""",
    )
    assert result == {
        "names": [["GAME"], ["GAME"]],
        "saved": 174848,
        "lastSector": 205312 - 256,
        "refused": [True, True],
    }


def zip_bytes(entries, compression=zipfile.ZIP_STORED):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", compression=compression) as archive:
        for name, data in entries:
            archive.writestr(name, data)
    return buffer.getvalue()


def unzip_result(ctx, data, options="{}"):
    load_bytes(ctx, "zipBytes", data)
    ctx.eval(
        f"""
        var unzipped = null, unzipError = null;
        unzip(zipBytes, {options}).then(
            (files) => {{ unzipped = files.map((f) => [f.name, f.error ? f.error.message : Array.from(f.bytes)]); }},
            (error) => {{ unzipError = String(error.message); }});
        """
    )
    return eval_json(ctx, "({ files: unzipped, error: unzipError })")


def test_unzip_reads_stored_entries_and_skips_folders(images):
    disk = bytes(range(256)) * 3
    archive = zip_bytes(
        [
            ("games/", b""),
            ("games/disk.d64", disk),
            ("readme.txt", b"hello"),
            ("__MACOSX/._disk", b"x"),
        ]
    )
    result = unzip_result(images, archive)
    assert result["error"] is None
    assert result["files"] == [
        ["games/disk.d64", list(disk)],
        ["readme.txt", list(b"hello")],
    ]


def test_unzip_refuses_bombs_corruption_and_unknown_methods(images):
    archive = zip_bytes([("a.prg", b"\x01\x08" * 100), ("b.prg", b"\x01\x08" * 100)])
    limit = unzip_result(images, archive, "{ maxTotalBytes: 300 }")
    entries = unzip_result(images, archive, "{ maxEntries: 1 }")
    corrupt = bytearray(archive)
    corrupt[corrupt.index(b"a.prg") + 5] ^= 0xFF
    crc = unzip_result(images, bytes(corrupt))
    bzip = bytearray(zip_bytes([("x.prg", b"data")]))
    for header in (b"PK\x03\x04", b"PK\x01\x02"):
        at = bzip.index(header)
        offset = 8 if header == b"PK\x03\x04" else 10
        bzip[at + offset : at + offset + 2] = (12).to_bytes(2, "little")
    method = unzip_result(images, bytes(bzip))
    deflated = unzip_result(
        images, zip_bytes([("x.prg", b"ab" * 50)], zipfile.ZIP_DEFLATED)
    )
    assert "more than" in limit["error"]
    assert "2 entries" in entries["error"]
    assert crc["error"] is None
    assert "CRC" in crc["files"][0][1]
    assert crc["files"][1] == ["b.prg", [0x01, 0x08] * 100]
    assert "method 12" in method["error"]
    # py_mini_racer has no DecompressionStream; a browser inflates these
    assert "DecompressionStream" in deflated["error"]
    assert "Not a zip" in unzip_result(images, b"PK" + bytes(40))["error"]


@pytest.mark.skipif(not ELITE_1942.exists(), reason="1942 disk image not available")
def test_parses_the_1942_disk(images):
    load_bytes(images, "eliteBytes", ELITE_1942.read_bytes())
    disk = eval_json(
        images,
        """(() => {
            const disk = D64Image.fromBytes(eliteBytes);
            const first = disk.directory()[0];
            return {
                name: disk.name, id: disk.id, free: disk.blocksFree,
                first: [first.text, first.type, first.blocks, first.loadAddress],
                size: disk.readFile(first).length,
                listed: disk.directory().length,
            };
        })()""",
    )
    assert (disk["name"], disk["id"]) == ("1986 ELITE", "-279-")
    assert disk["first"] == ["1942 +8DFH  [N0]", "PRG", 138, 0x0801]
    assert 137 * 254 < disk["size"] <= 138 * 254
    assert disk["free"] == 507
    # DEL separator lines are listed too, as a 1541 lists them
    assert disk["listed"] == 10


@pytest.mark.skipif(not COMMANDO.exists(), reason="Commando disk image not available")
def test_parses_the_commando_disk(images):
    load_bytes(images, "commandoBytes", COMMANDO.read_bytes())
    first = eval_json(
        images,
        """(() => {
            const disk = D64Image.fromBytes(commandoBytes);
            const entry = disk.findFile('*', { type: 'PRG' });
            return [disk.directory()[0].type, entry.text, entry.blocks, entry.loadAddress];
        })()""",
    )
    assert first == ["DEL", "COMMANDO+5HI/REM", 120, 0x0801]
