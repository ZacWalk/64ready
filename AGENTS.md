# Agent instructions

**64Ready** — a Flask site on Google App Engine that teaches the Commodore 64,
built around a C64 emulator written from scratch in JavaScript. Hosted at
64ready.com. The Google Cloud display name is `64Ready`; the project ID is
`c64ready`. The local folder is `turbo8bit`; the upstream is `ZacWalk/64ready`. Keep legacy
`turbo8bit.com` mappings/DNS for permanent redirects.

Prioritise **theory building** and **design for change**: the code should leave a
clear, shared mental model for the next human or agent to read it.

See [README.md](README.md) for the feature list, module table and setup. This
file covers what is *not* obvious from reading the code.

## Tech stack

- **Backend**: Python 3.13 (App Engine's `python313` runtime), Flask, App Engine Standard
- **Frontend**: vanilla ES6 modules, no build step, no framework, no bundler
- **Tests**: pytest driving the emulator's JavaScript through py_mini_racer

There is deliberately no npm, no transpiler and no build artifact — the browser
loads the modules exactly as they are written on disk. Three third-party
resources are loaded from the network and that is the whole list: Three.js (via
an import map in `hardware.html` and `sid.html`), Google Sign-In, and two Google
Fonts. Keep it that way.

## Commands

```powershell
.\dd.ps1 run             # dev server on http://localhost:8082
.\dd.ps1 test            # pytest suite (emulator, SID, disk, lab UI, web routes)
.\dd.ps1 format          # Black (--check or -Check to report without rewriting)
.\dd.ps1 deploy          # App Engine (project is hard-pinned inside dd.ps1)
.\dd.ps1 gen             # regenerate favicons + OG image + the 64READY demo disk
.\dd.ps1 crt             # publish CRT cartridges to Cloud Storage
```

Skipped cases are cartridge tests without local dumps at the fixture paths, plus
virtual-drive tests that load real disks from `C:\collection\retro\c64` when
present. Investigate unexpected drops in test collection or new skips.

## Layout

```
dd.ps1                        # the only entry point for run/test/deploy/gen/crt/format
memory-map.txt                # source data for tools/parse_memmap.py
docs/emulator.md              # the emulator page in depth: modes, keys, LOAD, the
                              # drive, the teaching-comment convention
web/
  main.py                     # routes, SEO, Google auth, SITE_PAGES
  app.yaml                    # App Engine config; includes the git-ignored secrets.yaml.
                              # / reads the static/*/index.json libraries in Python
                              # and embeds them in the page: the python3 runtime
                              # lets the app read static files too (gcloud
                              # rejects application_readable)
  templates/                  # base.html shell + one template per route;
                              # emulator.html is the whole emulator page,
                              # all four modes
  static/
    css/style.css             # every style on the site, single file
    icons/                    # logo.svg, drawn by hand; tools/gen_favicons.py
                              # renders the favicons and the OG image from it
    basic/  assembly/         # sample programs + index.json manifests
                              # (descriptions, topics); progressive step-by-step samples
    games/                    # one complete game per .asm + index.json
                              # (the text of the game tiles; "sid": "8580"
                              # runs that game on an 8580)
    disks/64ready.d64         # built by tools/gen_demo_disk.py; do not edit
    sid/                      # .sid tunes
    js/
      examples.js             # sample picker shared by the BASIC, ASSEMBLY
                              # and GAMES modes
      hardware.js chip3d.js   # bus diagram canvas + Three.js DIP renderer
      hardware-page.js        # mounts 3D chips and pre-renders art for /hardware
      sid-page.js sid-chip3d.js # /sid player controller + decorative 3D SID chip
      bus-trace.js            # records real bus accesses for the bus diagram
      memmap.js               # memory map explorer
      memmap-data.json        # generated annotations; only /memmap loads it
      lab/                    # the emulator page: emulator-page.js (the
                              # composition root), a controller per mode,
                              # input controls, screen tools and inspector,
                              # program view, memory viewer, file menu,
                              # LOAD's shelf, the explain line and its
                              # address-help.json (tools/gen_address_help.py)
      emulator/               # the C64 emulator, its disk drive and the
                              # editor (see README for the module table)
tools/                        # gen_favicons.py, gen_demo_disk.py,
                              # gen_address_help.py, parse_memmap.py
  rat72/                      # Rat72's sources and Node build tools: edit the
                              # rat72_*.asm parts, not games/rat72.asm (see its README)
tests/                        # pytest + py_mini_racer, helpers in tests/js/
```

Routes, nav labels and sitemap entries all come from `SITE_PAGES` in
[web/main.py](web/main.py) — add a page there and the nav and sitemap follow.
HTTP errors (404, 405, a 500 in production) render `templates/error.html`
through one `HTTPException` handler, which keeps the error's own headers
(`Allow` on a 405); the page overrides base.html's `indexing` block to swap
the canonical link for `noindex`.

## Emulator invariants

These are load-bearing and easy to break.

**Everything goes through the bus.** `C64Machine.read(addr)` / `.write(addr, val)`
is the single place banking, I/O and cartridge mapping are decided. Indexing
`machine.ram` directly bypasses banking and makes ROM and I/O look like zeroed
RAM (`$E5CD: 00 BRK` instead of real KERNAL code).

**Display reads use `peek()`, not `read()`.** A real read has side effects: it
clears the sprite collision latches and the CIA interrupt registers, and can
bank-switch a cartridge. `machine.peek(addr)` makes the same banking decision
without them, and is what disassembly, hex dumps and step-over detection must
use — otherwise inspecting memory silently eats the running program's pending
interrupts.

**RAM is not a register mirror.** `machine.ram` holds physical RAM, including
the RAM underneath I/O. VIC/CIA registers and color RAM live separately.
Use `peek()` for a banking-aware CPU view, `peekIO()` for explicit chip-state
inspection, and `writeIO()` only for host-side hardware setup independent of
CPU banking. Emulated CPU stores still go through `write()`.

**Audio flows one way.** `machine.runFrame(buf)` is the only correct audio path:
it interleaves `sid.clock()` with CPU execution once per scanline so
cycle-timestamped SID writes land in the right place, and reports the sample
count in `machine.audioSamplesGenerated`. `C64Emulator` moves those samples into
a ring buffer that Web Audio drains. `SIDPlayer` services audio requests from
complete frames using a sample FIFO, retaining the unused tail for the next
request. Initialization and visualization also clock complete buffered frames,
discarding their output when appropriate. Never clock SID again after
`runFrame(buf)`. `machine.generateAudio()` exists only for isolated tests.
Worklet delivery is request-driven even at startup; an unsolicited priming
block breaks pending-request accounting and can evict valid queued samples.

**A muted machine still needs its SID drained.** When `audioEnabled` is false
nothing clocks the SID, so `runFrame` calls `sid.applyPendingWrites()`. Without
it the write queue grows without bound.

**The SID's analog path never clips; its envelope counter must wrap.** Voices,
filter, mixer and output stage work in floating-point "voice units" (one full
voice swings 1.0, so three at volume 15 reach +-22.5), and only `softClip` at
the end of `sid.js` limits. A clamp anywhere earlier hard-clips every loud
passage. The envelope counter is the opposite: it is 8 bits on the chip, and
players rely on it wrapping 0x00<->0xff; unmasked it runs away. On a 6581 a
volume write steps the DC level (that is what plays `$D418` samples), so tests
that measure a voice should set the volume and let the step settle first.
`tests/test_sid_chip.py` checks these against real-chip behaviour.

**Two separate keyboard paths, never mixed.**
- Physical keys → `machine.setKey(row, col, pressed)`, the real 8×8 matrix. The
  KERNAL's scan routine does the PETSCII conversion, which is what makes shifted
  characters, key repeat and games that read the matrix directly all work.
- Synthetic typing → `machine.addKey(petscii)`, injected straight into the KERNAL
  buffer at `$0277`.

Driving the same keystroke through both produces duplicate characters, because
the KERNAL scan would inject the matrix key on top of the one you buffered.

**Only `updateShiftKey()` may touch matrix position [1,7].** A PC and a C64 put
SHIFT in different places: `*` is SHIFT+8 on a PC but an unshifted C64 key, while
`'` is unshifted on a PC and SHIFT+7 on a C64. So each mapping entry declares
whether it needs the C64 SHIFT on, off, or inherited from the physical key, and
one function resolves them. Letting a key press [1,7] itself desyncs the moment
two shifted keys overlap or the OS repeats a keydown.

**The KERNAL scans the matrix once per frame (~20ms).** A keypress whose down and
up both land inside one frame is invisible to it, so `C64Emulator` defers such
releases until a frame has run. Anything else that pokes the matrix needs the
same treatment.

**Key identity is physical; character mapping is logical.** Use `event.code`
to pair keydown/keyup, with `event.key` only as a fallback. Releasing Shift can
change `event.key` before the character key is released. Native page controls
must keep their keyboard events; only keys actually captured by the emulator
should have their releases consumed.

**Wait for cold boot before loading lab programs.** `whenBasicReady()` observes
the empty BASIC pointers and `READY.` screen codes after completed frames.
It is a latched fresh-boot signal, not a detector for arbitrary program
completion. Resets/cartridge changes invalidate pending requests. Assembly
Stop uses `resetToBasic()` because arbitrary code can halt the CPU or replace
banking and interrupt state; a normal RTS must not take that reset path.
Numbered BASIC editor loads also reset first. A wall-clock delay after
`pressStop()` is not a reliable way to stop code: it depends on later emulated
frames and functioning KERNAL interrupts. The screen RUN command and direct
typing deliberately retain machine state.
Page controllers clear stale debug metadata through `C64Emulator.onMachineReset`,
so cartridge resets and explicit reset buttons follow the same cleanup path.

**One page, one C64: changing mode never resets it.** `lab/emulator-page.js`
makes the one `C64Emulator` and drive, and builds each mode's controller the
first time that mode is shown; switching only changes `data-mode` on
`#emulator` (and which controller is active). Only a mode's own controls (Run,
Stop, LOAD's buttons and settings) and the Reset button may reset the machine.
`emulator.takenOver`
marks a machine that a game, a loaded program or a cartridge owns, and any
reset clears it. GAMES runs and LOAD's runs and cartridges set it; ASSEMBLY
runs and BASIC loads reset first when it is set or a cartridge is in, because
the owner may have replaced interrupts, banking and chip registers. GAMES is
the ASSEMBLY controller (`createAsmMode`) with options: its own library, a
joystick in port 2, a reset on every run and sound on run. That reset is
`resetToBasic({ fast: true })`, which boots at turbo speed without touching
the visitor's turbo setting, and it runs before the run takes its request
number, because a reset clears the debug state.

**The mode lives in the address's fragment.** `#basic`, `#asm`, `#games` and
`#load` (none is BASIC), `#games=rat72` for a program, and `#asm&z=...` for a
shared one (`lab/mode-router.js`). A program named in the address is taken
once and then dropped from it, so a reload after editing never brings back the
original. `/asm` and `/games` serve the same page opened in that mode, with
their own title and description for search; a fragment naming a mode still wins.
The router moves a `?mode=` from an older link into the fragment.

**The disk drive works at the KERNAL's level.** `VirtualDrive` takes over the
eight serial-bus routines (TALK, LISTEN, SECOND, TKSA, CIOUT, UNTLK, UNLSN,
ACPTR) through the `cpu.trap` hook in `MOS6510.step`. A trap acts only when PC
is exactly one of them and the KERNAL ROM is mapped there. It simulates the
RTS and costs 60 cycles, under one raster line, so it can never skip a line's
rendering or its raster interrupt. `attach()` refuses a KERNAL that is not the
stock one. Code that talks to the 1541's own CPU (fastloaders, `M-W`, `M-E`)
cannot work. Other load-bearing details:
- The trapped routines only OR bits into ST (`$90`).
- An OPEN's name or a command is carried out at UNLSN, or when another bus
  command interrupts; CLOSE happens at once.
- `SAVE` over an existing file discards the data and leaves 63 on the error
  channel. Writes are buffered until the file is closed, and DISK FULL leaves
  the disk unchanged.
- `machine.reset()` resets the drive to its 73 message; the disk and the trap
  stay.
- Scratching never frees a block on track 18: on a real 1541, scratching a
  DEL separator that points at the BAM corrupts it.
LOAD mode watches `drive.activity` (bytes moved) for its busy light and its
warp; `drive.ledOn` is true while a file is open.

**The cassette deck is clocked, not trapped.** `datasette.js` plays a `.tap`
into CIA 1's FLAG bit from `advanceHardware`, and only while the tape moves:
- PLAY stops at every machine reset: at READY the KERNAL starts the motor of a
  deck with PLAY down. LOAD mode presses it when the screen says PRESS PLAY.
- The tape runs on for 30 ms after the motor stops; loaders rely on it.
- `deck.loading` (warp) is false once pulses go unread, because many games
  leave the motor on while they play.

**Teaching comments only colour.** `comment-concepts.js` reads the convention
(`== Title ==` cards; `TRY:`, `WATCH:` and `NOTE:` callouts; see
[docs/emulator.md](docs/emulator.md)) and the editor paints cards on its
highlight layer. Card styles may use only colour, background and box-shadow:
anything that moves a glyph misaligns the overlay with the textarea under it.
`.cc-line` rows use a negative `margin-inline` with equal padding, so the bar
sits in the overlay's padding. A rule of `=` signs is not a heading, so
programs use `; ----` rules. In BASIC comments a decimal is an address by the
rule for code (`isCommentAddress`): the highlighter and the explain line must
agree.

**A stack change is not a subroutine return.** Both debugger controllers use
`isTopLevelRTS()` to check the fetched opcode, entry stack depth and actual
two-byte pop. TXS or an interrupt that preempts an RTS must not end stepping.
The ASSEMBLY controller additionally checks its known BASIC return address. A
program that ends with BRK is seen through a second trap on the BRK vector
(`$0316`); the KERNAL's warm start puts the vector back by itself. The traps
live at `$02A7-$02B4`, free RAM that is also a popular home for small
programs and their variables, so a program whose bytes cover them, or whose
absolute stores (indexed or not) can reach them, runs without them: it
returns straight to BASIC, and a full-speed run is then not tracked.
Entering a program mimics `SYS`: a frame can end inside the KERNAL's IRQ
handler, so `settleCpuForSys()` lets it finish and clears I and D first.
Capture the entry stack pointer only after that, as finishing a handler
moves it.

**CURLIN does not say whether BASIC is running.** It keeps the last line
after END, BREAK or an error, and reads 0 at the first READY. BASIC is at
READY while its main loop's call to INLIN is on the stack: return address
`$A485`, with INLIN's own call to read the keyboard (`$A564`) or to print
the closing RETURN (`$AADB`) just below it. There is no fixed address for
it: END, STOP and BREAK keep FOR and GOSUB frames on the stack for CONT, so
the live stack is searched. `basicActivity()` in `lab/basic-monitor.js`
encodes this, plus the few instructions between INLIN returning and direct
mode being set. The program view relies on it, and its tests step through
typed commands and a running program one instruction at a time.

**The demo disk is generated.** `tools/gen_demo_disk.py` builds
`static/disks/64ready.d64` from the games and the numbered BASIC samples, with
the site's own assembler, tokenizer and disk code run in V8. After changing a
game or a sample, rebuild it (`.\dd.ps1 gen`); a test fails while it is stale.
Its MENU must stay the first file, because LOAD mode's "Run first program"
types `LOAD"*",8,1`.

**The VIC-II draws each line once, partway along it.** `runFrame` draws a
raster line when the line reaches `LINE_DRAW_CYCLE` (36, the middle of the
40-column window), from the registers as they stand then: a write earlier in
the line shows on it, a later one from the next line. River Raid's character
set switches, written as lines end, depend on that. Every line, visible or
not, must be drawn exactly once and in order, because `renderScanline` also
steps the VIC's text row counters (VCBASE, RC, display or idle state) and, on
a Bad Line, latches the row's 40 screen codes and colours. Rows therefore
start only on Bad Lines and keep their codes for all eight lines, so a
mid-screen YSCROLL change (River Raid's status panel, FLD) shows the right
rows; idle lines show the byte at `$3FFF`. Batch-rendering a whole frame
would break every split-screen effect.

**A Bad Line stalls the CPU, not machine time.** CIA timers and the raster clock
still advance during stolen cycles. Instruction overshoot carries into the next
frame budget (`frameOvershoot`), so every frame ends at raster line 0 and the
picture shown is one whole frame. When the overshoot was dropped instead, the
end of the frame crept down the screen and tore anything that moved.
Raster timing follows the selected clock standard: PAL is 63 cycles x 312
lines, NTSC is 65 x 263. Frame budgets and raster-register reads must agree.

**Sprite collision registers `$D01E`/`$D01F` clear on read.** They are latches;
the renderer accumulates into them and `readVIC` resets them.

## Testing

Tests execute the emulator's JavaScript in Python via py_mini_racer, so no
browser is needed:

```python
from py_mini_racer import MiniRacer
ctx = MiniRacer()
ctx.eval("// JavaScript here")
```

The test harness shims a `window` object. That means browser globals in hot paths
compile and run under test while silently costing performance in the browser —
don't reach for `window` inside per-instruction or per-pixel code.

Covered: CPU instruction behaviour, C64 startup to the READY prompt, BASIC
tokenizing and execution, PSID/RSID parsing, SID register writes and audio
generation, SID chip accuracy (envelope wrap, noise revival, filter response,
mixing headroom, `$D418` samples, alias rejection), CIA timer/NMI timing, CRT
cartridge loading, D64/T64 images and the virtual drive on the real KERNAL,
the demo disk, and the mode controllers, router and input controls with small
DOM substitutes.

To verify a change that only shows up visually, drive a real browser against
`.\dd.ps1 run` and read the screen matrix out of `machine.ram[0x0400..]`. Those
are *screen codes*, not PETSCII: 1-26 are A-Z, 32 is space, 34 is `"`.

Playwright's synthetic key events are not a faithful keyboard: `keyboard.type()`
never sends the Shift keydown that a real layout needs for `*` or `"`, and
`press('8')` with Shift held still reports `key: '8'`. To exercise the real path,
dispatch `new KeyboardEvent('keydown', { key: '*' })` at the canvas while holding
Shift. Remember to reload the page after editing a module — the browser caches it.

## Conventions

- PEP 8 for Python, Black-formatted. Descriptive names over clever one-liners.
- ES6 modules with explicit imports/exports.
- **No `console.log` on normal paths.** Loading any page should leave the console
  empty, and so should ordinary interaction. `console.warn`/`console.error` are
  for genuine failures; the only informational logs left report a `.prg` or
  `.crt` being loaded, which is a deliberate user action.
- Comments say what the code cannot: an invariant, a hardware quirk, the reason
  for a constant. Not a restatement of the next line.

## UI layout

Every interactive screen is a two-panel workspace. The reference pages put
reading material below it; the emulator page's lessons live in its programs
instead, as teaching comments beside the code:

```
┌──────────────────────────┬──────────────────────────────────────┐
│  PRIMARY (50%)           │  SECONDARY (50%)                     │
│  visualisation / screen  │  controls, editor, live feedback     │
├──────────────────────────┴──────────────────────────────────────┤
│  INFORMATION SECTION — reference docs, quick-start guides       │
└─────────────────────────────────────────────────────────────────┘
```

| Route | Primary | Secondary | Below |
|-------|---------|-----------|-------|
| `/` | C64 screen, its controls, and the unified mode-responsive Monitor dock (`Off`, `BASIC`, `6510 & Memory`, `Screen`) | Mode bar, then the mode: an editor (GAMES adds the game tiles) or LOAD's drive, cartridge, shelf and machine settings | Nothing: the lessons are teaching comments |
| `/hardware` | Bus simulation canvas | Scenario controls + log | Chip reference cards |
| `/memmap` | Banking controls | Memory map table | Memory regions guide |
| `/sid` | Voice visualiser + filter | Song selector + registers | SID documentation |

`/` uses its own `.emulator` 50/50 grid (`.emu-machine` and `.emu-panel`),
with `data-mode` choosing the mode view and selected tab, and `data-monitor`
on `#screenFrame` choosing the active monitor pane (`lab/monitor-dock.js`)
from the first paint. Cinema (`.emulator.theatre`) gives the screen the whole
width and puts the panel below; widescreen full screen places the controls,
Exit button and monitor beside the 4:3 screen rather than over it. `/hardware`,
`/memmap` and `/sid` use `.workspace`. `/memmap` adds a third
`.workspace-tertiary` column for region details.

Layout classes: `.workspace`, `.workspace-primary`, `.workspace-secondary`,
`.panel-content`, `.panel-header`, `.panel-body`, `.panel-footer`,
`.info-section-below`, `.info-columns`, `.info-column`.

Panels sit side by side above 1024px and stack below it. In the stacked
emulator layout each mode links back to the screen, so running a listing need
not move the reader's viewport, and the monitor starts closed so the modes
stay near the screen.

Reading sections use the vendored `static/reading/v1.css` for grids, rules and
frames (`data-reading`). `.guide-heading` and `.info-column` supply the local
type. Prose uses the system reading face; headings, key names and examples
stay monospaced. Keep all reference text visible and in reading order as the
grid stacks.

### Design principles

1. **Consistency** — every screen follows the same pattern.
2. **Hierarchy** — interact above, read below.
3. **C64 aesthetic** — the workbench, header and footer are graphite. The
   emulated screen, SID display and chip readings carry the machine colours.
   `style.css` has three colour
   layers: `--c64-*` is the VIC-II palette, the same values as `PALETTE` in
   `vic-ii.js` (change them together); `--ui-*` are the surfaces, lines and
   text; `--tint-*` are palette hues lifted to pass WCAG AA as text on those
   surfaces. Use the tokens, not literal colours. Roles: yellow is the current
   or focused thing, light blue a selected option, green runs, red stops or
   resets, cyan titles and links. Every selected option (a toggle that is on,
   the chosen preset, scenario, song or track) uses `--selected-bg` with
   `--selected-ink`; a run or play button uses `--go-bg` and a stop button
   `--stop-bg`, each filling on hover. Labels over a group of controls inside
   a panel share one quiet style (grey, small, uppercase; see
   `.control-group h3` and friends in `style.css`). The editor's token colours are
   `--syntax-*`. The editor paints its source on a highlight layer; keep
   its cell metrics identical to the native textarea and its gutter. Forced
   colours use the native textarea text instead. The page logo, `static/icons/logo.svg`, is a hand-drawn
   vector on a transparent background. Its parachute is the C64's case badge:
   the badge's warm grey, its five stripes in order and its "64".
   `tools/gen_favicons.py` renders it onto graphite for the icons and onto the
   blue C64 screen for the social image, so regenerate them from the SVG rather than
   editing the PNGs. `raw-images/favicon.png` is the original painting the
   logo was redrawn from; nothing is generated from it.
4. **Discoverability** — reference guides are always visible, never hidden
   behind a tab. On the emulator page the lessons sit in the code beside the
   running program: step-by-step samples and teaching-comment cards.
5. **Accessible** — interactive canvases carry an `aria-label` and are focusable,
   keyboard focus is always visible via `:focus-visible`, and animation respects
   `prefers-reduced-motion`.
6. **Lightweight** — no framework and no bundler. The only third-party runtime
   code is Three.js, Google Sign-In and Google Fonts, all loaded straight from
   the network. Keep it that way.
7. **One voice in the copy** — British spelling (colour, behaviour), sentence
   case for headings and labels (panel titles stay uppercase), a space between
   a number and its unit (8 KB, 12 V, 2 ms), spaced em dashes, and curly
   quotes and apostrophes in visible text.
