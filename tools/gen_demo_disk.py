#!/usr/bin/env python3
"""
Build the 64READY demo disk, web/static/disks/64ready.d64.

LOAD mode keeps it on the shelf, so the site's own programs load the way
C64 owners loaded everything: from a disk, by name. In directory order:
- MENU, a BASIC program that lists the games and loads the one you pick.
  It is the first program, so LOAD"*",8,1 and RUN starts it.
- Every game from web/static/games, behind a BASIC line 10 SYS 2064, so
  LOAD"NAME",8,1 and RUN starts it too.
- Every numbered BASIC sample from web/static/basic, teaching comments and
  all. Direct-mode samples have no line numbers, so they stay off the disk.

The site's own assembler, tokenizer and disk code build it, run in V8 by
py_mini_racer, so the disk holds exactly what the editors would make. Run
it after changing a game or a sample; the tests check the published disk:
    python tools/gen_demo_disk.py
"""

import json
import re
from dataclasses import dataclass
from pathlib import Path

from py_mini_racer import MiniRacer

ROOT = Path(__file__).resolve().parent.parent
JS_DIR = ROOT / "web" / "static" / "js" / "emulator"
GAMES_DIR = ROOT / "web" / "static" / "games"
BASIC_DIR = ROOT / "web" / "static" / "basic"
DEMO_DISK = ROOT / "web" / "static" / "disks" / "64ready.d64"

DISK_NAME = "64READY"
DISK_ID = "64"

# Each module runs in its own function scope and hands back one class.
MODULES = {
    "assembler.js": "Assembler",
    "basic-tokenizer.js": "BASICTokenizer",
    "disk-image.js": "D64Image",
}

# The menu reads one key, 1 to 9.
MAX_GAMES = 9
MENU_STYLE_LIMIT = 34

# Runs in V8 once the modules are loaded. Separators are DEL entries that
# point at the BAM, as on many a real disk: listed, never loaded.
BUILD_SCRIPT = r"""
function buildDemoDisk(spec) {
    const disk = D64Image.blank(spec.diskName, spec.diskId);
    const tokenizer = new BASICTokenizer();

    function basicPrg(source) {
        const result = tokenizer.tokenize(source);
        const errors = result.errors.filter(error => error.type !== 'warning');
        return errors.length ? null : result.bytes;
    }

    function separator(text) {
        const entry = disk.writeFile(text, [0], 'SEQ');
        disk.freeChain(entry.track, entry.sector);
        disk.bytes.set([0x80, 18, 0], entry.slot + 2);
        disk.bytes[entry.slot + 30] = 0;
        disk.bytes[entry.slot + 31] = 0;
    }

    // A game behind 10 SYS <start>, padded out to where the code begins.
    function gamePrg(game) {
        const result = new Assembler().assemble(game.source);
        if (!result.success) {
            throw new Error(`${game.name} does not assemble: ` +
                result.errors.map(e => `${e.lineNum}: ${e.message}`).join('; '));
        }
        const start = result.startAddress;
        const stub = basicPrg(`10 SYS ${start}`);
        const end = start + result.bytes.length;
        if (0x0801 + stub.length - 2 > start) throw new Error(`${game.name} starts inside its SYS line`);
        if (end > 0xD000) throw new Error(`${game.name} runs into the I/O area, where LOAD cannot write`);
        const prg = new Uint8Array(2 + end - 0x0801);
        prg.set(stub, 0);
        prg.set(result.bytes, 2 + start - 0x0801);
        return prg;
    }

    const menu = basicPrg(spec.menu);
    if (!menu) throw new Error('The menu does not tokenize');
    disk.writeFile('MENU', menu, 'PRG');

    separator('---- GAMES -----');
    for (const game of spec.games) disk.writeFile(game.name, gamePrg(game), 'PRG');

    separator('---- BASIC -----');
    const skipped = [];
    for (const sample of spec.basic) {
        const prg = basicPrg(sample.source);
        if (prg) disk.writeFile(sample.name, prg, 'PRG');
        else skipped.push(sample.name);
    }
    return { bytes: Array.from(disk.toBytes()), skipped, blocksFree: disk.blocksFree };
}
"""


@dataclass
class Game:
    name: str
    style: str
    source: str


def module_script(path: Path, export: str) -> str:
    lines = []
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if stripped.startswith(("import ", "export default ")):
            continue
        if stripped.startswith("export "):
            line = line.replace("export ", "", 1)
        lines.append(line)
    body = "\n".join(lines)
    return f"var {export} = (function () {{\n{body}\nreturn {export};\n}})();\n"


