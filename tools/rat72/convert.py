"""Algorithmic C64 level & graphics converter for Rat72.

Extracts stages, hardware pixel art, sprites, bosses, and font glyphs from the
JavaScript web game (zacwalk/web/static/game/) and converts them to C64-native
8x8 character-grid-aligned levels with a cohesive circuit-board, cable, and
guarded retro-computer shrine theme.

Usage:
    python tools/rat72/convert.py [outdir] [--previews]
"""

from __future__ import annotations

import argparse
import base64
import json
import math
import os
import struct
import subprocess
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_ZACWALK = HERE.parent.parent.parent / "zacwalk"

# 64ready emulator's 16-colour C64 palette (matches vic-ii.js).
C64_RGB: list[tuple[int, int, int]] = [
    (0x00, 0x00, 0x00),  # 0  BLACK
    (0xFF, 0xFF, 0xFF),  # 1  WHITE
    (0x68, 0x37, 0x2B),  # 2  RED
    (0x70, 0xA4, 0xB2),  # 3  CYAN
    (0x6F, 0x3D, 0x86),  # 4  PURPLE
    (0x58, 0x8D, 0x43),  # 5  GREEN
    (0x35, 0x28, 0x79),  # 6  BLUE
    (0xB8, 0xC7, 0x6F),  # 7  YELLOW
    (0x6F, 0x4F, 0x25),  # 8  ORANGE
    (0x43, 0x39, 0x00),  # 9  BROWN
    (0x9A, 0x67, 0x59),  # 10 LRED
    (0x44, 0x44, 0x44),  # 11 DGREY
    (0x6C, 0x6C, 0x6C),  # 12 GREY
    (0x9A, 0xD2, 0x84),  # 13 LGREEN
    (0x6C, 0x5E, 0xB5),  # 14 LBLUE
    (0x95, 0x95, 0x95),  # 15 LGREY
]

BLACK, WHITE, RED, CYAN, PURPLE, GREEN, BLUE, YELLOW = range(8)
ORANGE, BROWN, LRED, DGREY, GREY, LGREEN, LBLUE, LGREY = range(8, 16)

# Harmonised silver/gunmetal C64 stage palettes:
#   sky ($D021) is pure black; dark ($D022 = DGREY) & mid ($D023 = LGREY/GREY)
#   frame every retro computer in authentic brushed silver/steel so computer cases
#   never pick up purple/blue/brown tint, while each stage keeps its own distinct
#   glowing circuit-board accent (Color RAM) and enemy colour theme.
LOOKS = [
    # Stage 0: MOS 6502 (Apple II, C64) — brushed silver + glowing C64 cyan circuits
    dict(
        sky=BLACK,
        dark=DGREY,
        mid=LGREY,
        light=CYAN,
        flesh=ORANGE,
        armour=LBLUE,
        eye=RED,
    ),
    # Stage 1: Zilog Z80 (ZX Spectrum, Amstrad CPC) — dark gunmetal + phosphor green circuits
    dict(
        sky=BLACK,
        dark=DGREY,
        mid=GREY,
        light=GREEN,
        flesh=RED,
        armour=LBLUE,
        eye=YELLOW,
    ),
    # Stage 2: Intel 8088 (IBM PC 5150, Tandy 1000) — brushed silver + golden copper circuits
    dict(
        sky=BLACK,
        dark=DGREY,
        mid=LGREY,
        light=YELLOW,
        flesh=GREEN,
        armour=LBLUE,
        eye=RED,
    ),
    # Stage 3: Motorola 68000 (Amiga 500, Macintosh) — dark titanium + cyan circuits
    dict(
        sky=BLACK,
        dark=DGREY,
        mid=GREY,
        light=CYAN,
        flesh=LBLUE,
        armour=LGREY,
        eye=RED,
    ),
    # Stage 4: Intel 80286 (IBM PC AT, 286 Clone) — chrome silver fortress + bright white circuits
    dict(
        sky=BLACK,
        dark=DGREY,
        mid=LGREY,
        light=WHITE,
        flesh=ORANGE,
        armour=LBLUE,
        eye=RED,
    ),
]

HW_STAGE = {
    "cpu_6502": 0,
    "apple2": 0,
    "c64": 0,
    "cpu_z80": 1,
    "spectrum": 1,
    "amstrad": 1,
    "cpu_8088": 2,
    "ibm": 2,
    "tandy1000": 2,
    "cpu_68000": 3,
    "amiga500": 3,
    "macintosh": 3,
    "cpu_80286": 4,
    "ibmat": 4,
    "clone286": 4,
}

COMPUTERS = {
    "apple2",
    "c64",
    "spectrum",
    "amstrad",
    "ibm",
    "tandy1000",
    "amiga500",
    "macintosh",
    "ibmat",
    "clone286",
}

# Floor and ceiling run styles (4 bits each in stageN_runs).
F_FLAT = 0
F_SLOPE_U = 1
F_SLOPE_D = 2
F_EDGE_L = 3
F_EDGE_R = 4
F_PILLAR = 5
F_DOME = 6
F_DECK = 7
F_SHRINE_L = 8
F_SHRINE_R = 9
F_PLINTH = 10
F_CABLE_BG = 11

C_FLAT = 0
C_SLOPE_D = 1
C_SLOPE_U = 2
C_EDGE_L = 3
C_EDGE_R = 4
C_PILLAR = 5
C_GANTRY = 6
C_CABLE = 7

SPRITE_BASE = 0x2800
PROP_POOL = 0xC0
BOSS_FIRST = 0x82
PLAY_ROWS = 21

KIND_IDS = {
    "swarm": 0,
    "darters": 1,
    "spores": 2,
    "snake": 3,
    "robots": 4,
    "turrets": 5,
    "cruiser": 6,
    "carrier": 7,
    "rear": 8,
}

# ---------------------------------------------------------------------------
# Node bridge: pull authoritative raw data from zacwalk's art.js / stage.js / hardware.js
# ---------------------------------------------------------------------------

EXPORT_JS = r"""
import { pathToFileURL } from 'node:url';
const gameDir = process.argv[2];
const art = await import(pathToFileURL(gameDir + '/art.js'));
const stg = await import(pathToFileURL(gameDir + '/stage.js'));
const hwMod = await import(pathToFileURL(gameDir + '/hardware.js'));

const bmJson = (bm) => ({ w: bm.w, h: bm.h, px: Buffer.from(bm.px).toString('base64') });
const ST0 = stg.STAGES.find((s) => s.seed === 2026);
const cast = art.enemySet(ST0.seed, ST0.look);
const endo = art.endoskeleton();
const b0 = art.boss(ST0.seed, ST0.look, 'i8088');

const FONT = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$'()*+,-./:<>?[]";
const fontBold = {};
const fontSmall = {};
for (const ch of FONT) {
  const b = new art.Bitmap(8, 8);
  art.drawGlyph(b, ch, 1, 0, art.WHITE, true);
  fontBold[ch] = bmJson(b);
  const s = new art.Bitmap(5, 7);
  art.drawGlyph(s, ch, 0, 0, art.WHITE, false);
  fontSmall[ch] = bmJson(s);
}

const hwOut = {};
for (const id of hwMod.HW_IDS) {
  const h = hwMod.hardware(id);
  hwOut[id] = { w: h.w, h: h.h, px: Buffer.from(h.px).toString('base64'), profile: h.profile };
}

const stagesOut = [0, 1, 2, 3, 4].map((i) => {
  const st = stg.stage(i);
  const info = stg.STAGES[i];
  const boss = art.boss(info.seed, info.look, info.kind);
  return {
    index: i,
    name: info.name,
    cpuSprite: info.cpuSprite,
    introTitle: info.introTitle,
    introLines: info.introLines,
    bossName: info.boss,
    bossKind: info.kind,
    asm: info.asm ?? [],
    length: st.length,
    level: {
      cols: st.level.cols,
      ground: Array.from(st.level.ground),
      ceil: Array.from(st.level.ceil),
      domes: st.level.domes,
      tanks: st.level.tanks,
      props: st.level.props,
    },
    waves: st.waves.map((w) => ({
      at: w.at, kind: w.kind, y: w.y, count: w.count,
      ledges: (w.ledges ?? []).map((l) => ({ side: l.side, x0: l.x0, x1: l.x1, h: l.h })),
    })),
    boss: {
      body: boss.body.map(bmJson),
      coreAt: boss.coreAt,
      coreSize: { w: boss.core[0].w, h: boss.core[0].h },
      guns: boss.guns,
    },
  };
});

const out = {
  palette: art.PALETTE,
  artIdx: {
    CLEAR: art.CLEAR, BLACK: art.BLACK, WHITE: art.WHITE, RED: art.RED,
    CYAN: art.CYAN, PURPLE: art.PURPLE, GREEN: art.GREEN, BLUE: art.BLUE,
    YELLOW: art.YELLOW, AMBER: art.AMBER, BROWN: art.BROWN, PINK: art.PINK,
    DGREY: art.DGREY, GREY: art.GREY, LGREEN: art.LGREEN, LBLUE: art.LBLUE,
    LGREY: art.LGREY, DBLUE: art.DBLUE, NAVY: art.NAVY, NIGHT: art.NIGHT,
    BEIGE: art.BEIGE, TAN: art.TAN, KHAKI: art.KHAKI, DBROWN: art.DBROWN,
  },
  hwPalette: hwMod.HW_PALETTE,
  propKinds: art.PROP_KINDS,
  hardware: hwOut,
  fontBold,
  fontSmall,
  ship: bmJson(art.ship()),
  pods: art.podFrames().map(bmJson),
  cast: {
    drifter: cast.drifter.map(bmJson),
    darter: bmJson(cast.darter[0]),
    spore: cast.spore.map(bmJson),
    head: bmJson(cast.head[0]),
    segment: bmJson(cast.segment[0]),
    carrier: cast.carrier.map(bmJson),
    turret: bmJson(cast.turret[0]),
    cruiser: bmJson(cast.cruiser[0]),
  },
  robotFrames: [[0, 0], [0, 2], [0, 4], [0, 6], [2, 6]].map(([a, p]) => bmJson(endo.frames[a][p].bitmap)),
  robotMuzzle: endo.frames[0][6].muzzle,
  skull: bmJson(endo.skull),
  capsules: [['S', art.YELLOW], ['W', art.LGREEN], ['B', art.LBLUE], ['*', art.PINK]].map(([l, c]) => ({
    letter: l, bm: bmJson(art.capsule(c, l)),
  })),
  bossEye: b0.core.map(bmJson),
  stages: stagesOut,
};
process.stdout.write(JSON.stringify(out));
"""


def fetch_web_data(zacwalk_dir: Path) -> dict:
    game_dir = zacwalk_dir / "web" / "static" / "game"
    proc = subprocess.run(
        ["node", "--input-type=module", "-", str(game_dir)],
        input=EXPORT_JS,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"Failed to export web game data:\n{proc.stderr}")
    return json.loads(proc.stdout)


# ---------------------------------------------------------------------------
# Color distance & bitmap helpers
# ---------------------------------------------------------------------------


def rgb_dist(c1: tuple[int, int, int], c2: tuple[int, int, int]) -> int:
    dr = c1[0] - c2[0]
    dg = c1[1] - c2[1]
    db = c1[2] - c2[2]
    return 2 * dr * dr + 4 * dg * dg + 3 * db * db


def c64_dist(a: int, b: int) -> int:
    return rgb_dist(C64_RGB[a], C64_RGB[b])


def rgb_sat(c: tuple[int, int, int]) -> int:
    return max(c) - min(c)


def nearest_c64(c: int, choices: list[int]) -> int:
    best = 0
    bd = c64_dist(c, choices[0])
    for i in range(1, len(choices)):
        d = c64_dist(c, choices[i])
        if d < bd:
            bd = d
            best = i
    return best


def nearest_c64_rgb(col: tuple[int, int, int], choices: list[int] | None = None) -> int:
    if choices is None:
        choices = list(range(16))
    best = 0
    bd = rgb_dist(col, C64_RGB[choices[0]])
    for i in range(1, len(choices)):
        d = rgb_dist(col, C64_RGB[choices[i]])
        if d < bd:
            bd = d
            best = i
    return best


def c64_pixel_dist(p: tuple[int, int, int], c64_idx: int, *, kind: str = "") -> float:
    """Perceptual RGB distance tuned for crisp, clash-free C64 retro-computer conversion:
    keeps beige plastic cases a SINGLE consistent tone across every cell (no white/yellow
    checkerboard), locks phosphor CRTs to vibrant GREEN/CYAN/BLUE, and keeps dark cases crisp.
    """
    r, g, b = p
    d = float(rgb_dist(p, C64_RGB[c64_idx]))
    sat = max(r, g, b) - min(r, g, b)
    lum = 0.3 * r + 0.59 * g + 0.11 * b

    is_beige = r >= g - 4 and g >= b + 10 and sat < 85 and lum >= 115

    if sat < 24:
        # Neutral grey/charcoal/white
        if c64_idx in (RED, GREEN, PURPLE, BLUE):
            d += 30000
        if c64_idx == YELLOW and lum < 195:
            d += 24000
        if c64_idx == CYAN and lum < 170:
            d += 14000
    elif g > r + 10 and g > b + 10:
        # Green phosphor CRT / Amstrad green keys — lock firmly to GREEN!
        if c64_idx in (GREEN, LGREEN):
            d *= 0.20
        elif c64_idx in (RED, PURPLE, BLUE, YELLOW, BROWN, ORANGE, WHITE):
            d += 48000
    elif b > r + 16 and b > g + 8:
        # Blue C64 / Amiga Workbench CRT screens
        if c64_idx in (BLUE, LBLUE, CYAN):
            d *= 0.26
        elif c64_idx in (RED, GREEN, YELLOW, BROWN, ORANGE):
            d += 42000
    elif r > g + 30 and r > b + 30:
        # Red LEDs / Spectrum rainbow / joystick fire button
        if c64_idx in (RED, LRED):
            d *= 0.22
        elif c64_idx in (GREEN, BLUE, CYAN):
            d += 38000
    elif is_beige:
        # Classic 1980s beige/cream/ivory computer plastic:
        # With brushed-silver stage palettes (DGREY + LGREY/GREY), bright ivory/cream
        # casing reads crisply as WHITE/LGREY or consistent warm YELLOW (no patchwork!).
        if c64_idx in (GREEN, BLUE, PURPLE):
            d += 36000
        if kind in ("ibmat", "clone286", "c64", "macintosh", "amiga500"):
            if lum >= 150:
                if c64_idx == WHITE:
                    d *= 0.30
                elif c64_idx in (YELLOW, CYAN):
                    d += 20000
            elif lum >= 115 and c64_idx in (LGREY, GREY):
                d *= 0.45
        else:
            # Apple II, IBM PC 5150, Tandy 1000: crisp warm cream + silver-grey bevels!
            if lum >= 148:
                if c64_idx == YELLOW:
                    d *= 0.40
                elif c64_idx == WHITE:
                    d += 14000
            elif lum >= 115 and c64_idx in (LGREY, GREY):
                d *= 0.55
    return d


class Bm:
    __slots__ = ("w", "h", "px")

    def __init__(self, w: int, h: int, px: bytes | bytearray | None = None) -> None:
        self.w = w
        self.h = h
        self.px = bytearray(px) if px is not None else bytearray(w * h)

    @classmethod
    def from_json(cls, obj: dict) -> Bm:
        return cls(obj["w"], obj["h"], base64.b64decode(obj["px"]))

    def get(self, x: int, y: int) -> int:
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.px[y * self.w + x]
        return 0

    def set(self, x: int, y: int, c: int) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y * self.w + x] = c