def disk_name(title: str) -> str:
    """A title as a 1541 file name: capitals, at most 16 characters, and
    none of the characters DOS commands use."""
    name = re.sub(r'[,:*?"=]', "", title.split(":")[0].upper()).strip()
    return name[:16].rstrip()


def menu_style(style: str) -> str:
    """Format a game's genre label for the 40-column menu."""
    return style.upper()[:MENU_STYLE_LIMIT].rstrip()


def menu_source(games: list[Game]) -> str:
    count = len(games)
    lines = [
        "10 REM 64READY DEMO DISK MENU",
        "20 POKE 53280,0:POKE 53281,0",
        '30 PRINT "{CLR}{DOWN}{WHT}     **** 64READY DEMO DISK ****"',
        f'40 PRINT "{{DOWN}}{{CYN}}  PRESS 1-{count} TO PLAY, WITH A JOYSTICK"',
        '50 PRINT "  IN PORT 2.{DOWN}"',
        f"60 FOR I=1 TO {count}:READ N$(I),S$",
        '70 PRINT "{YEL}  "CHR$(48+I)" {WHT}"N$(I)',
        '80 PRINT "{GRY3}    "S$:NEXT',
        '90 PRINT "{DOWN}{CYN}  THE BASIC PROGRAMS ARE HERE TOO:"',
        '100 PRINT "  LOAD"CHR$(34)"$"CHR$(34)",8 AND LIST TO SEE THEM."',
        f'110 GET K$:IF K$<"1" OR K$>"{count}" THEN 110',
        '120 K=VAL(K$):PRINT "{CLR}{DOWN}{WHT}  LOADING "N$(K)"..."',
        "130 REM A LOAD IN A PROGRAM RUNS WHAT IT LOADED FROM ITS FIRST LINE:",
        "140 REM FOR EACH GAME HERE, THAT IS 10 SYS 2064.",
        "150 ON K GOTO " + ",".join(str(200 + 10 * i) for i in range(count)),
    ]
    lines += [f'{200 + 10 * i} LOAD "{game.name}",8,1' for i, game in enumerate(games)]
    lines += [
        f'{500 + 10 * i} DATA "{game.name}","{menu_style(game.style)}"'
        for i, game in enumerate(games)
    ]
    return "\n".join(lines)


def load_games() -> list[Game]:
    index = json.loads((GAMES_DIR / "index.json").read_text(encoding="utf-8"))
    games = [
        Game(
            disk_name(entry["title"]),
            entry["style"],
            (GAMES_DIR / entry["file"]).read_text(encoding="utf-8"),
        )
        for entry in index["examples"]
    ]
    if len(games) > MAX_GAMES:
        raise ValueError(f"The menu picks games with one key: at most {MAX_GAMES}")
    return games


def load_basic_samples() -> list[dict]:
    index = json.loads((BASIC_DIR / "index.json").read_text(encoding="utf-8"))
    return [
        {
            "name": disk_name(entry["title"]),
            "source": (BASIC_DIR / entry["file"]).read_text(encoding="utf-8"),
        }
        for entry in index["examples"]
    ]


def build_demo_disk() -> tuple[bytes, dict]:
    """The disk image, and a report: the samples left off and blocks free."""
    games = load_games()
    spec = {
        "diskName": DISK_NAME,
        "diskId": DISK_ID,
        "menu": menu_source(games),
        "games": [{"name": game.name, "source": game.source} for game in games],
        "basic": load_basic_samples(),
    }
    ctx = MiniRacer()
    ctx.eval(
        "".join(module_script(JS_DIR / path, name) for path, name in MODULES.items())
    )
    ctx.eval(BUILD_SCRIPT)
    result = json.loads(ctx.eval(f"JSON.stringify(buildDemoDisk({json.dumps(spec)}))"))
    report = {"skipped": result["skipped"], "blocks_free": result["blocksFree"]}
    return bytes(result["bytes"]), report


def main() -> None:
    disk, report = build_demo_disk()
    DEMO_DISK.parent.mkdir(parents=True, exist_ok=True)
    DEMO_DISK.write_bytes(disk)
    print(f"Wrote {DEMO_DISK.relative_to(ROOT)}: {report['blocks_free']} blocks free")
    for name in report["skipped"]:
        print(f"  Left off (no line numbers): {name}")


if __name__ == "__main__":
    main()