def bm_fat(bm: Bm, art_black: int) -> Bm:
    b = Bm((bm.w + 1) // 2, bm.h)
    for y in range(bm.h):
        for x in range(b.w):
            a = bm.get(2 * x, y)
            c = bm.get(2 * x + 1, y)
            b.set(x, y, a if a > art_black else c if c > art_black else (a or c))
    return b


def bm_crop(bm: Bm, art_clear: int, art_black: int, drop_black: bool = True) -> Bm:
    x0, y0, x1, y1 = bm.w, bm.h, -1, -1
    for y in range(bm.h):
        for x in range(bm.w):
            c = bm.get(x, y)
            if c == art_clear or (drop_black and c == art_black):
                continue
            if x < x0:
                x0 = x
            if y < y0:
                y0 = y
            if x > x1:
                x1 = x
            if y > y1:
                y1 = y
    b = Bm(x1 - x0 + 1, y1 - y0 + 1)
    for y in range(b.h):
        for x in range(b.w):
            b.set(x, y, bm.get(x + x0, y + y0))
    return b


def bm_fit(bm: Bm, w: int, h: int) -> Bm:
    W = min(w, bm.w)
    H = min(h, bm.h)
    b = Bm(W, H)
    for y in range(H):
        sy = (y * bm.h) // H
        for x in range(W):
            b.set(x, y, bm.get((x * bm.w) // W, sy))
    return b


def bm_mirror(bm: Bm) -> Bm:
    b = Bm(bm.w, bm.h)
    for y in range(bm.h):
        for x in range(bm.w):
            b.set(x, y, bm.get(bm.w - 1 - x, y))
    return b


# ---------------------------------------------------------------------------
# Sprites ($2800 onwards, identical runtime sprite set)
# ---------------------------------------------------------------------------


def build_sprites(web: dict, web2c64: dict[int, int]) -> list[dict]:
    A = web["artIdx"]
    sprites: list[dict] = []

    def add_sprite(name: str, grid: list[list[int]], mc: bool, own: int) -> int:
        buf = bytearray(64)
        for y in range(21):
            for bx in range(3):
                v = 0
                step = 4 if mc else 8
                for k in range(step):
                    x = bx * step + k
                    p = grid[y][x] if y < len(grid) and x < len(grid[y]) else 0
                    v = ((v << 2) | p) if mc else ((v << 1) | (1 if p else 0))
                buf[y * 3 + bx] = v
        sprites.append(
            {"name": name, "bytes": bytes(buf), "mc": mc, "own": own, "grid": grid}
        )
        return len(sprites) - 1

    def empty_grid(w: int) -> list[list[int]]:
        return [[0] * w for _ in range(21)]

    def mc_grid(
        bm: Bm,
        own: int,
        ox: int | None = None,
        oy: int | None = None,
        dark: int = DGREY,
        light: int = WHITE,
    ) -> list[list[int]]:
        g = empty_grid(12)
        x0 = (12 - bm.w) // 2 if ox is None else ox
        y0 = (21 - bm.h) // 2 if oy is None else oy
        choices = [dark, own, light]
        for y in range(bm.h):
            for x in range(bm.w):
                c = bm.get(x, y)
                if c == A["CLEAR"] or c == A["BLACK"]:
                    continue
                gx, gy = x + x0, y + y0
                if 0 <= gx < 12 and 0 <= gy < 21:
                    g[gy][gx] = 1 + nearest_c64(web2c64[c], choices)
        return g

    def hi_grid(
        bm: Bm, ox: int | None = None, oy: int | None = None, keep_black: bool = False
    ) -> list[list[int]]:
        g = empty_grid(24)
        x0 = (24 - bm.w) // 2 if ox is None else ox
        y0 = (21 - bm.h) // 2 if oy is None else oy
        for y in range(bm.h):
            for x in range(bm.w):
                c = bm.get(x, y)
                if c == A["CLEAR"] or (not keep_black and c == A["BLACK"]):
                    continue
                gx, gy = x + x0, y + y0
                if 0 <= gx < 24 and 0 <= gy < 21:
                    g[gy][gx] = 1
        return g

    # Ship + nose charge frames
    ship_fat = bm_fat(Bm.from_json(web["ship"]), A["BLACK"])
    left = Bm(12, 12)
    right = Bm(4, 12)
    for y in range(12):
        for x in range(12):
            left.set(x, y, ship_fat.get(x, y))
        for x in range(4):
            right.set(x, y, ship_fat.get(12 + x, y))
    add_sprite("ship_l", mc_grid(left, LGREY, ox=0, oy=4), True, LGREY)
    nose = mc_grid(right, LGREY, ox=0, oy=4)
    add_sprite("ship_r", nose, True, LGREY)
    for r in (2, 3, 4):
        g = [row[:] for row in nose]
        for y in range(-r, r + 1):
            for x in range(-r, r + 1):
                d = math.hypot(x * 2, y)
                if d > r + 0.3:
                    continue
                gx, gy = 4 + x, 11 + y
                if 0 <= gx < 12 and 0 <= gy < 21:
                    g[gy][gx] = 3 if d < r - 1.5 else 2
        add_sprite(f"ship_c{r}", g, True, LBLUE)

    for i, pf in enumerate(web["pods"]):
        add_sprite(
            f"pod{i}", mc_grid(bm_fat(Bm.from_json(pf), A["BLACK"]), LBLUE), True, LBLUE
        )

    def cast_sprite(
        name: str, obj: dict, own: int, w: int = 12, h: int = 21, flip: bool = False
    ) -> None:
        b = bm_crop(bm_fat(Bm.from_json(obj), A["BLACK"]), A["CLEAR"], A["BLACK"])
        b = bm_fit(b, w, h)
        if flip:
            b = bm_mirror(b)
        add_sprite(name, mc_grid(b, own), True, own)

    cast = web["cast"]
    for i, f in enumerate(cast["drifter"]):
        cast_sprite(f"drifter{i}", f, RED)
    cast_sprite("darter", cast["darter"], LBLUE)
    cast_sprite("rear", cast["darter"], LBLUE, flip=True)
    for i, f in enumerate(cast["spore"]):
        cast_sprite(f"spore{i}", f, RED)
    cast_sprite("head", cast["head"], RED)
    cast_sprite("segment", cast["segment"], RED)
    for i, f in enumerate(cast["carrier"]):
        cast_sprite(f"carrier{i}", f, LGREY)

    # Turret in 5 aim directions
    ball = bm_crop(
        bm_fat(Bm.from_json(cast["turret"]), A["BLACK"]), A["CLEAR"], A["BLACK"]
    )
    for k in range(5):
        a = 0.15 + (k * (math.pi - 0.3)) / 4
        g = mc_grid(ball, LBLUE, ox=6 - ball.w // 2, oy=10 - ball.h // 2)
        for i in range(4, 11):
            gx = round(6 + (math.cos(a) * i) / 2)
            gy = round(10 + math.sin(a) * i)
            if 0 <= gx < 12 and 0 <= gy < 21:
                g[gy][gx] = 3 if i == 10 else 2
        add_sprite(f"turret{k}", g, True, LBLUE)

    # Cruiser (3 sprites wide)
    cb = bm_fit(
        bm_crop(
            bm_fat(Bm.from_json(cast["cruiser"]), A["BLACK"]), A["CLEAR"], A["BLACK"]
        ),
        36,
        21,
    )
    for s in range(3):
        part = Bm(12, cb.h)
        off = (36 - cb.w) // 2
        for y in range(cb.h):
            for x in range(12):
                part.set(x, y, cb.get(s * 12 + x - off, y))
        add_sprite(f"cruiser{s}", mc_grid(part, LBLUE, ox=0), True, LBLUE)

    # Robots (endoskeletons, hi-res, Y-expanded)
    def robot_grid(bm: Bm, flip: bool) -> list[list[int]]:
        half = Bm(bm.w, (bm.h + 1) // 2)
        for y in range(half.h):
            for x in range(bm.w):
                a = bm.get(x, 2 * y)
                c = bm.get(x, 2 * y + 1)
                half.set(
                    x, y, a if a > A["BLACK"] else c if c > A["BLACK"] else A["CLEAR"]
                )
        b = bm_mirror(half) if flip else half
        return hi_grid(b, ox=(24 - b.w) // 2, oy=21 - b.h)

    r_bms = [Bm.from_json(f) for f in web["robotFrames"]]
    for flip in (False, True):
        for i, rbm in enumerate(r_bms):
            add_sprite(
                f"robot{'R' if flip else 'L'}{i}", robot_grid(rbm, flip), False, LGREY
            )

    add_sprite("skull", hi_grid(Bm.from_json(web["skull"])), False, LGREY)

    cap_cols = {"S": YELLOW, "W": LGREEN, "B": LBLUE, "*": LRED}
    for cap in web["capsules"]:
        letter = cap["letter"]
        add_sprite(
            f"cap{'X' if letter == '*' else letter}",
            hi_grid(Bm.from_json(cap["bm"])),
            False,
            cap_cols[letter],
        )

    # Explosions (5 frames)
    for f in range(5):
        g = empty_grid(12)
        R = [2.5, 4.5, 6.0, 7.5, 8.5][f]
        seed = 77 + f * 13
        for y in range(21):
            for x in range(12):
                seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
                rv = seed / 0x7FFFFFFF
                d = math.hypot((x - 5.5) * 2, y - 10) + rv * 1.6
                if d > R:
                    continue
                t = d / R
                if f <= 1:
                    v = 3 if t < 0.5 else 2
                elif f == 2:
                    v = 3 if t < 0.35 else 2 if t < 0.75 else 1
                elif f == 3:
                    v = 0 if t < 0.45 else 2 if t < 0.8 else 1
                else:
                    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
                    v = 0 if t < 0.6 else (1 if (seed / 0x7FFFFFFF) < 0.5 else 0)
                g[y][x] = v
        add_sprite(f"boom{f}", g, True, YELLOW)

    # Beam (4 heights, X-expanded)
    for h in (4, 8, 12, 16):
        g = empty_grid(12)
        top = 10 - h // 2
        c0 = h // 2 - 1
        c1 = c0 + max(2, h // 4)
        for y in range(h):
            edge = y == 0 or y == h - 1
            core = c0 <= y < c1
            val = 3 if core else 1 if edge else 2
            for x in range(12):
                g[top + y][x] = val
        add_sprite(f"beam{h}", g, True, LBLUE)

    # Boss eye (3 frames)
    for i, ef in enumerate(web["bossEye"]):
        eb = bm_crop(
            bm_fat(Bm.from_json(ef), A["BLACK"]),
            A["CLEAR"],
            A["BLACK"],
            drop_black=False,
        )
        add_sprite(f"eye{i}", mc_grid(eb, YELLOW), True, YELLOW)

    assert len(sprites) <= 80, f"Too many sprites: {len(sprites)}"
    return sprites


# ---------------------------------------------------------------------------
# Charset ($2000-$27FF): font, HUD, big text, bullets, shots, stars,
# AND the new 64-tile C64 circuit-board, cable & retro-PC shrine tileset ($80-$BF)
# ---------------------------------------------------------------------------

SCREEN_CODE_EXTRA = {
    " ": 0x20,
    "!": 0x21,
    "#": 0x23,
    "$": 0x24,
    "'": 0x27,
    "(": 0x28,
    ")": 0x29,
    "*": 0x2A,
    "+": 0x2B,
    ",": 0x2C,
    "-": 0x2D,
    ".": 0x2E,
    "/": 0x2F,
    ":": 0x3A,
    "<": 0x3C,
    ">": 0x3E,
    "?": 0x3F,
    "[": 0x1B,
    "]": 0x1D,
}


def screen_code(ch: str) -> int:
    if "A" <= ch <= "Z":
        return ord(ch) - 64
    if "0" <= ch <= "9":
        return ord(ch)
    if ch in SCREEN_CODE_EXTRA:
        return SCREEN_CODE_EXTRA[ch]
    raise ValueError(f"No C64 screen code for {ch!r}")


def parse_mc_tile(art_rows: list[str]) -> list[list[int]]:
    """Parse 8 rows of 4 chars using '.123' (0=black, 1=dark, 2=mid, 3=light)."""
    mp = {".": 0, "0": 0, "1": 1, "2": 2, "3": 3}
    assert len(art_rows) == 8
    out = []
    for row in art_rows:
        s = row.replace(" ", "")
        assert len(s) == 4, f"Bad MC row {row!r}"
        out.append([mp[ch] for ch in s])
    return out


def flip_v(t: list[list[int]]) -> list[list[int]]:
    return list(reversed(t))


def flip_h(t: list[list[int]]) -> list[list[int]]:
    return [list(reversed(r)) for r in t]


def build_charset(
    web: dict,
) -> tuple[bytearray, dict[str, int], dict[int, tuple[int, int]]]:
    charset = bytearray(2048)
    char_name: dict[str, int] = {}
    solid: dict[int, tuple[int, int]] = {}

    def set_mc(code: int, rows: list[list[int]], name: str | None = None) -> None:
        for y in range(8):
            v = 0
            for x in range(4):
                v = (v << 2) | (rows[y][x] & 3)
            charset[code * 8 + y] = v
        if name:
            char_name[name] = code

    def set_hi(code: int, rows: list[list[int]], name: str | None = None) -> None:
        for y in range(8):
            v = 0
            for x in range(8):
                bit = rows[y][x] if y < len(rows) and x < len(rows[y]) else 0
                v = (v << 1) | (1 if bit else 0)
            charset[code * 8 + y] = v
        if name:
            char_name[name] = code

    # 1. Bold 5x7 font at C64 screen codes
    for ch, obj in web["fontBold"].items():
        bm = Bm.from_json(obj)
        rows = [[1 if bm.get(x, y) else 0 for x in range(8)] for y in range(8)]
        set_hi(screen_code(ch), rows)

    # 2. HUD icons
    set_hi(0x1E, [[0] * 8] * 7 + [[1] * 8], "HUD_LINE")
    set_hi(
        0x1F,
        [
            [0] * 8,
            [0, 1, 1, 1, 0, 0, 0, 0],
            [1, 1, 1, 1, 1, 1, 1, 0],
            [1, 1, 1, 1, 1, 1, 1, 0],
            [0] * 8,
            [0] * 8,
            [0] * 8,
            [0] * 8,
        ],
        "LIFE",
    )
    set_hi(0x22, [[0] * 8] + [[1, 1, 1, 1, 1, 1, 0, 0]] * 6 + [[0] * 8], "GAUGE")

    # 3. Big text quarter blocks ($40-$4F)
    for q in range(16):
        rows = [
            [(q >> ((0 if y < 4 else 2) + (0 if x < 4 else 1))) & 1 for x in range(8)]
            for y in range(8)
        ]
        set_hi(0x40 + q, rows)

    # 4. Enemy bullets ($50-$5E)
    orb = [[0, 1, 1, 0], [1, 1, 1, 1], [1, 1, 1, 1], [0, 1, 1, 0]]
    for sy in range(3):
        for sx in range(5):
            rows = [[0] * 8 for _ in range(8)]
            for y in range(4):
                for x in range(4):
                    if not orb[y][x]:
                        continue
                    px = 2 * sx + x if sx < 3 else (6 + x if sx == 3 else x - 2)
                    if 0 <= px < 8:
                        rows[2 * sy + y][px] = 1
            set_hi(0x50 + sy * 5 + sx, rows)

    # 5. Ship shots ($60-$63)
    for sy in range(4):
        rows = [[0] * 8 for _ in range(8)]
        for x in range(1, 8):
            rows[2 * sy][x] = 1
            rows[2 * sy + 1][x] = 1
        set_hi(0x60 + sy, rows)

    # 6. Boss HP bar ($64-$6C)
    for k in range(9):
        rows = [[0] * 8 for _ in range(8)]
        for x in range(8):
            rows[0][x] = 1
            rows[7][x] = 1
            if x < k:
                for y in range(2, 6):
                    rows[y][x] = 1
        set_hi(0x64 + k, rows)

    # 7. Hazard stripes ($6D-$6E)
    for k in range(2):
        rows = [
            [1 if (x + 8 * k - y + 16) % 16 < 8 else 0 for x in range(8)]
            for y in range(8)
        ]
        set_hi(0x6D + k, rows)

    # 8. Title logo bevel block ($6F)
    set_mc(
        0x6F,
        parse_mc_tile(["3333", "3222", "3222", "3222", "3222", "3221", "3211", "3111"]),
        "LOGO",
    )

    # 9. Screen-space single-pixel stars ($70-$7F)
    for phase in range(16):
        rows = [[0] * 8 for _ in range(8)]
        rows[2 if phase < 8 else 6][phase & 7] = 1
        set_hi(0x70 + phase, rows)

    # 10. THE 64-TILE C64 CIRCUIT-BOARD, CABLE & RETRO-PC SHRINE TILESET ($80-$BF)
    # Inspired by Katakis/Armalyte & our cyber-shrine key art:
    # - Smooth solid dark (1) & mid (2) structural planes (NO static dot noise!)
    # - Crisp 1px top highlight bevels & clean straight/45-degree PCB traces (3)
    # - Embedded black-epoxy DIP IC microchips with silver pins
    # - Trapezoidal beveled retro-PC altar plinth with central glowing power core
    # - Non-solid dark background tiles ($B0-$BF) strictly roles 0/1/2 (zero clash!)
    code = 0x80

    def add_tile(
        name: str, art_rows: list[str], sol: tuple[int, int] | None = (0, 7)
    ) -> int:
        nonlocal code
        c = code
        set_mc(c, parse_mc_tile(art_rows), name)
        if sol is not None:
            solid[c] = sol
        code += 1
        return c

    # -- $80-$81: Arena & main floor/ceiling deck plates (kept safe for boss arena!) --
    add_tile(
        "SURF_F",
        [
            "3332",  # sleek 1px specular deck rim
            "2222",  # clean lit top armor lip
            "1111",  # smooth dark-blue beveled face
            "1111",
            "....",  # bold horizontal hull seam
            "2221",  # lower sub-deck trim
            "1111",
            "1111",
        ],
    )
    add_tile(
        "CSURF_F",
        [
            "1111",
            "1111",
            "1112",
            "....",
            "1111",
            "1111",
            "2222",
            "2332",  # sleek underside rim
        ],
    )

    # -- $82-$8F: Smooth 45-degree beveled slopes, bulkhead corners & walls (14 tiles) --
    add_tile(
        "SLOPE_FU",  # floor rising left-to-right (crisp sunlit 45-deg bevel!)
        [
            "...3",
            "..32",
            "..21",
            ".321",
            ".211",
            "3211",
            "2111",
            "1111",
        ],
        (3, 7),
    )
    add_tile(
        "SLOPE_FD",  # floor dropping left-to-right (clean shaded 45-deg bevel!)
        [
            "2...",
            "21..",
            "11..",
            "112.",
            "111.",
            "1112",
            "1111",
            "1111",
        ],
        (3, 7),
    )
    add_tile(
        "CORNER_FL",  # floor outer left bulkhead corner
        [
            ".333",
            "3222",
            "2111",
            "2111",
            "2...",
            "2221",
            "2111",
            "2111",
        ],
    )
    add_tile(
        "CORNER_FR",  # floor outer right bulkhead corner
        [
            "332.",
            "221.",
            "111.",
            "111.",
            "...1",
            "111.",
            "111.",
            "111.",
        ],
    )
    add_tile(
        "WALL_FL",  # smooth lit left bulkhead edge
        [
            "2111",
            "2111",
            "3211",
            "2111",
            "2...",
            "2111",
            "2111",
            "2111",
        ],
    )
    add_tile(
        "WALL_FR",  # smooth shaded right bulkhead edge
        [
            "111.",
            "111.",
            "111.",
            "111.",
            "..1.",
            "111.",
            "111.",
            "111.",
        ],
    )
    add_tile(
        "SLOPE_CD",  # ceiling descending left-to-right
        [
            "1111",
            "1111",
            "1112",
            "111.",
            "112.",
            "11..",
            "21..",
            "2...",
        ],
        (0, 4),
    )
    add_tile(
        "SLOPE_CU",  # ceiling ascending left-to-right
        [
            "1111",
            "2111",
            "3211",
            ".211",
            ".321",
            "..21",
            "..32",
            "...3",
        ],
        (0, 4),
    )
    add_tile(
        "CORNER_CL",
        [
            "2111",
            "2111",
            "2221",
            "2...",
            "2111",
            "2111",
            "3222",
            ".233",
        ],
    )
    add_tile(
        "CORNER_CR",
        [
            "111.",
            "111.",
            "111.",
            "...1",
            "111.",
            "111.",
            "221.",
            "221.",
        ],
    )
    add_tile(
        "WALL_CL",
        [
            "2111",
            "2111",
            "2111",
            "2...",
            "2111",
            "3211",
            "2111",
            "2111",
        ],
    )
    add_tile(
        "WALL_CR",
        [
            "111.",
            "111.",
            "111.",
            "..1.",
            "111.",
            "111.",
            "111.",
            "111.",
        ],
    )
    add_tile(
        "INNER_FL",  # sleek beveled transition under an up-slope
        [
            "2111",
            "1111",
            "1111",
            "1111",
            "....",
            "2221",
            "1111",
            "1111",
        ],
    )
    add_tile(
        "INNER_FR",  # sleek beveled transition under a down-slope
        [
            "1111",
            "1111",
            "1111",
            "1111",
            "....",
            "1222",
            "1111",
            "1111",
        ],
    )

    # -- $90-$9D: Clean Motherboard / Circuit-Board Interior (14 tiles) --
    # Calm solid dark planes with crisp continuous horizontal/45-deg traces & embedded ICs!
    add_tile(
        "PCB_DARK",  # calm smooth dark PCB substrate (essential visual breathing room!)
        [
            "1111",
            "1111",
            "1111",
            "1111",
            "1111",
            "1111",
            "1111",
            "....",  # clean horizontal board seam
        ],
    )
    add_tile(
        "PCB_TRACE_H",  # clean dual horizontal circuit bus + glowing solder via
        [
            "1111",
            "1111",
            "2232",  # crisp continuous bus trace + via
            "1111",
            "1111",
            "2222",  # second parallel trace
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_TRACE_V",  # crisp vertical motherboard trace + via
        [
            "1211",
            "1211",
            "1311",
            "1211",
            "1211",
            "1211",
            "1211",
            "1211",
        ],
    )
    add_tile(
        "PCB_TRACE_45U",  # iconic 45-degree PCB bend going up-right
        [
            "1112",
            "1121",
            "1211",
            "2311",
            "1111",
            "2222",
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_TRACE_45D",  # iconic 45-degree PCB bend going down-right
        [
            "1111",
            "2211",
            "1121",
            "1132",
            "1112",
            "1111",
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_CHIP_L",  # left half of bold black-epoxy DIP IC microchip with gleaming pins
        [
            "1313",  # crisp top IC pins
            "....",  # solid black epoxy chip body
            ".111",
            "2...",  # Pin-1 notch
            ".111",
            "....",
            "1313",  # bottom IC pins
            "1111",
        ],
    )
    add_tile(
        "PCB_CHIP_R",  # right half of embedded DIP IC microchip
        [
            "1313",
            "....",
            "121.",  # chip marking highlight
            "....",
            "111.",
            "....",
            "1313",
            "1111",
        ],
    )
    add_tile(
        "PCB_BUS_H",  # sleek horizontal power conduit / ribbon bus
        [
            "....",
            "2222",
            "1221",
            "1111",
            "....",
            "1221",
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_VENT",  # clean recessed horizontal heatsink louver
        [
            "1111",
            "1..1",
            "1221",
            "1..1",
            "1221",
            "1..1",
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_PLATE",  # smooth beveled armor plate with single corner rivet
        [
            "222.",
            "231.",
            "211.",
            "211.",
            "211.",
            "111.",
            "111.",
            "....",
        ],
    )
    add_tile(
        "PCB_PORT",  # recessed glowing LED bus status port (like key art!)
        [
            "1111",
            "1..1",
            "1331",  # crisp glowing LED bar
            "1..1",
            "1331",
            "1..1",
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_CAP",  # clean vertical heatsink / capacitor module
        [
            "1111",
            "12.2",
            "12.2",
            "12.2",
            "11.1",
            "11.1",
            "1111",
            "....",
        ],
    )
    add_tile(
        "PCB_DEEP",  # quiet deep shadow base (clean dark fade, not messy confetti)
        [
            "1111",
            "1111",
            "....",
            "1111",
            "1111",
            "1..1",
            "....",
            "....",
        ],
    )
    add_tile(
        "PCB_DECK_C",  # shrine guard patrol deck: sleek wired circuit-board deck
        [
            "3323",  # bright conductive top edge
            "2222",
            "1111",
            "....",
            "2232",  # glowing circuit bus running into the shrine!
            "1111",
            "1111",
            "....",
        ],
    )

    # -- $9E-$A5: Smooth Hardware Domes & Shaded Conduit Pillars (8 tiles) --
    add_tile(
        "DOME_L",
        [
            "....",
            "..32",
            ".321",
            "3211",
            "2111",
            "2222",
            "2111",
            "1111",
        ],
        (2, 7),
    )
    add_tile(
        "DOME_M",
        [
            "3322",
            "2221",
            "2111",
            "1331",  # crisp beacon bar
            "1111",
            "2222",
            "1111",
            "1111",
        ],
        (0, 7),
    )
    add_tile(
        "DOME_R",
        [
            "....",
            "21..",
            "111.",
            "111.",
            "111.",
            "221.",
            "111.",
            "111.",
        ],
        (2, 7),
    )
    add_tile(
        "PILLAR_L",  # smooth cylindrical power conduit (left half)
        [
            ".122",
            ".232",
            ".122",
            ".121",
            ".122",
            ".232",
            ".122",
            ".121",
        ],
    )
    add_tile(
        "PILLAR_R",  # smooth cylindrical power conduit (right half)
        [
            "211.",
            "221.",
            "211.",
            "111.",
            "211.",
            "221.",
            "211.",
            "111.",
        ],
    )
    add_tile(
        "PILLAR_1",
        [
            ".221",
            "2321",
            ".221",
            ".121",
            ".221",
            "2321",
            ".221",
            ".121",
        ],
    )
    add_tile(
        "PILLAR_CAP_F",
        [
            ".332",
            "2221",
            "1111",
            ".121",
            ".232",
            ".121",
            ".121",
            ".121",
        ],
        (0, 7),
    )
    add_tile(
        "PILLAR_CAP_C",
        [
            ".121",
            ".121",
            ".121",
            ".232",
            ".121",
            "1111",
            "2221",
            ".232",
        ],
        (0, 7),
    )

    # -- $A6-$AF: Ground-Level Retro-PC Shrine Pad, Floor Cable Jacks & Ceiling Gantry (10 tiles) --
    # All embedded cleanly into the solid floor & ceiling (no lines crossing the flight lane!).
    add_tile(
        "PLINTH_L",  # flush left edge of the ground-level retro-PC shrine pad with cable port
        [
            "3333",  # flush top pad surface
            "2222",
            "1231",  # cable jack LED
            "1111",
            "2222",  # heavy power bus feeding in from left
            "1111",
            "1221",
            "1111",
        ],
    )
    add_tile(
        "PLINTH_M",  # machined ground-level shrine dock directly under the retro PC
        [
            "3333",
            "2222",
            "1..1",  # recessed cooling vent
            "1231",  # power indicator
            "2222",
            "1111",
            "1221",
            "1111",
        ],
    )
    add_tile(
        "PLINTH_R",  # flush right edge of the ground-level retro-PC shrine pad with cable port
        [
            "3333",
            "2222",
            "1321",
            "1111",
            "2222",
            "1111",
            "1221",
            "1111",
        ],
    )
    add_tile(
        "PLINTH_PORT",  # central shrine pad glowing vertical LED power core
        [
            "3333",
            "2..2",
            "2332",
            "2..2",
            "2332",
            "2..2",
            "2332",
            "2222",
        ],
    )
    add_tile(
        "CABLE_F_L",  # braided power cable woven into the floor deck feeding right into the PC!
        [
            "3323",  # flat walkable deck top
            "2222",
            "1232",  # glowing circuit trace entering shrine
            "1122",
            "2212",  # thick braided power cable bundle
            "1221",
            "2112",
            "....",
        ],
    )
    add_tile(
        "CABLE_F_R",  # braided power cable woven into the floor deck feeding left into the PC!
        [
            "3233",
            "2222",
            "2321",  # glowing circuit trace entering shrine
            "2211",
            "2122",  # thick braided power cable bundle
            "1221",
            "2112",
            "....",
        ],
    )
    add_tile(
        "CABLE_BUS_L",  # subsurface glowing circuit bus & braided conduit angling right
        [
            "1122",
            "1231",
            "2311",
            "1111",
            "2121",
            "1212",
            "1111",
            "....",
        ],
    )
    add_tile(
        "CABLE_BUS_R",  # subsurface glowing circuit bus & braided conduit angling left
        [
            "2211",
            "1321",
            "1132",
            "1111",
            "1212",
            "2121",
            "1111",
            "....",
        ],
    )
    add_tile(
        "GANTRY_L",  # beveled solid overhead shrine canopy edge
        [
            "1111",
            "1111",
            "2222",
            "....",
            "1221",
            "2222",
            "2321",
            "1111",
        ],
    )
    add_tile(
        "GANTRY_M",  # centered solid overhead shrine canopy emitter with LED bars
        [
            "1111",
            "2..2",
            "2332",
            "2..2",
            "2332",
            "2222",
            "1221",
            "2332",
        ],
    )

    # -- $B0-$BF: NON-SOLID DARK BACKGROUND CABLES, ARCHES & CIRCUIT BACKPLANE (16 tiles) --
    # Strictly roles 0/1/2 (NEVER role 3!) so they sit cleanly behind sprites/shots/PCs
    # and have ZERO Color RAM clash inside retro-PC bands!
    add_tile(
        "BG_CABLE_V",  # thick braided hanging power cable (ribbed diagonal weave!)
        [
            ".12.",
            ".21.",
            ".11.",
            ".21.",
            ".12.",
            ".11.",
            ".12.",
            ".21.",
        ],
        None,
    )
    add_tile(
        "BG_CABLE_V2",  # twin braided vertical power conduits hugging the shrine flanks
        [
            "12.1",
            "21.2",
            "11.1",
            "12.1",
            "21.2",
            "11.1",
            "12.1",
            "21.2",
        ],
        None,
    )
    add_tile(
        "BG_CABLE_DR",  # thick curved braided cable sweeping down-right from ceiling gantry
        [
            "12..",
            "21..",
            ".12.",
            ".21.",
            ".12.",
            "..21",
            "..12",
            "..21",
        ],
        None,
    )
    add_tile(
        "BG_CABLE_DL",  # thick curved braided cable sweeping down-left from ceiling gantry
        [
            "..21",
            "..12",
            ".21.",
            ".12.",
            ".21.",
            "12..",
            "21..",
            "12..",
        ],
        None,
    )
    add_tile(
        "BG_CABLE_UR",  # lower floor-to-altar braided cable sweeping up-right into plinth!
        [
            "..21",
            "..12",
            ".21.",
            ".12.",
            "21..",
            "12..",
            "21..",
            "121.",
        ],
        None,
    )
    add_tile(
        "BG_CABLE_UL",  # lower floor-to-altar braided cable sweeping up-left into plinth!
        [
            "12..",
            "21..",
            ".12.",
            ".21.",
            "..12",
            "..21",
            "..12",
            ".121",
        ],
        None,
    )
    add_tile(
        "BG_CABLE_H",  # subtle dark horizontal overhead cable sag
        [
            "....",
            "....",
            "1212",
            "2121",
            "1111",
            "....",
            "....",
            "....",
        ],
        None,
    )
    add_tile(
        "BG_STRUT_L",  # dark beveled ceiling gantry diagonal shoulder (\)
        [
            "221.",
            ".211",
            ".121",
            "..21",
            "..11",
            "...1",
            "....",
            "....",
        ],
        None,
    )
    add_tile(
        "BG_STRUT_R",  # dark beveled ceiling gantry diagonal shoulder (/)
        [
            ".122",
            "112.",
            "121.",
            "12..",
            "11..",
            "1...",
            "....",
            "....",
        ],
        None,
    )
    add_tile(
        "BG_PILLAR_BG",  # recessed sanctuary side frame with vertical IC pins (key art!)
        [
            "12..",
            "1..1",
            "12..",
            "1..1",
            "12..",
            "1..1",
            "12..",
            "11..",
        ],
        None,
    )
    add_tile(
        "BG_ARCH_L",  # upper-left corner of recessed sanctuary PCB backwall
        [
            "....",
            "1222",
            "1111",
            "12..",
            "1..1",
            "12..",
            "1..1",
            "12..",
        ],
        None,
    )
    add_tile(
        "BG_ARCH_M",  # top rim of recessed sanctuary PCB backwall with subtle trace
        [
            "....",
            "2222",
            "1111",
            "..1.",
            "..1.",
            ".12.",
            ".1..",
            ".1..",
        ],
        None,
    )
    add_tile(
        "BG_ARCH_R",  # upper-right corner of recessed sanctuary PCB backwall
        [
            "....",
            "2221",
            "1111",
            "..21",
            "1..1",
            "..21",
            "1..1",
            "..21",
        ],
        None,
    )
    add_tile(
        "BG_PCB_1",  # quiet dark vertical PCB trace on black sanctuary backwall
        [
            ".1..",
            ".1..",
            ".12.",
            "..1.",
            "..1.",
            "..1.",
            "..1.",
            "..1.",
        ],
        None,
    )
    add_tile(
        "BG_PCB_2",  # quiet dark angled PCB trace on sanctuary backwall
        [
            "..1.",
            "..1.",
            ".1..",
            ".1..",
            ".21.",
            "..1.",
            "..1.",
            "..1.",
        ],
        None,
    )
    add_tile(
        "BG_NODE",  # cable clamp / ceiling drop socket
        [
            ".11.",
            "1221",
            "1221",
            ".11.",
            "....",
            "....",
            "....",
            "....",
        ],
        None,
    )

    assert code == 0xC0, f"Expected exactly 64 terrain tiles ($80-$BF), got ${code:02X}"
    return charset, char_name, solid


# ---------------------------------------------------------------------------
# Sub-cell aligned, attribute-clash-minimising retro hardware converter
# ---------------------------------------------------------------------------


def hw_extract_rgb(hw: dict, palette: list, max_h: int = 48) -> tuple[
    int,
    int,
    list[list[tuple[int, int, int] | None]],
    int,
    list[list[tuple[int, int, int] | None]],
]:
    """Extract both full hi-res (w x h) and fat-pixel (ceil(w/2) x h) RGB grids,
    dropping only the most redundant interior scanlines if taller than max_h."""
    w, h = hw["w"], hw["h"]
    px = base64.b64decode(hw["px"])
    src_rows = list(range(h))
    if h > max_h:
        sigs = [px[y * w : (y + 1) * w] for y in range(h)]
        while len(src_rows) > max_h:
            best_i = 2
            best_diff = 10**9
            for i in range(2, len(src_rows) - 2):
                a = sigs[src_rows[i]]
                b = sigs[src_rows[i - 1]]
                diff = sum(1 for x in range(w) if a[x] != b[x])
                if diff < best_diff:
                    best_diff = diff
                    best_i = i
            src_rows.pop(best_i)
    th = len(src_rows)
    hi_grid: list[list[tuple[int, int, int] | None]] = [[None] * w for _ in range(th)]
    fw = (w + 1) // 2
    fat_grid: list[list[tuple[int, int, int] | None]] = [[None] * fw for _ in range(th)]
    for y, sy in enumerate(src_rows):
        row_off = sy * w
        for x in range(w):
            ci = px[row_off + x]
            if ci:
                hi_grid[y][x] = tuple(palette[ci])
        for fx in range(fw):
            a = px[row_off + fx * 2]
            b = px[row_off + fx * 2 + 1] if fx * 2 + 1 < w else 0
            if not a and not b:
                continue
            if a and not b:
                fat_grid[y][fx] = tuple(palette[a])
            elif not a and b:
                fat_grid[y][fx] = tuple(palette[b])
            else:
                ca = palette[a]
                cb = palette[b]
                sa = rgb_sat(ca)
                sb = rgb_sat(cb)
                if sa > sb + 35:
                    fat_grid[y][fx] = tuple(ca)
                elif sb > sa + 35:
                    fat_grid[y][fx] = tuple(cb)
                else:
                    fat_grid[y][fx] = (
                        (ca[0] + cb[0]) >> 1,
                        (ca[1] + cb[1]) >> 1,
                        (ca[2] + cb[2]) >> 1,
                    )
    return w, th, hi_grid, fw, fat_grid


# 2x2 ordered Bayer matrix (period 2x2 repeats identically on every 4x8 C64 MC cell!).
BAYER_2X2 = ((0, 2), (3, 1))
# C64 per-colour luminance (0..255) for checking dither-pair smoothness.
C64_LUM = [0.3 * r + 0.59 * g + 0.11 * b for (r, g, b) in C64_RGB]
# Safe hi-res Color RAM accents (excludes BLUE/CYAN/YELLOW so rat72_text.asm backdrop
# pass-through checks never treat a solid retro-PC hi-res cell as backdrop text!).
HIRES_SAFE_CR = (WHITE, GREEN, RED, PURPLE)


# Curated C64 pixel-art colour-mixing table: only pairs that visually fuse cleanly on a
# real C64 display (low luminance jump and compatible hue; NEVER mixing BLACK or jarring
# high-contrast pairs like RED+LGREY or PURPLE+LGREY).
# Each entry maps frozenset({c1, c2}) -> (allow_25_75, extra_penalty).
C64_MIX_PAIRS: dict[frozenset[int], tuple[bool, float]] = {
    frozenset((LGREY, YELLOW)): (
        True,
        0.0,
    ),  # classic 1980s vintage beige / putty (dL=15)
    frozenset((LGREY, WHITE)): (
        True,
        80.0,
    ),  # brushed platinum / ivory highlight (dL=55)
    frozenset((YELLOW, WHITE)): (False, 120.0),  # warm sunlit cream highlight (dL=40)
    frozenset((LGREY, CYAN)): (True, 60.0),  # pale ice-blue CRT glass sheen (dL=25)
    frozenset((DGREY, GREEN)): (True, 80.0),  # deep dark-phosphor CRT green (dL=48)
    frozenset((GREEN, LGREY)): (
        False,
        280.0,
    ),  # glowing mint phosphor highlight (dL=67)
    frozenset((DGREY, BLUE)): (True, 60.0),  # deep shadowed C64/Amiga CRT blue (dL=16)
    frozenset((DGREY, RED)): (
        False,
        140.0,
    ),  # warm dark brown/woodgrain/breadbin (dL=3)
    frozenset((DGREY, PURPLE)): (False, 120.0),  # deep ceramic plum for 8088 (dL=19)
    frozenset((DGREY, LGREY)): (
        False,
        720.0,
    ),  # true mid-grey #8e8e8e for curved metal (dL=115)
}


def _mix_rgb(
    c1: tuple[int, int, int], c2: tuple[int, int, int], t: float
) -> tuple[float, float, float]:
    return (
        c1[0] * (1.0 - t) + c2[0] * t,
        c1[1] * (1.0 - t) + c2[1] * t,
        c1[2] * (1.0 - t) + c2[2] * t,
    )


def _dither_rgb_dist(
    p: tuple[int, int, int],
    mix_c: tuple[float, float, float],
    c1_idx: int,
    c2_idx: int,
    kind: str,
) -> float:
    """Perceptual RGB distance between source pixel `p` and a C64 pure/mixed colour pair,
    protecting phosphor CRTs, rainbow stripes, and warm-beige vs neutral-grey hue fidelity.
    """
    r, g, b = p
    dr = r - mix_c[0]
    dg = g - mix_c[1]
    db = b - mix_c[2]
    d = 2.0 * dr * dr + 4.0 * dg * dg + 3.0 * db * db
    sat = max(r, g, b) - min(r, g, b)
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    pair = (c1_idx, c2_idx)

    if sat < 24:
        # Neutral grey/charcoal/white: avoid mixing in strongly chromatic colours.
        if any(c in (RED, GREEN, PURPLE, BLUE) for c in pair):
            d += 24000.0
        if YELLOW in pair and lum < 195:
            d += 20000.0
        if CYAN in pair and lum < 165:
            d += 14000.0
    elif g > r + 10 and g > b + 10:
        # Green phosphor CRT / Amstrad green keys: lock tightly to GREEN/LGREEN!
        if GREEN in pair or LGREEN in pair:
            d *= 0.25
        else:
            d += 45000.0
    elif b > r + 16 and b > g + 8:
        # Blue C64 / Amiga CRT screens
        if BLUE in pair or LBLUE in pair or CYAN in pair:
            d *= 0.30
        else:
            d += 40000.0
    elif r > g + 55 and g < 115 and r > b + 55:
        # True red LEDs / Spectrum rainbow red / Atari joystick button
        if RED in pair or LRED in pair:
            d *= 0.25
        else:
            d += 38000.0
    elif r > g + 15 and g >= 115 and b < g - 35:
        # Metallic gold / amber (8088 & 80286 ceramic CPU gold lids, Spectrum yellow/orange)
        if YELLOW in pair:
            d *= 0.35
        else:
            d += 36000.0
    elif r >= g - 4 and g >= b + 10 and sat < 85 and lum >= 110:
        # Vintage 1980s beige/cream/ivory plastic:
        # Never mix in green/blue/purple; steer sleek off-white machines (Amiga 500, IBM AT,
        # 286 Clone, C64) cleanly toward sculpted silver-ivory (WHITE+LGREY / LGREY), while
        # classic warm-putty machines (Apple II, IBM 5150, Tandy, Macintosh, peripherals)
        # get silky vintage beige (YELLOW + LGREY)!
        if any(c in (GREEN, BLUE, PURPLE) for c in pair):
            d += 36000.0
        if kind in ("ibmat", "clone286", "c64", "amiga500"):
            if YELLOW in pair:
                d += 28000.0
            if CYAN in pair:
                d += 16000.0
        else:
            # Apple II, IBM PC 5150, Tandy 1000, Macintosh, peripherals: warm putty!
            if WHITE in pair and lum < 225:
                d += 11000.0
            if CYAN in pair:
                d += 16000.0
    return d


def convert_hardware(
    kind: str,
    hw: dict,
    hw_palette: list,
    *,
    max_chars: int = 22,
    bottom_align: bool = True,
    max_h: int = 48,
) -> dict:
    """Convert a hi-res hardware sprite into C64 pixel art using:
    1. Sub-cell alignment search to snap CRT bezels & keyboards onto 8x8 cell edges,
    2. Edge-preserving ordered 2x2 C64 colour-mixing dithering (smooth plastic & CRT
       shading via luminance-compatible in-cell colour pairs, zero zebra striping),
    3. Per-cell hi-res (8x8 1bpp) vs multicolour (4x8 2bpp) selection where fine 1px
       keyboards or glowing CRT text benefit from double horizontal resolution."""
    hw_w, h, hi_grid, fw, grid = hw_extract_rgb(hw, hw_palette, max_h=max_h)
    cols = (fw + 3) // 4
    rows = (h + 7) // 8
    stage_idx = HW_STAGE.get(kind)
    stage_look = LOOKS[stage_idx] if stage_idx is not None else None

    # Apply the same targeted CRT phosphor & dark-case readability enhancements to BOTH
    # the fat-pixel grid and the full hi-res grid so MC and Hi-Res share one source.
    def enhance_grid(
        g: list[list[tuple[int, int, int] | None]], gw: int, scale_x: int
    ) -> None:
        if kind == "spectrum":
            for y in range(h):
                for x in range(gw):
                    p = g[y][x]
                    if p is None:
                        continue
                    r, gr, b = p
                    sat = max(r, gr, b) - min(r, gr, b)
                    lum = 0.3 * r + 0.59 * gr + 0.11 * b
                    fx = x // scale_x
                    if sat >= 28:
                        g[y][x] = (
                            min(255, int(r * 1.4 + 20)),
                            min(255, int(gr * 1.4 + 20)),
                            min(255, int(b * 1.4 + 20)),
                        )
                    elif 9 <= y <= 21 and 4 <= fx <= fw - 5 and lum < 80:
                        g[y][x] = (105, 190, 210)
                    elif lum >= 52:
                        g[y][x] = (
                            min(255, r + 32),
                            min(255, gr + 32),
                            min(255, b + 32),
                        )
        elif kind == "amstrad":
            for y in range(h):
                for x in range(gw):
                    p = g[y][x]
                    if p is None:
                        continue
                    r, gr, b = p
                    sat = max(r, gr, b) - min(r, gr, b)
                    lum = 0.3 * r + 0.59 * gr + 0.11 * b
                    fx = x // scale_x
                    if sat >= 28:
                        g[y][x] = (
                            min(255, int(r * 1.4 + 20)),
                            min(255, int(gr * 1.4 + 20)),
                            min(255, int(b * 1.4 + 20)),
                        )
                    elif 9 <= y <= 19 and 9 <= fx <= 17 and lum < 130:
                        g[y][x] = (55, 195, 70)
                    elif lum >= 50:
                        g[y][x] = (
                            min(255, r + 28),
                            min(255, gr + 28),
                            min(255, b + 28),
                        )
        elif kind == "macintosh":
            for y in range(10, min(22, h)):
                for x in range(gw):
                    fx = x // scale_x
                    if 4 <= fx <= fw - 4:
                        p = g[y][x]
                        if (
                            p is not None
                            and (0.3 * p[0] + 0.59 * p[1] + 0.11 * p[2]) < 140
                        ):
                            g[y][x] = (175, 215, 225)
        elif kind == "tandy1000":
            for y in range(8, min(16, h)):
                for x in range(gw):
                    fx = x // scale_x
                    if 7 <= fx <= fw - 7:
                        p = g[y][x]
                        if (
                            p is not None
                            and (0.3 * p[0] + 0.59 * p[1] + 0.11 * p[2]) < 120
                        ):
                            g[y][x] = (65, 195, 85)

    enhance_grid(grid, fw, 1)
    enhance_grid(hi_grid, hw_w, 2)

    # Precompute sharp-edge map on fat grid so crisp 1px details (bezels, drive slots,
    # keyboard seams, CRT text) stay razor-sharp while smooth shaded surfaces dither!
    is_edge = [[False] * fw for _ in range(h)]
    for y in range(h):
        for x in range(fw):
            p = grid[y][x]
            if p is None:
                continue
            lp = 0.3 * p[0] + 0.59 * p[1] + 0.11 * p[2]
            max_g = 0.0
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                np = grid[ny][nx] if 0 <= nx < fw and 0 <= ny < h else None
                ln = 0.0 if np is None else (0.3 * np[0] + 0.59 * np[1] + 0.11 * np[2])
                diff = abs(lp - ln)
                if diff > max_g:
                    max_g = diff
            if max_g >= 72.0:
                is_edge[y][x] = True

    # Build legal in-cell C64 mixing ramps from the curated pixel-art pair table.
    def build_mc_ramps(cset: tuple[int, int, int, int]) -> tuple[list, list]:
        pure = [(k, k, 0.0, C64_RGB[cset[k]], 0.0) for k in range(4)]
        mixed = list(pure)
        for i in range(1, 4):
            for j in range(i + 1, 4):
                ci, cj = cset[i], cset[j]
                if ci == cj or ci == BLACK or cj == BLACK:
                    continue
                spec = C64_MIX_PAIRS.get(frozenset((ci, cj)))
                if spec is None:
                    continue
                allow_quarters, extra = spec
                # Order pair dark -> light so 2x2 Bayer phase stays seamless across cells!
                k1, k2 = (i, j) if C64_LUM[ci] <= C64_LUM[cj] else (j, i)
                c1_rgb, c2_rgb = C64_RGB[cset[k1]], C64_RGB[cset[k2]]
                mixed.append(
                    (k1, k2, 0.50, _mix_rgb(c1_rgb, c2_rgb, 0.50), 160.0 + extra)
                )
                if allow_quarters:
                    mixed.append(
                        (k1, k2, 0.25, _mix_rgb(c1_rgb, c2_rgb, 0.25), 320.0 + extra)
                    )
                    mixed.append(
                        (k1, k2, 0.75, _mix_rgb(c1_rgb, c2_rgb, 0.75), 320.0 + extra)
                    )
        return pure, mixed

    # Search sub-cell horizontal shifts to snap CRT bezels & keyboards onto 8x8 cell edges!
    slack_x = cols * 4 - fw
    cand_x = list(range(slack_x + 1)) if slack_x >= 0 else [0]
    if bottom_align:
        cand_y = [rows * 8 - h]
    else:
        slack_y = rows * 8 - h
        cand_y = list(range(slack_y + 1))

    # Stage-agnostic peripherals also use Stage 0's brushed-silver ($D022=DGREY, $D023=LGREY)
    # reference palette during conversion since all 5 stages share brushed-silver/gunmetal bases!
    eff_look = stage_look if stage_look is not None else LOOKS[0]
    mc_ramps_by_cr = [
        build_mc_ramps((eff_look["sky"], eff_look["dark"], eff_look["mid"], cr))
        for cr in range(8)
    ]

    def eval_cell_hires(
        c: int, r: int, x_off: int, y_off: int
    ) -> tuple[float, list[list[int]], int, int]:
        """Evaluate pure crisp 8x8 1bpp hi-res mode (bit 3 = 0, NO halftoning) on safe
        colours (WHITE/GREEN/RED/PURPLE). Wins ONLY when crisp 1px horizontal detail
        (fine keyboard seams, CRT phosphor text, thin specular accents) beats 4x8 MC!"""
        best_err = float("inf")
        best_t: list[list[int]] = []
        best_cr = WHITE
        best_top = 8
        hx_off = x_off * 2
        for cr in HIRES_SAFE_CR:
            cr_rgb = C64_RGB[cr]
            err = 0.0
            t: list[list[int]] = []
            top = 8
            lit_count = 0
            for y in range(8):
                fy = r * 8 + y - y_off
                row: list[int] = []
                for hx in range(8):
                    sx = c * 8 + hx - hx_off
                    p = hi_grid[fy][sx] if 0 <= sx < hw_w and 0 <= fy < h else None
                    if p is None:
                        row.append(0)
                        continue
                    if y < top:
                        top = y
                    d0 = _dither_rgb_dist(p, C64_RGB[BLACK], BLACK, BLACK, kind)
                    d1 = _dither_rgb_dist(p, cr_rgb, cr, cr, kind)
                    wt = 3.2 if rgb_sat(p) > 38 else 1.0
                    if d0 <= d1:
                        row.append(0)
                        err += d0 * wt
                    else:
                        row.append(1)
                        lit_count += 1
                        err += d1 * wt
                t.append(row)
            # Average per 2px MC-equivalent slot so errors match MC 1-for-1, with a small
            # margin so hi-res activates only where 8px sharpness clearly wins.
            err = err * 0.5 + 4500.0
            if lit_count == 0:
                err = float("inf")
            if err < best_err:
                best_err = err
                best_t = t
                best_cr = cr
                best_top = top
        return best_err, best_t, best_cr, best_top

    def quantize_cell(
        c: int, r: int, x_off: int, y_off: int
    ) -> tuple[float, list[list[int]], int, int, bool]:
        best_err = float("inf")
        best_t: list[list[int]] = []
        best_cram = 8 | WHITE
        best_top = 8
        best_hires = False
        hx_off = x_off * 2

        # Candidate A: 4x8 Multicolour with edge-preserving ordered 2x2 C64 colour mixing,
        # scored directly against the full 8x8 hi-res pixels so MC & Hi-Res compete fairly!
        for cr in range(8):
            cset = (eff_look["sky"], eff_look["dark"], eff_look["mid"], cr)
            pure_ramp, mix_ramp = mc_ramps_by_cr[cr]
            err = 0.0
            t: list[list[int]] = []
            top = 8
            for y in range(8):
                fy = r * 8 + y - y_off
                row: list[int] = []
                for x in range(4):
                    fx = c * 4 + x - x_off
                    p = grid[fy][fx] if 0 <= fx < fw and 0 <= fy < h else None
                    if p is None:
                        row.append(0)
                        continue
                    if y < top:
                        top = y
                    sx0 = c * 8 + x * 2 - hx_off
                    p0 = hi_grid[fy][sx0] if 0 <= sx0 < hw_w and 0 <= fy < h else None
                    p1 = (
                        hi_grid[fy][sx0 + 1]
                        if 0 <= sx0 + 1 < hw_w and 0 <= fy < h
                        else None
                    )
                    # Evaluate each fat MC pixel against both underlying 1px source pixels
                    # (treating transparent half-pixel as BLACK) for crisp sub-pixel fidelity!
                    q0 = p0 if p0 is not None else C64_RGB[BLACK]
                    q1 = p1 if p1 is not None else C64_RGB[BLACK]
                    w0 = 3.2 if rgb_sat(q0) > 38 else 1.0
                    w1 = 3.2 if rgb_sat(q1) > 38 else 1.0
                    ramp = pure_ramp if is_edge[fy][fx] else mix_ramp
                    best_k1 = 0
                    best_k2 = 0
                    best_ratio = 0.0
                    bd = float("inf")
                    for k1, k2, ratio, mrgb, pen in ramp:
                        d = (
                            0.5
                            * (
                                _dither_rgb_dist(q0, mrgb, cset[k1], cset[k2], kind)
                                * w0
                                + _dither_rgb_dist(q1, mrgb, cset[k1], cset[k2], kind)
                                * w1
                            )
                            + pen
                        )
                        if d < bd:
                            bd = d
                            best_k1 = k1
                            best_k2 = k2
                            best_ratio = ratio
                    err += bd
                    if best_ratio == 0.0:
                        val = best_k1
                    else:
                        bval = BAYER_2X2[y & 1][x & 1]
                        thresh = (
                            1 if best_ratio >= 0.75 else 2 if best_ratio >= 0.50 else 3
                        )
                        val = best_k2 if bval >= thresh else best_k1
                    row.append(val)
                t.append(row)
            if err < best_err:
                best_err = err
                best_t = t
                best_cram = 8 | cr
                best_top = top
                best_hires = False

        # Candidate B: 8x8 Hi-Res 1bpp (safe colours only) for crisp fine keyboard/CRT detail!
        if kind in COMPUTERS:
            h_err, h_t, h_cr, h_top = eval_cell_hires(c, r, x_off, y_off)
            if h_err < best_err:
                best_err = h_err
                best_t = h_t
                best_cram = h_cr  # bit 3 clear -> VIC-II renders 8x8 hi-res!
                best_top = h_top
                best_hires = True

        return best_err, best_t, best_cram, best_top, best_hires

    best_layout = None
    for x_off in cand_x:
        for y_off in cand_y:
            total_err = 0.0
            cells = []
            for r in range(rows):
                for c in range(cols):
                    err, t, cram_val, top, hires = quantize_cell(c, r, x_off, y_off)
                    total_err += err
                    cells.append((t, cram_val, top, hires))
            if best_layout is None or total_err < best_layout[0]:
                best_layout = (total_err, cells)

    _, cells = best_layout
    raw_chars: list[dict] = []
    key: dict[tuple, int] = {}
    tmap: list[int] = []
    cram: list[int] = []
    for t, cram_val, top, hires in cells:
        if all(v == 0 for row in t for v in row):
            tmap.append(-1)
            cram.append(cram_val)
        else:
            sig = (hires, tuple(v for row in t for v in row))
            if sig not in key:
                key[sig] = len(raw_chars)
                raw_chars.append({"t": t, "top": top, "hires": hires})
            tmap.append(key[sig])
            cram.append(cram_val)

    # Perceptual-RGB agglomerative cluster merging when unique tiles exceed max_chars.
    # Unlike raw 2-bit Hamming distance, this accounts for each cell's actual Color RAM
    # colour (so CRT phosphor screens NEVER merge with grey monitor bezels!) and solves
    # the jointly-optimal shared glyph across all cells in a merged cluster.
    sky_c, dark_c, mid_c = eff_look["sky"], eff_look["dark"], eff_look["mid"]
    cell_pal: list[tuple[tuple[int, int, int], ...]] = []
    cell_orig_rgb: list[list[list[tuple[int, int, int]]]] = []
    cell_orig_wt: list[list[list[float]]] = []
    cell_orig_zero: list[list[list[bool]]] = []
    for idx_cell, (t, cram_val, _top, hires) in enumerate(cells):
        cr = cram_val & 7
        pal = (
            (C64_RGB[sky_c], C64_RGB[cr])
            if hires
            else (C64_RGB[sky_c], C64_RGB[dark_c], C64_RGB[mid_c], C64_RGB[cr])
        )
        cell_pal.append(pal)
        orgb: list[list[tuple[int, int, int]]] = []
        owt: list[list[float]] = []
        oz: list[list[bool]] = []
        for y in range(8):
            r_rgb = []
            r_wt = []
            r_z = []
            for v in t[y]:
                rgb = pal[v]
                r_rgb.append(rgb)
                r_wt.append(3.2 if rgb_sat(rgb) > 38 else 1.0)
                r_z.append(v == 0)
            orgb.append(r_rgb)
            owt.append(r_wt)
            oz.append(r_z)
        cell_orig_rgb.append(orgb)
        cell_orig_wt.append(owt)
        cell_orig_zero.append(oz)

    merged = list(range(len(raw_chars)))
    active = list(range(len(raw_chars)))
    cluster_cells: dict[int, list[int]] = {i: [] for i in range(len(raw_chars))}
    for ci, m in enumerate(tmap):
        if m >= 0:
            cluster_cells[m].append(ci)

    def solve_cluster_tile(
        c_list: list[int], hires: bool
    ) -> tuple[float, list[list[int]]]:
        w_cell = 8 if hires else 4
        n_vals = 2 if hires else 4
        total = 0.0
        best_tile: list[list[int]] = []
        for y in range(8):
            row: list[int] = []
            for x in range(w_cell):
                bv = 0
                bc = float("inf")
                for v in range(n_vals):
                    cost = 0.0
                    is_z = v == 0
                    for ci in c_list:
                        tgt = cell_orig_rgb[ci][y][x]
                        cand = cell_pal[ci][v]
                        dr = tgt[0] - cand[0]
                        dg = tgt[1] - cand[1]
                        db = tgt[2] - cand[2]
                        d = (
                            2.0 * dr * dr + 4.0 * dg * dg + 3.0 * db * db
                        ) * cell_orig_wt[ci][y][x]
                        if is_z != cell_orig_zero[ci][y][x]:
                            d += 18000.0
                        cost += d
                    if cost < bc:
                        bc = cost
                        bv = v
                total += bc
                row.append(bv)
            best_tile.append(row)
        return total, best_tile

    cluster_err: dict[int, float] = {i: 0.0 for i in active}
    pair_cache: dict[tuple[int, int], tuple[float, float, list[list[int]]]] = {}

    def merge_cost(a: int, b: int) -> tuple[float, float, list[list[int]]]:
        key_ab = (a, b) if a < b else (b, a)
        hit = pair_cache.get(key_ab)
        if hit is not None:
            return hit
        if raw_chars[a]["hires"] != raw_chars[b]["hires"]:
            res = (1e18, 1e18, [])
        else:
            comb = cluster_cells[a] + cluster_cells[b]
            m_err, m_tile = solve_cluster_tile(comb, raw_chars[a]["hires"])
            delta = m_err - cluster_err[a] - cluster_err[b]
            res = (delta, m_err, m_tile)
        pair_cache[key_ab] = res
        return res

    while len(active) > max_chars and len(active) > 1:
        bi, bj = 0, 1
        best_delta = 1e19
        best_m_err = 0.0
        best_m_tile: list[list[int]] = []
        for i in range(len(active)):
            ai = active[i]
            for j in range(i + 1, len(active)):
                delta, m_err, m_tile = merge_cost(ai, active[j])
                if delta < best_delta:
                    best_delta = delta
                    best_m_err = m_err
                    best_m_tile = m_tile
                    bi, bj = i, j
        keep, drop = active[bi], active[bj]
        cluster_cells[keep] = cluster_cells[keep] + cluster_cells[drop]
        cluster_err[keep] = best_m_err
        raw_chars[keep]["t"] = best_m_tile
        raw_chars[keep]["top"] = min(raw_chars[keep]["top"], raw_chars[drop]["top"])
        for k in range(len(merged)):
            if merged[k] == drop:
                merged[k] = keep
        active.pop(bj)
        # Invalidate cached pairs touching keep or drop
        pair_cache = {
            k: v
            for k, v in pair_cache.items()
            if k[0] not in (keep, drop) and k[1] not in (keep, drop)
        }

    idx_map = {orig: i for i, orig in enumerate(active)}
    chars = [raw_chars[orig] for orig in active]
    out_map = [0x20 if m < 0 else PROP_POOL + idx_map[merged[m]] for m in tmap]
    return {
        "kind": kind,
        "stageIdx": stage_idx,
        "cols": cols,
        "rows": rows,
        "chars": chars,
        "map": out_map,
        "cram": cram,
        "uniqueBefore": len(raw_chars),
    }


# ---------------------------------------------------------------------------
# Boss converter (keeps 4-frame centipede legs and exact boss metadata)
# ---------------------------------------------------------------------------


def convert_boss(stage_obj: dict, web: dict, web2c64: dict[int, int]) -> dict:
    A = web["artIdx"]
    idx = stage_obj["index"]
    boss = stage_obj["boss"]
    bodies = [bm_fat(Bm.from_json(b), A["BLACK"]) for b in boss["body"]]
    body0 = bodies[0]
    cols = (body0.w + 3) // 4
    rows = (body0.h + 7) // 8
    x_off = (cols * 4 - body0.w) // 2
    y_off = (rows * 8 - body0.h) // 2
    sky = LOOKS[idx]["sky"]

    def pix(bm: Bm, fx: int, fy: int) -> int:
        x = fx - x_off
        y = fy - y_off
        if x < 0 or y < 0 or x >= bm.w or y >= bm.h:
            return -1
        p = bm.get(x, y)
        if p == A["CLEAR"]:
            return -1
        return web2c64[p]

    # Pick optimal ($D022, $D023) pair on frame 0
    best_pair = (10**18, DGREY, LGREY)
    # Pre-extract per-cell pixels for speed
    cell_px0 = [
        [
            [pix(body0, c * 4 + x, r * 8 + y) for y in range(8) for x in range(4)]
            for c in range(cols)
        ]
        for r in range(rows)
    ]
    for d2 in range(16):
        if d2 == sky:
            continue
        for d3 in range(16):
            if d3 == sky or d3 == d2:
                continue
            err = 0
            limit = best_pair[0]
            for r in range(rows):
                if err >= limit:
                    break
                for c in range(cols):
                    ps = [p for p in cell_px0[r][c] if p >= 0]
                    if not ps:
                        continue
                    cb = 10**18
                    for cr in range(8):
                        cset = (sky, d2, d3, cr)
                        e = 0
                        for p in ps:
                            m = c64_dist(p, cset[0])
                            for k in range(1, 4):
                                dd = c64_dist(p, cset[k])
                                if dd < m:
                                    m = dd
                            e += m
                            if e >= cb:
                                break
                        if e < cb:
                            cb = e
                    err += cb
            if err < limit:
                best_pair = (err, d2, d3)

    _, d2, d3 = best_pair
    raw_chars: list[dict] = []
    key: dict[str, int] = {}
    tmap: list[int] = []
    cram: list[int] = []
    for r in range(rows):
        for c in range(cols):
            best_cell = None
            for cr in range(8):
                cset = [sky, d2, d3, cr]
                e = 0
                frames = []
                for bm in bodies:
                    t = []
                    for y in range(8):
                        row = []
                        for x in range(4):
                            p = pix(bm, c * 4 + x, r * 8 + y)
                            if p < 0:
                                row.append(0)
                                continue
                            n = nearest_c64(p, cset)
                            e += c64_dist(p, cset[n])
                            row.append(n)
                        t.append(row)
                    frames.append(t)
                if best_cell is None or e < best_cell[0]:
                    best_cell = (e, frames, cr)
            _, frames, cr = best_cell
            if all(v == 0 for fr in frames for row in fr for v in row):
                tmap.append(-1)
                cram.append(0)
                continue
            sigs = ["".join(str(v) for row in fr for v in row) for fr in frames]
            anim = any(s != sigs[0] for s in sigs[1:])
            sig = "|".join(sigs)
            if sig not in key:
                key[sig] = len(raw_chars)
                raw_chars.append({"frames": frames, "anim": anim})
            tmap.append(key[sig])
            cram.append(cr)

    anim_ids = [i for i, ch in enumerate(raw_chars) if ch["anim"]]
    static_ids = [i for i, ch in enumerate(raw_chars) if not ch["anim"]]
    limit = 0x100 - BOSS_FIRST
    merged = list(range(len(raw_chars)))

    def diff0(a: int, b: int) -> int:
        ta, tb = raw_chars[a]["frames"][0], raw_chars[b]["frames"][0]
        return sum(1 for y in range(8) for x in range(4) if ta[y][x] != tb[y][x])

    while len(anim_ids) + len(static_ids) > limit and len(static_ids) > 1:
        bi, bj, bd = 0, 1, 10**9
        for i in range(len(static_ids)):
            for j in range(i + 1, len(static_ids)):
                d = diff0(static_ids[i], static_ids[j])
                if d < bd:
                    bd, bi, bj = d, i, j
        drop = static_ids[bj]
        for k in range(len(merged)):
            if merged[k] == drop:
                merged[k] = static_ids[bi]
        static_ids.pop(bj)

    ordered = anim_ids + static_ids
    assert (
        len(anim_ids) <= 31
    ), f"boss {stage_obj['bossKind']}: {len(anim_ids)} anim tiles"
    final_idx = {c: i for i, c in enumerate(ordered)}
    out_chars = [raw_chars[c]["frames"][0] for c in ordered]
    anim_frames = [[raw_chars[c]["frames"][f] for c in anim_ids] for f in range(4)]
    solid = []
    for c in ordered:
        lo, hi = 8, 0
        for fr in raw_chars[c]["frames"]:
            for y, row in enumerate(fr):
                if any(row):
                    lo = min(lo, y)
                    hi = max(hi, y)
        solid.append((lo, hi))
    out_map = [0x20 if m < 0 else BOSS_FIRST + final_idx[merged[m]] for m in tmap]
    at = lambda pt: {"x": round(pt["x"] + 2 * x_off), "y": round(pt["y"] + y_off)}
    return {
        "index": idx,
        "kind": stage_obj["bossKind"],
        "name": stage_obj["bossName"],
        "cols": cols,
        "rows": rows,
        "d2": d2,
        "d3": d3,
        "chars": out_chars,
        "animCount": len(anim_ids),
        "animFrames": anim_frames,
        "solid": solid,
        "map": out_map,
        "cram": cram,
        "core": at(boss["coreAt"]),
        "coreSize": boss["coreSize"],
        "guns": [at(g) for g in boss["guns"]],
        "uniqueBefore": len(raw_chars),
    }


# ---------------------------------------------------------------------------
# Algorithmic 8x8 Grid Level & Retro-PC Shrine Converter
# ---------------------------------------------------------------------------


def convert_stage(stage_obj: dict, props: list[dict]) -> dict:
    """Align a web stage cleanly onto the C64 8x8 character grid, smooth jagged
    terraces into 45-degree slopes and bulkheads, weave cables/domes/pillars,
    carve dedicated retro-PC shrines/bases, and assign guarding robots & turrets."""
    idx = stage_obj["index"]
    L = stage_obj["level"]
    length = stage_obj["length"]
    ncols = math.ceil((length + 320) / 8) + 1
    arena_col = (length - 56) // 8
    prop_by_kind = {p["kind"]: (i, p) for i, p in enumerate(props)}

    # 1. Sample web terrain into integer 8x8 character rows (floor 1..7, ceil 0..7)
    raw_f = [1] * ncols
    raw_c = [0] * ncols
    for c in range(ncols):
        if c >= arena_col:
            raw_f[c] = 1
            raw_c[c] = 1
            continue
        # Average the 4 fat columns per C64 character (smoother than max!)
        gs = [L["ground"][min(L["cols"] - 1, 4 * c + k)] for k in range(4)]
        cs = [L["ceil"][min(L["cols"] - 1, 4 * c + k)] for k in range(4)]
        avg_g = sum(gs) / 4.0
        avg_c = sum(cs) / 4.0
        fr = max(1, min(7, round(avg_g / 8.0)))
        cr = max(0, min(7, round(avg_c / 8.0))) if avg_c >= 4.0 else 0
        raw_f[c] = fr
        raw_c[c] = cr

    # Keep opening intro runway (cols 0..42) clean and flat at 1 row floor, 0 ceiling
    for c in range(min(42, arena_col)):
        raw_f[c] = 1
        raw_c[c] = 0

    # 2. Smooth 1- and 2-column micro-jaggies into clean architectural plateaus (min width >= 3)
    def smooth_terraces(arr: list[int], lo_col: int, hi_col: int) -> list[int]:
        out = arr[:]
        for _ in range(3):
            nxt = out[:]
            for c in range(lo_col + 1, hi_col - 1):
                if out[c - 1] == out[c + 1] and out[c] != out[c - 1]:
                    nxt[c] = out[c - 1]
            out = nxt
        # Eliminate tiny 1-2 col bumps between equal neighbours for cleaner 8x8 contours
        c = lo_col + 1
        while c < hi_col - 2:
            j = c
            while j < hi_col - 1 and out[j] == out[c]:
                j += 1
            if j - c <= 2 and out[c - 1] == out[j]:
                for k in range(c, j):
                    out[k] = out[c - 1]
            c = j
        return out

    F = smooth_terraces(raw_f, 0, arena_col)
    C = smooth_terraces(raw_c, 0, arena_col)
    f_style = [F_FLAT] * ncols
    c_style = [C_FLAT] * ncols

    # 3. Guarantee comfortable vertical clearance everywhere (>= 9 rows = 72px)
    MIN_OPEN = 9
    for c in range(arena_col):
        while PLAY_ROWS - F[c] - C[c] < MIN_OPEN:
            if F[c] > C[c] and F[c] > 1:
                F[c] -= 1
            elif C[c] > 0:
                C[c] -= 1
            else:
                break

    # 4. Place Retro Computer Shrines & Era Peripheral Stations!
    # Every prop from the stage gets an integrated base:
    #   - Computers (Apple II, C64, Spectrum, Amstrad, IBM, Tandy, Amiga, Mac, AT, 286):
    #     Full Shrine Base!
    #       [guard deck 4 cols] [cable connector 2 cols] [raised plinth: prop.cols]
    #       [cable connector 2 cols] [guard deck 4 cols]
    #     Plus an overhead Ceiling Gantry (2 rows) with hanging cables framing the bay!
    #   - Peripherals (floppy, cassette, joystick, printer, modem, diskbox):
    #     Compact Hardware Node!
    #       [guard deck 2 cols] [cable 1 col] [raised plinth: prop.cols]
    #       [cable 1 col] [guard deck 2 cols]
    stage_props: list[dict] = []
    shrine_zones: list[dict] = []
    # Keep track of columns occupied by shrines so domes/pillars never collide with them
    shrine_mask = [False] * ncols

    for wp in L["props"]:
        pid, P = prop_by_kind[wp["kind"]]
        is_pc = wp["kind"] in COMPUTERS
        c0 = round(wp["x"] / 4)
        # Ensure clean separation from intro and leave room for the right dive-in firing trench
        # before the boss arena so even the final shrine's right guard has a clear firing pocket!
        right_margin = 16 if is_pc else 6
        c0 = max(78, min(arena_col - P["cols"] - right_margin, c0))
        pw = P["cols"]
        ph = P["rows"]

        deck_l_w = 5 if is_pc else 2
        conn_l_w = 2 if is_pc else 1
        conn_r_w = 1
        # Behind every retro PC: carve an 8-col (64px) recessed 1-row dive-in firing trench
        # followed by a 4-col right guard deck so the player can swoop over the retro PC,
        # drop into the trench gap, and shoot the right-side guard robot cleanly horizontally!
        trench_w = 8 if is_pc else 0
        deck_r_w = 4 if is_pc else 2
        plinth_l = c0
        plinth_r = c0 + pw
        zone_l = max(44, plinth_l - conn_l_w - deck_l_w)
        zone_r = min(arena_col - 2, plinth_r + conn_r_w + trench_w + deck_r_w)

        # Ground level: 2 rows for retro PC shrines (gives room for the 1-row recessed
        # dive-in trench right behind the PC while keeping >= 11 open rows of sky above it!).
        ceil_h = 2 if is_pc else (1 if C[c0] > 0 else 0)
        max_ground = PLAY_ROWS - ceil_h - ph - 10
        if max_ground < 1:
            ceil_h = max(0, ceil_h - (1 - max_ground))
            max_ground = max(1, PLAY_ROWS - ceil_h - ph - 10)
        deck_h = min(max_ground, 2)
        plinth_h = deck_h  # flush down on ground level!

        # Carve ground-level floor & overhead ceiling canopy across the shrine zone.
        # Keep the left approach ceiling recessed (outer_ceil <= 1) across 9+ cols ahead
        # of the overhead gantry so any gantry turret has a generous upward firing alcove!
        outer_ceil = max(0, ceil_h - 1)
        gantry_l = plinth_l
        gantry_r = plinth_r + 1
        for c in range(zone_l, zone_r):
            shrine_mask[c] = True
            F[c] = deck_h
            f_style[c] = F_DECK
            if is_pc and ceil_h >= 2:
                if gantry_l <= c < gantry_r:
                    C[c] = ceil_h
                    c_style[c] = C_GANTRY
                elif c == gantry_l - 1:
                    C[c] = ceil_h
                    c_style[c] = C_SLOPE_D
                elif c == gantry_r:
                    C[c] = ceil_h
                    c_style[c] = C_SLOPE_U
                else:
                    C[c] = outer_ceil
                    c_style[c] = C_FLAT
            else:
                C[c] = ceil_h
                c_style[c] = C_GANTRY if ceil_h > 0 else C_FLAT

        # Also ensure an upward ceiling firing pocket exists 10 cols left of the gantry
        # so overhanging ceiling hills never block horizontal shots at the shrine roof gun!
        if is_pc and ceil_h >= 2:
            for c in range(max(44, gantry_l - 12), zone_l):
                if not shrine_mask[c] and C[c] > outer_ceil:
                    C[c] = outer_ceil
                    c_style[c] = C_FLAT

        # Taper terrain gently into and out of the shrine zone (1-row steps so 45-deg slopes form!)
        for step_dir, edge_c in ((-1, zone_l), (1, zone_r - 1)):
            cur_f = deck_h
            cur_c = outer_ceil if (is_pc and ceil_h >= 2) else ceil_h
            for k in range(1, 5):
                tc = edge_c + step_dir * k
                if tc < 44 or tc >= arena_col - 1 or shrine_mask[tc]:
                    break
                if F[tc] > cur_f + 1:
                    F[tc] = cur_f + 1
                elif F[tc] < cur_f - 1:
                    F[tc] = cur_f - 1
                cur_f = F[tc]
                if C[tc] > cur_c + 1:
                    C[tc] = cur_c + 1
                elif C[tc] < cur_c - 1:
                    C[tc] = cur_c - 1
                cur_c = C[tc]

        # Left wired cable floor deck feeding into the retro PC
        for c in range(max(zone_l, plinth_l - conn_l_w), plinth_l):
            F[c] = deck_h
            f_style[c] = F_SHRINE_L

        # Ground-level shrine pad directly underneath the retro PC / peripheral
        for c in range(plinth_l, plinth_r):
            F[c] = plinth_h
            f_style[c] = F_PLINTH

        # Right wired cable floor deck immediately abutting the retro PC
        for c in range(plinth_r, min(zone_r, plinth_r + conn_r_w)):
            F[c] = deck_h
            f_style[c] = F_SHRINE_R

        # Recessed 1-row dive-in firing trench behind the retro PC (for shooting the right guard!)
        trench_l = plinth_r + conn_r_w
        trench_r = min(zone_r - deck_r_w, trench_l + trench_w)
        if is_pc and trench_r > trench_l + 2 and deck_h >= 2:
            F[trench_l] = deck_h
            f_style[trench_l] = F_SLOPE_D
            for c in range(trench_l + 1, trench_r - 1):
                F[c] = deck_h - 1
                f_style[c] = F_DECK
            F[trench_r - 1] = deck_h
            f_style[trench_r - 1] = F_SLOPE_U

        stage_props.append({"id": pid, "col": c0, "base_rows": plinth_h})
        shrine_zones.append(
            {
                "kind": wp["kind"],
                "is_pc": is_pc,
                "c0": c0,
                "pw": pw,
                "zone_l": zone_l,
                "zone_r": zone_r,
                "deck_l": (zone_l, plinth_l - conn_l_w),
                "deck_r": (trench_r, zone_r),
                "deck_h": deck_h,
                "plinth_h": plinth_h,
                "ceil_h": ceil_h,
                "gantry_l": gantry_l,
            }
        )

    # 5. Place 8x8-aligned Domes and Cylindrical Power Conduit Pillars outside shrines
    for d in L["domes"]:
        dc = round(d["x"] / 4)
        if dc < 48 or dc + 3 >= arena_col - 4:
            continue
        if any(shrine_mask[c] for c in range(dc - 2, dc + 5)):
            continue
        # Level 3 columns for a crisp 3-col dome sitting 1 row above the deck
        base = max(1, min(5, F[dc]))
        if PLAY_ROWS - (base + 1) - max(C[dc : dc + 3]) < MIN_OPEN:
            continue
        for k in range(3):
            F[dc + k] = base + 1
            f_style[dc + k] = F_DOME
            shrine_mask[dc + k] = True  # protect dome from slope overwrite

    for t in L["tanks"]:
        c0 = max(46, t["x0"] // 4)
        c1 = min(arena_col - 4, max(c0 + 2, round(t["x1"] / 4)))
        # Keep pillars crisp 2-col shaded cylinders
        if c1 - c0 > 2:
            c1 = c0 + 2
        if c0 >= c1 or any(
            shrine_mask[c] for c in range(max(0, c0 - 2), min(ncols, c1 + 2))
        ):
            continue
        h_rows = max(2, min(7, round(t["h"] / 8.0)))
        if t["fromTop"]:
            h_rows = min(h_rows, PLAY_ROWS - max(F[c0:c1]) - MIN_OPEN)
            if h_rows >= 2:
                for c in range(c0, c1):
                    C[c] = h_rows
                    c_style[c] = C_PILLAR
        else:
            h_rows = min(h_rows, PLAY_ROWS - max(C[c0:c1]) - MIN_OPEN)
            if h_rows >= 2:
                for c in range(c0, c1):
                    F[c] = h_rows
                    f_style[c] = F_PILLAR

    # 6. Auto-assign 45-degree slopes, bulkhead edges & tasteful corridor cables!
    # Look at adjacent floor/ceiling heights to turn every 1-row step into a sleek
    # 45-degree bevel ramp and every >=2-row jump into crisp outer bulkhead corners.
    for c in range(42, arena_col):
        if f_style[c] == F_FLAT:
            prev_f = F[c - 1]
            next_f = F[c + 1] if c + 1 < ncols else F[c]
            # Rising 1 row into next column -> make THIS column a 45° UP-RAMP rising to next_f!
            # Wait: a slope tile sits AT the higher row (next_f) or lower row?
            # Think! If col c has F[c]=2 and col c+1 has F[c+1]=3:
            # Placing SLOPE_FU at row (21-3) on col c (so col c visually rises from row 19
            # on the left up to row 18 on the right) means F[c] becomes 3 with style F_SLOPE_U!
            # Check: does next col need to be flat >= 3? Yes!
            if (
                next_f == F[c] + 1
                and prev_f <= F[c]
                and f_style[c + 1] in (F_FLAT, F_DECK, F_EDGE_R)
            ):
                if PLAY_ROWS - (F[c] + 1) - C[c] >= MIN_OPEN:
                    F[c] += 1
                    f_style[c] = F_SLOPE_U
            elif (
                prev_f == F[c] + 1
                and next_f <= F[c]
                and f_style[c - 1] in (F_FLAT, F_DECK, F_EDGE_L)
            ):
                if PLAY_ROWS - (F[c] + 1) - C[c] >= MIN_OPEN:
                    F[c] += 1
                    f_style[c] = F_SLOPE_D
            elif prev_f < F[c] - 1 and f_style[c - 1] != F_SLOPE_U:
                f_style[c] = F_EDGE_L
            elif next_f < F[c] - 1 and f_style[c + 1] != F_SLOPE_D:
                f_style[c] = F_EDGE_R

        if c_style[c] == C_FLAT and C[c] > 0:
            prev_c = C[c - 1]
            next_c = C[c + 1] if c + 1 < ncols else C[c]
            if (
                next_c == C[c] + 1
                and prev_c <= C[c]
                and c_style[c + 1] in (C_FLAT, C_GANTRY)
            ):
                if PLAY_ROWS - F[c] - (C[c] + 1) >= MIN_OPEN:
                    C[c] += 1
                    c_style[c] = C_SLOPE_D
            elif (
                prev_c == C[c] + 1
                and next_c <= C[c]
                and c_style[c - 1] in (C_FLAT, C_GANTRY)
            ):
                if PLAY_ROWS - F[c] - (C[c] + 1) >= MIN_OPEN:
                    C[c] += 1
                    c_style[c] = C_SLOPE_U
            elif prev_c < C[c] - 1 and c_style[c - 1] != C_SLOPE_D:
                c_style[c] = C_EDGE_L
            elif next_c < C[c] - 1 and c_style[c + 1] != C_SLOPE_U:
                c_style[c] = C_EDGE_R
        elif c_style[c] == C_FLAT and C[c] == 0:
            # Smooth transition when ceiling begins from 0 -> 1
            prev_c = C[c - 1]
            next_c = C[c + 1] if c + 1 < ncols else 0
            if next_c == 1 and prev_c == 0 and c_style[c + 1] in (C_FLAT, C_GANTRY):
                if PLAY_ROWS - F[c] - 1 >= MIN_OPEN:
                    C[c] = 1
                    c_style[c] = C_SLOPE_D
            elif prev_c == 1 and next_c == 0 and c_style[c - 1] in (C_FLAT, C_GANTRY):
                if PLAY_ROWS - F[c] - 1 >= MIN_OPEN:
                    C[c] = 1
                    c_style[c] = C_SLOPE_U

    # 7. No mid-air corridor cables (keeps open flight space 100% readable & unambiguous!)
    # Force clean flat arena (1 row floor $80, 1 row ceiling $81) from arena_col onward
    for c in range(arena_col, ncols):
        F[c] = 1
        C[c] = 1
        f_style[c] = F_FLAT
        c_style[c] = C_FLAT

    # 8. Encode compact 3-byte runs: [f_style<<4 | floor_rows, c_style<<4 | ceil_rows, run_len]
    # Note: F_DOME, F_PILLAR, F_SHRINE_L, F_SHRINE_R, F_PLINTH use run_pos/run_left,
    # so identical contiguous runs naturally keep their exact start/end indices!
    runs: list[tuple[int, int, int]] = []
    c = 0
    while c < ncols:
        b0 = ((f_style[c] & 0x0F) << 4) | (F[c] & 0x0F)
        b1 = ((c_style[c] & 0x0F) << 4) | (C[c] & 0x0F)
        n = 1
        while (
            c + n < ncols
            and n < 255
            and F[c + n] == F[c]
            and f_style[c + n] == f_style[c]
            and C[c + n] == C[c]
            and c_style[c + n] == c_style[c]
        ):
            n += 1
        runs.append((b0, b1, n))
        c += n

    # 9. Waves + Guaranteed Retro-PC Shrine Guards + Verified Horizontal Firing Pockets!
    prop_col_mask = [False] * ncols
    eff_floor_px = [F[c] * 8 for c in range(ncols)]
    for sp in stage_props:
        P = props[sp["id"]]
        for pc in range(P["cols"]):
            cc = sp["col"] + pc
            if 0 <= cc < ncols:
                prop_col_mask[cc] = True
                eff_floor_px[cc] = max(
                    eff_floor_px[cc], (sp["base_rows"] + P["rows"]) * 8
                )

    def refresh_eff_floor() -> None:
        for cc in range(ncols):
            eff_floor_px[cc] = F[cc] * 8
        for sp in stage_props:
            P = props[sp["id"]]
            for pc in range(P["cols"]):
                cc = sp["col"] + pc
                if 0 <= cc < ncols:
                    eff_floor_px[cc] = max(
                        eff_floor_px[cc], (sp["base_rows"] + P["rows"]) * 8
                    )

    def horiz_pocket(tx: int, ty: int, hw: int, hh: int, margin: int = 4) -> int:
        best = cur = 0
        for wx in range(max(0, tx - 220), tx - 44 + 1, 4):
            ok = False
            for py in range(2, 168 - 14 + 1, 2):
                sy = py + 7
                if abs(sy - ty) >= hh + 2:
                    continue
                s_ok = True
                for dx, dy in ((28, 7), (10, 3 - margin), (12, 10 + margin), (3, 7)):
                    cc = (wx + dx) // 8
                    if 0 <= cc < ncols:
                        y = py + dy
                        if y < C[cc] * 8 or y >= 168 - eff_floor_px[cc]:
                            s_ok = False
                            break
                if not s_ok:
                    continue
                sh_ok = True
                for x in range(wx + 30, tx - hw - 1, 4):
                    cc = x // 8
                    if 0 <= cc < ncols:
                        if sy < C[cc] * 8 or sy >= 168 - eff_floor_px[cc]:
                            sh_ok = False
                            break
                if sh_ok:
                    ok = True
                    break
            if ok:
                cur += 4
                if cur > best:
                    best = cur
            else:
                cur = 0
        return best

    def carve_ceil_gap(col_t: int, target_c: int) -> None:
        """Carve a recessed upward ceiling firing gap to the left of a ceiling turret."""
        recess = max(0, target_c - 1)
        g0 = max(44, col_t - 15)
        g1 = max(g0 + 2, col_t - 2)
        for cc in range(g0, g1):
            if C[cc] > recess:
                C[cc] = recess
                c_style[cc] = C_FLAT
        if g0 - 1 >= 44 and C[g0 - 1] > recess + 1:
            C[g0 - 1] = recess + 1
            c_style[g0 - 1] = C_SLOPE_U
        if g1 < arena_col and C[g1] == recess + 1 and c_style[g1] == C_FLAT:
            c_style[g1] = C_SLOPE_D

    def carve_floor_gap(col_r: int, target_f: int) -> None:
        """Carve a recessed floor firing trough to the left of a floor robot (never touching PCs)."""
        recess = max(1, target_f - 1)
        g0 = max(44, col_r - 15)
        g1 = max(g0 + 2, col_r - 2)
        for cc in range(g0, g1):
            if prop_col_mask[cc]:
                continue
            if F[cc] > recess:
                F[cc] = recess
                f_style[cc] = F_FLAT
        refresh_eff_floor()

    waves: list[dict] = []
    spots: list[tuple[int, int]] = []

    def floor_px(wx: int) -> int:
        col = max(0, min(ncols - 1, wx // 8))
        return F[col] * 8

    # Inject a dedicated Shrine Guard wave for EVERY retro computer shrine!
    shrine_wave_scrolls: list[int] = []
    for sz in shrine_zones:
        if not sz["is_pc"]:
            continue
        guard_spots: list[tuple[int, int]] = []
        dl0, dl1 = sz["deck_l"]
        dr0, dr1 = sz["deck_r"]
        if dl1 > dl0 + 1:
            col_l = dl0 + (dl1 - dl0) // 2
            wx_l = col_l * 8 + 4
            if horiz_pocket(wx_l, 168 - sz["deck_h"] * 8 - 15, 5, 14) < 52:
                carve_floor_gap(col_l, sz["deck_h"])
            guard_spots.append((wx_l, sz["deck_h"] * 8))
        if dr1 > dr0 + 1:
            # Right guard stands past the 8-col recessed dive-in firing trench!
            col_r = min(dr1 - 2, dr0 + 2)
            wx_r = col_r * 8 + 4
            if horiz_pocket(wx_r, 168 - sz["deck_h"] * 8 - 15, 5, 14) >= 48:
                guard_spots.append((wx_r, sz["deck_h"] * 8))
        if guard_spots:
            enter_wx = sz["zone_l"] * 8
            at_scroll = max(120, enter_wx - 320)
            aux = len(spots)
            spots.extend(guard_spots)
            waves.append(
                {
                    "at": at_scroll,
                    "kind": KIND_IDS["robots"],
                    "y": 90,
                    "count": len(guard_spots),
                    "aux": aux,
                }
            )
            shrine_wave_scrolls.append(at_scroll)
        # Overhead gantry turret on stages 1..4 with a verified upward ceiling firing gap!
        if sz["ceil_h"] >= 2 and idx >= 1:
            col_t = sz["gantry_l"] + 2
            twx = col_t * 8 + 4
            if horiz_pocket(twx, sz["ceil_h"] * 8 + 5, 6, 5) < 52:
                carve_ceil_gap(col_t, sz["ceil_h"])
            at_t = max(120, twx - 320)
            aux_t = len(spots)
            spots.append((twx, sz["ceil_h"] * 8))
            waves.append(
                {
                    "at": at_t,
                    "kind": KIND_IDS["turrets"],
                    "y": 50,
                    "count": 1,
                    "aux": aux_t,
                }
            )

    for w in stage_obj["waves"]:
        kind_name = w["kind"]
        aux = 0
        if kind_name in ("turrets", "robots"):
            if kind_name == "robots" and any(
                abs(w["at"] - sw) < 220 for sw in shrine_wave_scrolls
            ):
                continue
            lst: list[tuple[int, int]] = []
            enter = w["at"] + 320
            if kind_name == "turrets":
                for l in w["ledges"]:
                    if len(lst) >= w["count"]:
                        break
                    if l["side"] != "ceil":
                        continue
                    wx = max(l["x0"] + 8, min(l["x1"] - 8, enter + 40 + len(lst) * 36))
                    col = max(0, min(ncols - 1, wx // 8))
                    if c_style[col] not in (C_FLAT, C_GANTRY) or C[col] < 1:
                        continue
                    if horiz_pocket(wx, C[col] * 8 + 5, 6, 5) < 52:
                        carve_ceil_gap(col, C[col])
                    if horiz_pocket(wx, C[col] * 8 + 5, 6, 5) >= 48:
                        lst.append((wx, C[col] * 8))
                if not lst:
                    kind_name = "robots"
            if kind_name == "robots":
                wx = enter + 12
                for _ in range(w["count"]):
                    if wx >= enter + 200:
                        break
                    found = False
                    while wx < enter + 200:
                        col = max(0, min(ncols - 1, wx // 8))
                        if (
                            f_style[col] in (F_FLAT, F_DECK)
                            and not prop_col_mask[col]
                            and col > 0
                            and col + 1 < ncols
                            and F[col - 1] == F[col] == F[col + 1]
                        ):
                            fh = F[col]
                            if horiz_pocket(wx, 168 - fh * 8 - 15, 5, 14) < 52:
                                if not any(
                                    prop_col_mask[cc]
                                    for cc in range(max(0, col - 14), col)
                                ):
                                    carve_floor_gap(col, fh)
                            if horiz_pocket(wx, 168 - F[col] * 8 - 15, 5, 14) >= 48:
                                found = True
                                break
                        wx += 8
                    if not found:
                        break
                    lst.append((wx, floor_px(wx)))
                    wx += 28
            if not lst:
                continue
            aux = len(spots)
            spots.extend(lst)
            waves.append(
                {
                    "at": w["at"],
                    "kind": KIND_IDS[kind_name],
                    "y": w["y"],
                    "count": len(lst),
                    "aux": aux,
                }
            )
            continue
        waves.append(
            {
                "at": w["at"],
                "kind": KIND_IDS[kind_name],
                "y": w["y"],
                "count": w["count"],
                "aux": aux,
            }
        )

    # Re-encode compact 3-byte runs AFTER firing-pocket carving so runs reflect carved gaps!
    runs = []
    c = 0
    while c < ncols:
        b0 = ((f_style[c] & 0x0F) << 4) | (F[c] & 0x0F)
        b1 = ((c_style[c] & 0x0F) << 4) | (C[c] & 0x0F)
        n = 1
        while (
            c + n < ncols
            and n < 255
            and F[c + n] == F[c]
            and f_style[c + n] == f_style[c]
            and C[c + n] == C[c]
            and c_style[c + n] == c_style[c]
        ):
            n += 1
        runs.append((b0, b1, n))
        c += n

    waves.sort(key=lambda w: w["at"])
    return {
        "index": idx,
        "length": length,
        "ncols": ncols,
        "arenaCol": arena_col,
        "F": F,
        "C": C,
        "f_style": f_style,
        "c_style": c_style,
        "runs": runs,
        "props": stage_props,
        "shrines": shrine_zones,
        "waves": waves,
        "spots": spots,
    }


# ---------------------------------------------------------------------------
# Reference column renderer (exact mirror of what rat72_engine.asm draws!)
# ---------------------------------------------------------------------------

PCB_ROW1_NAMES = [
    "PCB_PLATE",
    "PCB_TRACE_H",
    "PCB_CHIP_L",
    "PCB_CHIP_R",
    "PCB_TRACE_H",
    "PCB_VENT",
    "PCB_BUS_H",
    "PCB_PORT",
]
PCB_ROW2_NAMES = [
    "PCB_DARK",
    "PCB_TRACE_45U",
    "PCB_TRACE_H",
    "PCB_DARK",
    "PCB_CAP",
    "PCB_TRACE_45D",
    "PCB_BUS_H",
    "PCB_DARK",
]
PCB_ROW3_NAMES = [
    "PCB_DEEP",
    "PCB_DARK",
    "PCB_TRACE_V",
    "PCB_DEEP",
    "PCB_BUS_H",
    "PCB_DARK",
    "PCB_DEEP",
    "PCB_PORT",
]


def render_stage_columns(
    st: dict, char_name: dict[str, int], props: list[dict]
) -> tuple[list[list[int]], list[list[int]]]:
    """Simulate the exact 6502 column renderer across all columns of stage `st`.
    Returns (screen_cols, cram_cols), each ncols x 21."""
    T = char_name
    pcb1 = [T[n] for n in PCB_ROW1_NAMES]
    pcb2 = [T[n] for n in PCB_ROW2_NAMES]
    pcb3 = [T[n] for n in PCB_ROW3_NAMES]

    # Expand runs exactly as 6502 column_data does
    cols_meta: list[tuple[int, int, int, int, int, int]] = []
    for b0, b1, rlen in st["runs"]:
        fr = b0 & 0x0F
        fs = (b0 >> 4) & 0x0F
        cr = b1 & 0x0F
        cs = (b1 >> 4) & 0x0F
        for pos in range(rlen):
            left = rlen - 1 - pos
            cols_meta.append((fr, fs, cr, cs, rlen, pos, left))

    look = LOOKS[st["index"]]
    default_cram = 8 | look["light"]
    scr: list[list[int]] = []
    crm: list[list[int]] = []

    def pcb_interior(wc: int, depth: int) -> int:
        if depth == 1:
            return pcb1[wc & 7]
        if depth == 2:
            return pcb2[(wc + 3) & 7]
        if depth == 3:
            return pcb3[(wc + 5) & 7]
        return T["PCB_DEEP"]

    for wc, (f_rows, fs, c_rows, cs, rlen, rpos, rleft) in enumerate(cols_meta):
        col = [0x20] * PLAY_ROWS
        ccol = [default_cram] * PLAY_ROWS

        top_sky = c_rows
        bot_sky = PLAY_ROWS - f_rows

        # 1. Open sky stays 100% CLEAN & UNOBSTRUCTED (no vertical bars or lines across the
        # flight lane that look like hazards!). Only tiny ground-hugging cable boots directly
        # beside the retro PC's lower base (1 row tall, flush against its side) connect the
        # retro PC into the wired circuit-board floor deck!
        if fs == F_SHRINE_L and rpos >= 1 and bot_sky > top_sky + 3:
            # Tiny 1-row dark braided cable plug curving directly into the left base of the PC
            col[bot_sky - 1] = T["BG_CABLE_UR"]
        elif fs == F_SHRINE_R and rpos == 0 and bot_sky > top_sky + 3:
            # Tiny 1-row dark braided cable plug curving directly into the right base of the PC
            col[bot_sky - 1] = T["BG_CABLE_UL"]

        # 2. Floor solid tiles
        if f_rows > 0:
            fr = PLAY_ROWS - f_rows
            if fs == F_PILLAR:
                ptile = (
                    T["PILLAR_1"]
                    if rlen == 1
                    else (T["PILLAR_L"] if rpos == 0 else T["PILLAR_R"])
                )
                col[fr] = T["PILLAR_CAP_F"]
                for r in range(fr + 1, PLAY_ROWS):
                    col[r] = ptile
            elif fs == F_EDGE_L:
                col[fr] = T["CORNER_FL"]
                for r in range(fr + 1, PLAY_ROWS):
                    col[r] = T["WALL_FL"]
            elif fs == F_EDGE_R:
                col[fr] = T["CORNER_FR"]
                for r in range(fr + 1, PLAY_ROWS):
                    col[r] = T["WALL_FR"]
            else:
                if fs == F_SLOPE_U:
                    surf = T["SLOPE_FU"]
                elif fs == F_SLOPE_D:
                    surf = T["SLOPE_FD"]
                elif fs == F_DOME:
                    surf = (
                        T["DOME_L"]
                        if rpos == 0
                        else (T["DOME_M"] if rpos == 1 else T["DOME_R"])
                    )
                elif fs == F_DECK:
                    surf = T["PCB_DECK_C"]
                elif fs == F_SHRINE_L:
                    surf = T["CABLE_F_L"] if rpos >= 1 else T["PCB_DECK_C"]
                elif fs == F_SHRINE_R:
                    surf = T["CABLE_F_R"] if rpos == 0 else T["PCB_DECK_C"]
                elif fs == F_PLINTH:
                    surf = (
                        T["PLINTH_L"]
                        if rpos == 0
                        else (T["PLINTH_R"] if rleft == 0 else T["PLINTH_M"])
                    )
                else:
                    surf = T["SURF_F"]
                col[fr] = surf
                for r in range(fr + 1, PLAY_ROWS):
                    d = r - fr
                    if d == 1 and fs == F_SLOPE_U:
                        col[r] = T["INNER_FL"]
                    elif d == 1 and fs == F_SLOPE_D:
                        col[r] = T["INNER_FR"]
                    elif d == 1 and fs == F_DECK:
                        col[r] = T["PCB_BUS_H"]
                    elif d == 1 and fs == F_SHRINE_L:
                        col[r] = T["CABLE_BUS_L"] if rpos == 0 else T["PCB_BUS_H"]
                    elif d == 1 and fs == F_SHRINE_R:
                        col[r] = T["PCB_BUS_H"] if rpos == 0 else T["CABLE_BUS_R"]
                    elif d == 1 and fs == F_PLINTH:
                        # Centered glowing vertical LED core directly under the retro PC!
                        mid_pos = rlen // 2
                        col[r] = (
                            T["PLINTH_PORT"]
                            if (rpos == mid_pos or (rlen >= 6 and rpos == mid_pos - 1))
                            else T["PCB_BUS_H"]
                        )
                    else:
                        col[r] = pcb_interior(wc, d)

        # 3. Ceiling solid tiles
        if c_rows > 0:
            cr = c_rows - 1
            if cs == C_PILLAR:
                ptile = (
                    T["PILLAR_1"]
                    if rlen == 1
                    else (T["PILLAR_L"] if rpos == 0 else T["PILLAR_R"])
                )
                col[cr] = T["PILLAR_CAP_C"]
                for r in range(cr - 1, -1, -1):
                    col[r] = ptile
            elif cs == C_EDGE_L:
                col[cr] = T["CORNER_CL"]
                for r in range(cr - 1, -1, -1):
                    col[r] = T["WALL_CL"]
            elif cs == C_EDGE_R:
                col[cr] = T["CORNER_CR"]
                for r in range(cr - 1, -1, -1):
                    col[r] = T["WALL_CR"]
            else:
                if cs == C_SLOPE_D:
                    csurf = T["SLOPE_CD"]
                elif cs == C_SLOPE_U:
                    csurf = T["SLOPE_CU"]
                elif cs == C_GANTRY:
                    csurf = (
                        T["GANTRY_L"] if (rpos == 0 or rleft == 0) else T["GANTRY_M"]
                    )
                else:
                    csurf = T["CSURF_F"]
                col[cr] = csurf
                for r in range(cr - 1, -1, -1):
                    col[r] = pcb_interior(wc, cr - r)

        scr.append(col)
        crm.append(ccol)

    # 4. Overlay retro computers & peripherals onto their shrine plinths
    for sp in st["props"]:
        P = props[sp["id"]]
        base_row = PLAY_ROWS - sp["base_rows"]
        top_row = base_row - P["rows"]
        for pc in range(P["cols"]):
            wc = sp["col"] + pc
            if 0 <= wc < len(scr):
                for pr in range(P["rows"]):
                    m = P["map"][pr * P["cols"] + pc]
                    rr = top_row + pr
                    if m != 0x20 and 0 <= rr < PLAY_ROWS:
                        scr[wc][rr] = m
                        crm[wc][rr] = P["cram"][pr * P["cols"] + pc]

    return scr, crm


# ---------------------------------------------------------------------------
# Minimal PNG writer (pure stdlib) for compact visual inspection sheets
# ---------------------------------------------------------------------------


def write_png(path: Path, rgb: bytearray, w: int, h: int, scale: int = 1) -> None:
    ow, oh = w * scale, h * scale
    raw = bytearray()
    if scale == 1:
        stride = w * 3
        for y in range(h):
            raw.append(0)
            raw.extend(rgb[y * stride : (y + 1) * stride])
    else:
        for y in range(h):
            row = bytearray()
            base = y * w * 3
            for x in range(w):
                px = rgb[base + x * 3 : base + x * 3 + 3]
                row.extend(px * scale)
            for _ in range(scale):
                raw.append(0)
                raw.extend(row)

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", ow, oh, 8, 2, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
        + chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def pack_char_row(ch_obj: dict, y: int) -> int:
    row = ch_obj["t"][y]
    if ch_obj.get("hires"):
        v = 0
        for b in row:
            v = (v << 1) | (1 if b else 0)
        return v
    return (row[0] << 6) | (row[1] << 4) | (row[2] << 2) | row[3]


def draw_mc_char_rgb(
    buf: bytearray,
    bw: int,
    bh: int,
    ch_bytes: bytes | bytearray,
    ox: int,
    oy: int,
    bg: int,
    d2: int,
    d3: int,
    cram: int,
) -> None:
    if (cram & 8) == 0:
        # Hi-res 8x8 1bpp mode (VIC-II bit 3 = 0): 0 = bg, 1 = cram & 7
        fg_rgb = C64_RGB[cram & 7]
        bg_rgb = C64_RGB[bg]
        for y in range(8):
            py = oy + y
            if py < 0 or py >= bh:
                continue
            v = ch_bytes[y]
            for x in range(8):
                px = ox + x
                if 0 <= px < bw:
                    rgb = fg_rgb if (v >> (7 - x)) & 1 else bg_rgb
                    o = (py * bw + px) * 3
                    buf[o] = rgb[0]
                    buf[o + 1] = rgb[1]
                    buf[o + 2] = rgb[2]
        return
    pal = (C64_RGB[bg], C64_RGB[d2], C64_RGB[d3], C64_RGB[cram & 7])
    for y in range(8):
        py = oy + y
        if py < 0 or py >= bh:
            continue
        v = ch_bytes[y]
        for x in range(4):
            rgb = pal[(v >> (6 - 2 * x)) & 3]
            for sub in (0, 1):
                px = ox + 2 * x + sub
                if 0 <= px < bw:
                    o = (py * bw + px) * 3
                    buf[o] = rgb[0]
                    buf[o + 1] = rgb[1]
                    buf[o + 2] = rgb[2]


def save_previews(
    out_dir: Path,
    charset: bytearray,
    char_name: dict[str, int],
    sprites: list[dict],
    props: list[dict],
    intros: list[dict],
    bosses: list[dict],
    stages: list[dict],
) -> None:
    # 1. Compact tileset preview ($80-$BF) in all 5 stage palettes -> 512x168
    tw, th = 16 * 9 + 2, 4 * 9 + 2  # 146 x 38 per palette
    # Show all 5 palettes stacked + full charset
    cw, ch = 16 * 9 + 2, 16 * 9 + 2
    cbuf = bytearray(bytes((48, 48, 48)) * (cw * ch))
    lk0 = LOOKS[0]
    for code in range(256):
        ox = 2 + (code % 16) * 9
        oy = 2 + (code // 16) * 9
        mc = code >= 0x80 or code == 0x6F
        cram = BLUE if 0x70 <= code <= 0x7F else ((8 | lk0["light"]) if mc else WHITE)
        if cram >= 8:
            draw_mc_char_rgb(
                cbuf,
                cw,
                ch,
                charset[code * 8 : code * 8 + 8],
                ox,
                oy,
                lk0["sky"],
                lk0["dark"],
                lk0["mid"],
                cram,
            )
        else:
            for y in range(8):
                v = charset[code * 8 + y]
                for x in range(8):
                    rgb = C64_RGB[cram if (v >> (7 - x)) & 1 else lk0["sky"]]
                    o = ((oy + y) * cw + (ox + x)) * 3
                    cbuf[o : o + 3] = bytes(rgb)
    write_png(out_dir / "preview_chars.png", cbuf, cw, ch, scale=2)

    # 2. Compact props + intros grid (7 cols x 3 rows, 72x64 each = 504x192)
    all_hw = intros + props
    cols_g = 7
    rows_g = (len(all_hw) + cols_g - 1) // cols_g
    pw, ph = cols_g * 72, rows_g * 64
    pbuf = bytearray(bytes((20, 20, 30)) * (pw * ph))
    for idx, p in enumerate(all_hw):
        lk = LOOKS[p["stageIdx"] if p["stageIdx"] is not None else 0]
        cs = bytearray(charset)
        for ci, ch_obj in enumerate(p["chars"]):
            for y in range(8):
                cs[(PROP_POOL + ci) * 8 + y] = pack_char_row(ch_obj, y)
        gx = (idx % cols_g) * 72 + 4
        gy = (idx // cols_g) * 64 + (64 - p["rows"] * 8)
        for r in range(p["rows"]):
            for c in range(p["cols"]):
                m = p["map"][r * p["cols"] + c]
                cram = p["cram"][r * p["cols"] + c]
                draw_mc_char_rgb(
                    pbuf,
                    pw,
                    ph,
                    cs[m * 8 : m * 8 + 8],
                    gx + c * 8,
                    gy + r * 8,
                    lk["sky"],
                    lk["dark"],
                    lk["mid"],
                    cram,
                )
    write_png(out_dir / "preview_props.png", pbuf, pw, ph, scale=1)

    # 3. Bosses strip (620x104)
    bw, bh = 5 * 124, 104
    bbuf = bytearray(bytes((48, 48, 48)) * (bw * bh))
    for bi, b in enumerate(bosses):
        cs = bytearray(charset)
        for ci, t in enumerate(b["chars"]):
            for y in range(8):
                cs[(BOSS_FIRST + ci) * 8 + y] = (
                    (t[y][0] << 6) | (t[y][1] << 4) | (t[y][2] << 2) | t[y][3]
                )
        for r in range(b["rows"]):
            for c in range(b["cols"]):
                m = b["map"][r * b["cols"] + c]
                cram = 8 if m == 0x20 else (8 | b["cram"][r * b["cols"] + c])
                draw_mc_char_rgb(
                    bbuf,
                    bw,
                    bh,
                    cs[m * 8 : m * 8 + 8],
                    bi * 124 + c * 8,
                    r * 8,
                    LOOKS[bi]["sky"],
                    b["d2"],
                    b["d3"],
                    cram,
                )
    write_png(out_dir / "preview_bosses.png", bbuf, bw, bh, scale=1)

    # 4. Sprites sheet
    per = 10
    sw = per * 28 + 4
    sh = math.ceil(len(sprites) / per) * 25 + 4
    sbuf = bytearray(bytes((0, 0, 0)) * (sw * sh))
    for i, s in enumerate(sprites):
        ox = 4 + (i % per) * 28
        oy = 4 + (i // per) * 25
        for y in range(21):
            for x in range(24):
                c_rgb = (24, 24, 24)
                if s["mc"]:
                    v = s["grid"][y][x >> 1]
                    if v == 1:
                        c_rgb = C64_RGB[DGREY]
                    elif v == 2:
                        c_rgb = C64_RGB[s["own"]]
                    elif v == 3:
                        c_rgb = C64_RGB[WHITE]
                elif s["grid"][y][x]:
                    c_rgb = C64_RGB[s["own"]]
                o = ((oy + y) * sw + (ox + x)) * 3
                sbuf[o : o + 3] = bytes(c_rgb)
    write_png(out_dir / "preview_sprites.png", sbuf, sw, sh, scale=2)

    # 5. Stage showcase views (320x168 each) showing shrines, cables, slopes & guard spots
    robot_spr = sprites[
        next(i for i, s in enumerate(sprites) if s["name"] == "robotL3")
    ]

    def render_window(st: dict, from_col: int) -> bytearray:
        lk = LOOKS[st["index"]]
        scr, crm = render_stage_columns(st, char_name, props)
        buf = bytearray(bytes(C64_RGB[lk["sky"]]) * (320 * 168))
        cs = bytearray(charset)
        # Load the prop visible in this 40-col window
        vis_prop = next(
            (
                p
                for p in st["props"]
                if p["col"] >= from_col - 10 and p["col"] < from_col + 40
            ),
            None,
        )
        if vis_prop is not None:
            P = props[vis_prop["id"]]
            for ci, ch_obj in enumerate(P["chars"]):
                for y in range(8):
                    cs[(PROP_POOL + ci) * 8 + y] = pack_char_row(ch_obj, y)
        for x in range(40):
            wc = from_col + x
            if wc >= len(scr):
                break
            for r in range(PLAY_ROWS):
                code = scr[wc][r]
                cram = crm[wc][r]
                draw_mc_char_rgb(
                    buf,
                    320,
                    168,
                    cs[code * 8 : code * 8 + 8],
                    x * 8,
                    r * 8,
                    lk["sky"],
                    lk["dark"],
                    lk["mid"],
                    cram,
                )
        # Draw robot guard & ceiling turret sprites accurately at their wave spots!
        turret_spr = sprites[
            next(i for i, s in enumerate(sprites) if s["name"] == "turret2")
        ]
        for w in st["waves"]:
            if w["kind"] not in (KIND_IDS["robots"], KIND_IDS["turrets"]):
                continue
            for si_spot in range(w["aux"], w["aux"] + w["count"]):
                wx, h_px = st["spots"][si_spot]
                sx = wx - from_col * 8 - 12
                if not (-12 <= sx < 320):
                    continue
                if w["kind"] == KIND_IDS["robots"]:
                    sy = 168 - h_px - 42
                    for y in range(21):
                        for x in range(24):
                            if robot_spr["grid"][y][x]:
                                for dy in (0, 1):
                                    px, py = sx + x, sy + y * 2 + dy
                                    if 0 <= px < 320 and 0 <= py < 168:
                                        o = (py * 320 + px) * 3
                                        buf[o : o + 3] = bytes(C64_RGB[LGREY])
                else:
                    sy = h_px - 5
                    for y in range(21):
                        for x in range(24):
                            v = turret_spr["grid"][y][x >> 1]
                            if v:
                                px, py = sx + x, sy + y
                                if 0 <= px < 320 and 0 <= py < 168:
                                    c_rgb = C64_RGB[
                                        (
                                            DGREY
                                            if v == 1
                                            else lk["armour"] if v == 2 else WHITE
                                        )
                                    ]
                                    o = (py * 320 + px) * 3
                                    buf[o : o + 3] = bytes(c_rgb)
        return buf

    picks = [
        (0, stages[0]["props"][0]["col"] - 14, "preview_stage0_70.png"),
        (0, stages[0]["props"][2]["col"] - 14, "preview_stage0_120.png"),
        (1, stages[1]["props"][0]["col"] - 14, "preview_stage1_150.png"),
        (2, stages[2]["props"][0]["col"] - 14, "preview_stage2_160.png"),
        (3, stages[3]["props"][0]["col"] - 14, "preview_stage3_shrine.png"),
        (4, stages[4]["props"][0]["col"] - 14, "preview_stage4_100.png"),
    ]
    for si, fc, fname in picks:
        fc = max(0, fc)
        write_png(out_dir / fname, render_window(stages[si], fc), 320, 168, scale=1)

    # Also save a compact 2x3 contact sheet of 6 windows (640x504 -> 1:1 crisp, no scaling artifacts!)
    sheet = bytearray(320 * 2 * 168 * 3 * 3)
    for i, (si, fc, _) in enumerate(picks):
        wbuf = render_window(stages[si], max(0, fc))
        ox = (i % 2) * 320
        oy = (i // 2) * 168
        for y in range(168):
            dst = ((oy + y) * 640 + ox) * 3
            src = y * 320 * 3
            sheet[dst : dst + 320 * 3] = wbuf[src : src + 320 * 3]
    write_png(out_dir / "preview_shrines_sheet.png", sheet, 640, 504, scale=1)


# ---------------------------------------------------------------------------
# Assembly emitter
# ---------------------------------------------------------------------------


def hex2(v: int) -> str:
    return f"${v & 255:02X}"


def hex4(v: int) -> str:
    return f"${v & 0xFFFF:04X}"


def byte_lines(
    data: bytes | list[int], per: int = 16, indent: str = "        "
) -> list[str]:
    out = []
    for i in range(0, len(data), per):
        out.append(f"{indent}BYTE " + ",".join(hex2(b) for b in data[i : i + per]))
    return out


def emit_asm(
    out_dir: Path,
    web: dict,
    charset: bytearray,
    char_name: dict[str, int],
    solid: dict[int, tuple[int, int]],
    sprites: list[dict],
    props: list[dict],
    intros: list[dict],
    bosses: list[dict],
    stages: list[dict],
) -> None:
    consts: list[str] = []

    def eq(name: str, v: int, comment: str = "") -> None:
        val = hex4(v) if v > 255 else hex2(v)
        consts.append(f"{name:<16}= {val}" + (f"   ; {comment}" if comment else ""))

    for name, c in char_name.items():
        eq(f"C_{name}", c)
    eq("C_TERRAIN_END", 0xC0)
    eq("C_BG_FIRST", char_name["BG_CABLE_V"])
    eq("C_PROP_POOL", PROP_POOL)
    eq("C_BOSS_FIRST", BOSS_FIRST)
    for i, s in enumerate(sprites):
        eq(f"P_{s['name'].upper()}", SPRITE_BASE // 64 + i)
    eq("ROBOT_MUZZLE_X", web["robotMuzzle"]["x"])
    eq("ROBOT_MUZZLE_Y", web["robotMuzzle"]["y"])

    # Floor & ceiling style constants for rat72_engine.asm
    for name, val in [
        ("FS_FLAT", F_FLAT),
        ("FS_SLOPE_U", F_SLOPE_U),
        ("FS_SLOPE_D", F_SLOPE_D),
        ("FS_EDGE_L", F_EDGE_L),
        ("FS_EDGE_R", F_EDGE_R),
        ("FS_PILLAR", F_PILLAR),
        ("FS_DOME", F_DOME),
        ("FS_DECK", F_DECK),
        ("FS_SHRINE_L", F_SHRINE_L),
        ("FS_SHRINE_R", F_SHRINE_R),
        ("FS_PLINTH", F_PLINTH),
        ("FS_CABLE_BG", F_CABLE_BG),
        ("CS_FLAT", C_FLAT),
        ("CS_SLOPE_D", C_SLOPE_D),
        ("CS_SLOPE_U", C_SLOPE_U),
        ("CS_EDGE_L", C_EDGE_L),
        ("CS_EDGE_R", C_EDGE_R),
        ("CS_PILLAR", C_PILLAR),
        ("CS_GANTRY", C_GANTRY),
        ("CS_CABLE", C_CABLE),
    ]:
        eq(name, val)

    # Charset ($2000)
    char_lines = [
        "; ---- characters ($2000): font, sky, HUD, big text, bullets, circuit/shrine tileset",
        "        ORG $2000",
        "charset_data:",
        *byte_lines(charset),
    ]

    # Sprites ($2800) + packed hardware props
    sprite_lines = ["; ---- sprites ($2800)", "        ORG $2800", "sprite_data:"]
    for s in sprites:
        sprite_lines.append(f"; {s['name']}")
        sprite_lines.extend(byte_lines(s["bytes"][:63], 21))
        sprite_lines.append("        BYTE 0")

    def pack_mc_bytes(chars: list[dict]) -> list[int]:
        out: list[int] = []
        for ch in chars:
            for y in range(8):
                out.append(pack_char_row(ch, y))
        return out

    prop_blocks = []
    for i, p in enumerate(props):
        b = pack_mc_bytes(p["chars"])
        lines = [
            f"prop{i}_chars:   ; {p['kind']}: {len(p['chars'])}/{p['uniqueBefore']} chars, {p['cols']}x{p['rows']}",
            *byte_lines(b),
            f"prop{i}_map:",
            *byte_lines(p["map"], p["cols"]),
            f"prop{i}_cram:",
            *byte_lines(p["cram"], p["cols"]),
            f"prop{i}_tops:",
            *byte_lines([ch["top"] for ch in p["chars"]]),
        ]
        size = len(b) + len(p["map"]) + len(p["cram"]) + len(p["chars"])
        prop_blocks.append({"key": f"prop{i}", "lines": lines, "size": size})

    intro_blocks = []
    for i, p in enumerate(intros):
        S = web["stages"][i]
        b = pack_mc_bytes(p["chars"])
        tbytes: list[int] = []
        for row, colr, text in [
            (12, YELLOW, S["introTitle"]),
            (13, CYAN, S["introLines"][0]),
            (14, CYAN, S["introLines"][1]),
        ]:
            up = text.upper()
            col = max(1, (38 - len(up)) // 2)
            tbytes.extend([row, col, colr])
            for ch in up:
                tbytes.append(screen_code(ch))
            tbytes.append(0)
        tbytes.append(0xFF)
        lines = [
            f"intro{i}_chars:   ; {p['kind']}: {len(p['chars'])}/{p['uniqueBefore']} chars, {p['cols']}x{p['rows']}",
            *byte_lines(b),
            f"intro{i}_map:",
            *byte_lines(p["map"], p["cols"]),
            f"intro{i}_cram:",
            *byte_lines(p["cram"], p["cols"]),
            f"intro{i}_text:   ; {S['introTitle']}",
            *byte_lines(tbytes),
        ]
        size = len(b) + len(p["map"]) + len(p["cram"]) + len(tbytes)
        intro_blocks.append({"key": f"intro{i}", "lines": lines, "size": size})

    all_blocks = prop_blocks + intro_blocks
    sprite_used = len(sprites) * 64
    sprite_room = 0x3C00 - SPRITE_BASE
    part1_used = 0
    part1_room = 110  # Fit compact hardware blocks into Part 1's remaining space
    part3_used = 0
    part3_room = 434
    placed: dict[str, str] = {}
    part1_lines = ["; ---- packed hardware prop & CPU-intro data (Part 1 free space)"]
    part3_extra: list[str] = [
        "; ---- packed hardware prop & CPU-intro data (Part 3 free space)"
    ]
    sprite_lines.append(
        "; ---- retro computers & peripherals packed after sprites ($3500-$3BFF)"
    )
    for blk in sorted(all_blocks, key=lambda x: -x["size"]):
        if sprite_used + blk["size"] <= sprite_room:
            sprite_lines.extend(blk["lines"])
            sprite_used += blk["size"]
            placed[blk["key"]] = "sprites"
        elif part3_used + blk["size"] <= part3_room:
            part3_extra.extend(blk["lines"])
            part3_used += blk["size"]
            placed[blk["key"]] = "part3"
        elif part1_used + blk["size"] <= part1_room:
            part1_lines.extend(blk["lines"])
            part1_used += blk["size"]
            placed[blk["key"]] = "part1"
        else:
            placed[blk["key"]] = "part2"
    sprite_lines.append("sprites_end:")

    # Part 2 data: solid tables ($80-$FF only: 256 bytes instead of 512!), terrain chars,
    # PCB interior tables, big font, props, intros, bosses, stages
    data: list[str] = []
    data.append(
        "; ---- solid rows of characters $80-$FF (first row, last row; 8 = non-solid)"
    )
    solid_lo = [8] * 128
    solid_hi = [0] * 128
    for c, (lo, hi) in solid.items():
        if c >= 0x80:
            solid_lo[c - 0x80] = lo
            solid_hi[c - 0x80] = hi
    data.append("solid_lo_init:")
    data.extend(byte_lines(solid_lo))
    data.append("solid_hi_init:")
    data.extend(byte_lines(solid_hi))

    data.append("; ---- terrain characters $80-$BF, restored after a boss borrows them")
    data.append("terrain_chars:")
    data.extend(byte_lines(charset[0x80 * 8 : 0xC0 * 8]))

    data.append(
        "; ---- deterministic horizontally cohesive motherboard PCB interior strips"
    )
    data.append(
        "pcb_row1: BYTE " + ",".join(hex2(char_name[n]) for n in PCB_ROW1_NAMES)
    )
    data.append(
        "pcb_row2: BYTE " + ",".join(hex2(char_name[n]) for n in PCB_ROW2_NAMES)
    )
    data.append(
        "pcb_row3: BYTE " + ",".join(hex2(char_name[n]) for n in PCB_ROW3_NAMES)
    )

    data.append(
        "; ---- the 5x7 font for big text: seven rows, each a table by screen code"
    )
    big_rows = [[0] * 64 for _ in range(7)]
    for ch, obj in web["fontSmall"].items():
        sc = screen_code(ch)
        if sc >= 64:
            continue
        bm = Bm.from_json(obj)
        for y in range(7):
            v = 0
            for x in range(5):
                v = (v << 1) | (1 if bm.get(x, y) else 0)
            big_rows[y][sc] = v
    for y, row in enumerate(big_rows):
        data.append(f"big_font{y}:")
        data.extend(byte_lines(row))
    data.append("big_rows_lo: BYTE " + ",".join(f"<big_font{y}" for y in range(7)))
    data.append("big_rows_hi: BYTE " + ",".join(f">big_font{y}" for y in range(7)))

    data.append("; ---- remaining retro computers, peripherals & stage CPU intros")
    for blk in all_blocks:
        if placed[blk["key"]] == "part2":
            data.extend(blk["lines"])

    data.append("prop_cols:   BYTE " + ",".join(str(p["cols"]) for p in props))
    data.append("prop_rows:   BYTE " + ",".join(str(p["rows"]) for p in props))
    data.append("prop_nchars: BYTE " + ",".join(str(len(p["chars"])) for p in props))
    for part in ("chars", "map", "cram", "tops"):
        data.append(
            f"prop_{part}_lo: BYTE "
            + ",".join(f"<prop{i}_{part}" for i in range(len(props)))
        )
        data.append(
            f"prop_{part}_hi: BYTE "
            + ",".join(f">prop{i}_{part}" for i in range(len(props)))
        )

    data.append("intro_cols:   BYTE " + ",".join(str(p["cols"]) for p in intros))
    data.append("intro_rows:   BYTE " + ",".join(str(p["rows"]) for p in intros))
    data.append("intro_nchars: BYTE " + ",".join(str(len(p["chars"])) for p in intros))
    for part in ("chars", "map", "cram", "text"):
        data.append(
            f"intro_{part}_lo: BYTE "
            + ",".join(f"<intro{i}_{part}" for i in range(len(intros)))
        )
        data.append(
            f"intro_{part}_hi: BYTE "
            + ",".join(f">intro{i}_{part}" for i in range(len(intros)))
        )

    data.append("; ---- the bosses: characters, map, colour RAM, colours and eye/guns")
    for b in bosses:
        bbytes = []
        for t in b["chars"]:
            for y in range(8):
                bbytes.append(
                    (t[y][0] << 6) | (t[y][1] << 4) | (t[y][2] << 2) | t[y][3]
                )
        data.append(
            f"boss{b['index']}_chars:   ; {b['name']}: {len(b['chars'])} chars ({b['animCount']} anim), {b['cols']}x{b['rows']}"
        )
        data.extend(byte_lines(bbytes))
        data.append(f"boss{b['index']}_map:")
        data.extend(byte_lines(b["map"], b["cols"]))
        data.append(f"boss{b['index']}_cram:")
        data.extend(byte_lines([c | 8 for c in b["cram"]], b["cols"]))
        data.append(f"boss{b['index']}_solid_lo:")
        data.extend(byte_lines([s[0] for s in b["solid"]]))
        data.append(f"boss{b['index']}_solid_hi:")
        data.extend(byte_lines([s[1] for s in b["solid"]]))

    for part in ("chars", "map", "cram", "solid_lo", "solid_hi"):
        data.append(
            f"boss_{part}_lo: BYTE "
            + ",".join(f"<boss{b['index']}_{part}" for b in bosses)
        )
        data.append(
            f"boss_{part}_hi: BYTE "
            + ",".join(f">boss{b['index']}_{part}" for b in bosses)
        )
    data.append("boss_nchars: BYTE " + ",".join(str(len(b["chars"])) for b in bosses))

    data.append("; ---- dim backdrop assembly fragments around each boss")
    for i, S in enumerate(web["stages"]):
        abytes = []
        for item in S["asm"]:
            abytes.extend([item["row"], item["col"]])
            for ch in item["text"].upper():
                abytes.append(screen_code(ch))
            abytes.append(0)
        abytes.append(0xFF)
        data.append(f"boss{i}_asm:   ; {S['name']} ({S['bossName']})")
        data.extend(byte_lines(abytes))
    data.append("boss_asm_lo: BYTE " + ",".join(f"<boss{i}_asm" for i in range(5)))
    data.append("boss_asm_hi: BYTE " + ",".join(f">boss{i}_asm" for i in range(5)))
    data.append("boss_cols:   BYTE " + ",".join(str(b["cols"]) for b in bosses))
    data.append("boss_rows:   BYTE " + ",".join(str(b["rows"]) for b in bosses))
    data.append("boss_d022:   BYTE " + ",".join(str(b["d2"]) for b in bosses))
    data.append("boss_d023:   BYTE " + ",".join(str(b["d3"]) for b in bosses))
    data.append("boss_core_x: BYTE " + ",".join(str(b["core"]["x"]) for b in bosses))
    data.append("boss_core_y: BYTE " + ",".join(str(b["core"]["y"]) for b in bosses))
    data.append(
        "boss_core_w: BYTE " + ",".join(str(b["coreSize"]["w"]) for b in bosses)
    )
    data.append(
        "boss_core_h: BYTE " + ",".join(str(b["coreSize"]["h"]) for b in bosses)
    )
    data.append("boss_gun0_x: BYTE " + ",".join(str(b["guns"][0]["x"]) for b in bosses))
    data.append("boss_gun0_y: BYTE " + ",".join(str(b["guns"][0]["y"]) for b in bosses))
    data.append("boss_gun1_x: BYTE " + ",".join(str(b["guns"][1]["x"]) for b in bosses))
    data.append("boss_gun1_y: BYTE " + ",".join(str(b["guns"][1]["y"]) for b in bosses))

    boss_anim_lines = ["; ---- centipede leg animation frames & tables (Part 3)"]
    for b in bosses:
        target = data if b["index"] < 4 else boss_anim_lines
        for f in range(1, 4):
            fb = []
            for t in b["animFrames"][f]:
                for y in range(8):
                    fb.append(
                        (t[y][0] << 6) | (t[y][1] << 4) | (t[y][2] << 2) | t[y][3]
                    )
            target.append(
                f"boss{b['index']}_anim{f}:   ; {b['name']} frame {f} ({b['animCount']} chars)"
            )
            target.extend(byte_lines(fb))
    boss_anim_lines.append(
        "boss_anim_bytes: BYTE " + ",".join(str(b["animCount"] * 8) for b in bosses)
    )
    anim_labels = [
        lbl
        for b in bosses
        for lbl in (
            f"boss{b['index']}_chars",
            f"boss{b['index']}_anim1",
            f"boss{b['index']}_anim2",
            f"boss{b['index']}_anim3",
        )
    ]
    boss_anim_lines.append(
        "boss_anim_lo: BYTE " + ",".join(f"<{l}" for l in anim_labels)
    )
    boss_anim_lines.append(
        "boss_anim_hi: BYTE " + ",".join(f">{l}" for l in anim_labels)
    )

    data.append(
        "; ---- stages: 8x8-aligned runs [f_style<<4|floor_rows, c_style<<4|ceil_rows, len]"
    )
    for s in stages:
        flat_runs = [b for r in s["runs"] for b in r]
        data.append(
            f"stage{s['index']}_runs:   ; {len(s['runs'])} runs ({len(flat_runs)}B), {s['ncols']} cols, arena @{s['arenaCol']}"
        )
        data.extend(byte_lines(flat_runs, 24))
        data.append("        BYTE $FF")
        data.append(f"stage{s['index']}_props:   ; col (2B), prop_id, base_rows")
        for p in s["props"]:
            data.append(f"        WORD {p['col']}")
            data.append(f"        BYTE {p['id']},{p['base_rows']}")
        data.append("        WORD $FFFF")
        data.append(
            f"stage{s['index']}_waves:   ; scroll (2B), kind, y, count, first_spot"
        )
        for w in s["waves"]:
            data.append(f"        WORD {w['at']}")
            data.append(f"        BYTE {w['kind']},{w['y']},{w['count']},{w['aux']}")
        data.append("        WORD $FFFF")
        data.append(
            f"stage{s['index']}_spots:   ; turret & robot guard places: world x (2B), height px"
        )
        for wx, h in s["spots"]:
            data.append(f"        WORD {wx}")
            data.append(f"        BYTE {h}")

    for part in ("runs", "props", "waves", "spots"):
        data.append(
            f"stage_{part}_lo: BYTE "
            + ",".join(f"<stage{s['index']}_{part}" for s in stages)
        )
        data.append(
            f"stage_{part}_hi: BYTE "
            + ",".join(f">stage{s['index']}_{part}" for s in stages)
        )
    data.append("stage_length_lo: BYTE " + ",".join(f"<{s['length']}" for s in stages))
    data.append("stage_length_hi: BYTE " + ",".join(f">{s['length']}" for s in stages))
    data.append(
        "stage_arena_lo:  BYTE " + ",".join(f"<{s['arenaCol']}" for s in stages)
    )
    data.append(
        "stage_arena_hi:  BYTE " + ",".join(f">{s['arenaCol']}" for s in stages)
    )
    data.append(
        "; ---- stage palettes: sky, dark ($D022), mid ($D023), light (CRAM), flesh, armour, eye"
    )
    for field in ("sky", "dark", "mid", "light", "flesh", "armour", "eye"):
        data.append(f"look_{field}: BYTE " + ",".join(str(lk[field]) for lk in LOOKS))

    boss_anim_lines.extend(part3_extra)

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "gen_consts.asm").write_text("\n".join(consts) + "\n", encoding="utf-8")
    (out_dir / "gen_charset.asm").write_text(
        "\n".join(char_lines) + "\n", encoding="utf-8"
    )
    (out_dir / "gen_sprites.asm").write_text(
        "\n".join(sprite_lines) + "\n", encoding="utf-8"
    )
    (out_dir / "gen_part1.asm").write_text(
        "\n".join(part1_lines) + "\n", encoding="utf-8"
    )
    (out_dir / "gen_data.asm").write_text("\n".join(data) + "\n", encoding="utf-8")
    (out_dir / "gen_boss.asm").write_text(
        "\n".join(boss_anim_lines) + "\n", encoding="utf-8"
    )

    # Summary stats
    total_run_bytes = sum(len(s["runs"]) * 3 for s in stages)
    print(
        f"sprites={len(sprites)}/80 (sprite bank {sprite_used}/{sprite_room}B, part3 extra {part3_used}/{part3_room}B), "
        f"stage runs={total_run_bytes}B across 5 stages"
    )
    for s in stages:
        shrines_n = sum(1 for z in s["shrines"] if z["is_pc"])
        print(
            f"  stage {s['index']}: {s['ncols']} cols, {len(s['runs'])} runs ({len(s['runs'])*3}B), "
            f"{len(s['waves'])} waves, {len(s['spots'])} guard/turret spots, {shrines_n} PC shrines + {len(s['props'])-shrines_n} peripherals"
        )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Convert Rat72 web art & stages to C64 assembly."
    )
    parser.add_argument("outdir", nargs="?", default=str(HERE / "gen"))
    parser.add_argument(
        "--zacwalk", default=os.environ.get("ZACWALK", str(DEFAULT_ZACWALK))
    )
    parser.add_argument("--no-previews", action="store_true")
    args = parser.parse_args()

    out_dir = Path(args.outdir)
    zacwalk_dir = Path(args.zacwalk)
    web = fetch_web_data(zacwalk_dir)

    A = web["artIdx"]
    web2c64 = {
        A["BLACK"]: BLACK,
        A["WHITE"]: WHITE,
        A["RED"]: RED,
        A["CYAN"]: CYAN,
        A["PURPLE"]: PURPLE,
        A["GREEN"]: GREEN,
        A["BLUE"]: LBLUE,
        A["YELLOW"]: YELLOW,
        A["AMBER"]: ORANGE,
        A["BROWN"]: BROWN,
        A["PINK"]: LRED,
        A["DGREY"]: DGREY,
        A["GREY"]: GREY,
        A["LGREEN"]: LGREEN,
        A["LBLUE"]: LBLUE,
        A["LGREY"]: LGREY,
        A["DBLUE"]: BLUE,
        A["NAVY"]: BLUE,
        A["NIGHT"]: BLACK,
        A["BEIGE"]: LGREY,
        A["TAN"]: GREY,
        A["KHAKI"]: BROWN,
        A["DBROWN"]: BROWN,
    }

    sprites = build_sprites(web, web2c64)
    charset, char_name, solid = build_charset(web)

    char_budget = {
        "c64": 20,
        "apple2": 20,
        "ibm": 20,
        "ibmat": 20,
        "amstrad": 19,
        "tandy1000": 19,
        "amiga500": 19,
        "clone286": 19,
        "spectrum": 16,
        "macintosh": 16,
    }
    props = [
        convert_hardware(
            kind,
            web["hardware"][kind],
            web["hwPalette"],
            max_chars=char_budget.get(kind, 12),
            bottom_align=True,
            max_h=48,
        )
        for kind in web["propKinds"]
    ]
    intros = [
        {
            "index": i,
            **convert_hardware(
                S["cpuSprite"],
                web["hardware"][S["cpuSprite"]],
                web["hwPalette"],
                max_chars=15,
                bottom_align=False,
                max_h=48,
            ),
        }
        for i, S in enumerate(web["stages"])
    ]
    bosses = [convert_boss(S, web, web2c64) for S in web["stages"]]
    stages = [convert_stage(S, props) for S in web["stages"]]

    emit_asm(
        out_dir, web, charset, char_name, solid, sprites, props, intros, bosses, stages
    )
    if not args.no_previews:
        save_previews(
            out_dir, charset, char_name, sprites, props, intros, bosses, stages
        )


if __name__ == "__main__":
    main()
