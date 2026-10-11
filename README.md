# 64Ready

Learn about the Commodore 64 by coding in BASIC and 6502 assembler. A C64
emulator written from scratch in JavaScript, wrapped in a site that explains the
machine it is emulating.

Canonical site: [64ready.com](https://64ready.com).

![64ready.com](screenshot.png)

The Google Cloud project is **64Ready**, ID `c64ready`. The local folder is
`64ready`; the upstream is [ZacWalk/64ready](https://github.com/ZacWalk/64ready).
Keep `turbo8bit.com` and both
domains' `www` mappings/DNS active: legacy and `www` page URLs permanently
redirect to the same path and query on `64ready.com`.
The old `turbo8bit` Google project is retained for rollback and its CRT bucket;
normal web deployments use `c64ready`.

## Pages

| Route | What it does |
|-------|--------------|
| `/` | Emulator — one C64 with four modes: BASIC lessons and samples, ASSEMBLY (assemble, run and single-step 6502), GAMES (five complete games with their source: a fixed-screen shooter, a cave digger, a side-scrolling obstacle runner, a martial arts duel and a side-scrolling shooter) and LOAD (your own disks, tapes, programs and cartridges). `/asm` and `/games` serve crawlable entry pages that open the emulator directly in ASSEMBLY and GAMES modes |
| `/hardware` | Bus simulator — replays real bus traffic recorded from the emulator (boot, keyboard scan, VIC-II fetches, SID writes), plus a chip reference |
| `/memmap` | Memory map explorer — see how banking maps ROM, RAM and I/O into the same 64 KB, and look up any documented location |
| `/sid` | SID player — play SID tunes (or your own `.sid`) with voice, note, oscilloscope, filter and register views, and mute/solo per voice |
| `/about` | What the site is and who made it |

These five come from `SITE_PAGES` in [web/main.py](web/main.py), which drives
the nav, while `sitemap.xml` includes them plus `/asm` and `/games`. `/robots.txt`, `/sitemap.xml`, `/health` and `/auth/*` are served
alongside them. Any other address gets a `noindex` error page in the site's
layout, showing the failure as the C64 would print it (`?FILE NOT FOUND  ERROR`)
and linking to each page.

The static-page sitemap omits modification dates rather than reporting every
page as changed each day. Stylesheet, logo, page script and demo disk URLs
carry the deployed version so cached assets cannot hide an update. Page titles
describe each emulator or learning tool, and canonical URLs, social metadata
and structured data use 64Ready consistently.

### Using the emulator

- Changing mode never reloads the page or restarts the C64. Numbered BASIC
  listings and games run on a fresh C64; typing on the screen keeps the
  machine as it is.
- **Keys: C64 | Editor** under the screen shows where typing goes. The
  joystick (arrow keys or number pad, or a gamepad) can be off or in either
  port, and a key strip presses RUN/STOP, RESTORE, the F-keys and C=.
- **Cinema** makes the screen as big as the window; **Full screen** fills the
  display. Pointing at the screen shows the **inspector**.
- **LOAD** opens disks, tapes, programs, cartridges and zips of them
  ([formats](docs/emulator.md#load)) through a virtual 1541 on drive 8 and a
  cassette deck, keeps them on a shelf in the browser, and offers the 64READY
  disk of the site's own games and samples.
- The programs teach in their comments: `== Title ==` cards and `TRY:`,
  `WATCH:` and `NOTE:` callouts. The explain line under each editor describes
  the instruction, keyword or address under the pointer.
- Each editor's **File** menu opens and saves source or a `.prg`, and copies a
  share link that carries the whole program. Edits are kept as a draft in the
  browser. Drafts cannot cross domains, so use File or a share link to move
  old-domain drafts; the legacy-domain redirects keep shared fragments.
- Sound starts muted. If an audio device or song cannot be opened, the controls
  stay consistent with the actual playback state and show an error.

Modes, keys, LOAD, the disk drive and the teaching-comment convention are
described in [docs/emulator.md](docs/emulator.md).

The Memory explorer follows all 32 CPU/cartridge banking configurations,
including unmapped Ultimax regions. **Find** takes a label (`EXTCOL`), a hex
address (`$D020`) or a decimal one (`53280`). Each row's documented locations
are one tab stop that the arrow keys move through; keys **1**, **2** and **3**
toggle LORAM, HIRAM and CHAREN. On a phone the table fits the screen, and the
details stay in view below it once something is chosen.
Decorative 3D chips pause offscreen and respect reduced-motion preferences. The
bus diagram is laid out to the size it is shown at, and drops its moving signals
under reduced motion.

Memory annotations are generated from the OCR-derived
[memory-map.txt](memory-map.txt) by [parse_memmap.py](tools/parse_memmap.py).
The parser validates address ranges and decimal/hex agreement. Ambiguous
headers are reported and omitted rather than assigned guessed addresses;
the source still has unresolved JMPER and MEMSIZ headers.

## Quick start

Requires Python 3.13 (production runs App Engine's `python313` runtime) and
PowerShell.

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r web\requirements.txt
pip install pytest py_mini_racer pillow resvg-py

.\dd.ps1 run     # http://localhost:8082
```

`dd.ps1` is the entry point for everything:

| Command | Description |
|---------|-------------|
| `.\dd.ps1 run` | Local dev server on http://localhost:8082 |
| `.\dd.ps1 test` | Run the test suite (pytest) |
| `.\dd.ps1 format` | Format Python with Black (`--check` or `-Check` reports instead of rewriting) |
| `.\dd.ps1 gen` | Regenerate the favicons and social image from the logo (`web/static/icons/logo.svg`), and the 64READY demo disk from the games and BASIC samples |
| `.\dd.ps1 crt` | Publish CRT cartridge files to Cloud Storage |
| `.\dd.ps1 deploy` | Deploy to Google App Engine (`-NoPromote`, `-Version <ver>`) |
| `.\dd.ps1 help` | Show all commands |

Sign-in and session cookies need secrets. Copy `web/secrets.example.yaml` to
`web/secrets.yaml` and fill it in — the file is git-ignored, `app.yaml` pulls it
in via `includes:`, and `deploy` refuses to run without it.

Deployments are hard-pinned to `c64ready` in `europe-west1`. The optional CRT
publisher still uses the existing `gs://turbo8bit-crt` bucket in the old
`turbo8bit` project; it is not a dependency of the public web app. Retain that
bucket until its contents and publishing URLs are deliberately migrated.

## Emulator architecture

```
C64Emulator (emulator.js)          SIDPlayer (sid-player.js)
  canvas + Web Audio + keyboard      Web Audio + tune visualisation
                    └────────┬────────┘
                             ▼
                  C64Machine (machine.js)
                  the bus: read(addr) / write(addr, val)
    ├── MOS6510      6502/6510 CPU with per-instruction cycle counts
    ├── VIC-II       scanline renderer, all 5 display modes, sprites
    ├── SID          MOS6581/MOS8580 with DAC, filter and ADSR modelling
    ├── CIA1/CIA2    timers, IRQ/NMI lines, keyboard matrix, joysticks
    ├── 64KB RAM     with $01 banking
    └── ROM/IO       BASIC $A000, KERNAL $E000, Char ROM, I/O $D000-$DFFF
```

Everything the CPU touches goes through `C64Machine.read`/`.write`, so banking,
I/O and cartridge mapping are decided in exactly one place.
Physical RAM is separate from I/O registers and color RAM, so storing beneath
banked-out I/O does not change the hardware. Debugger memory views use `peek`
to preserve read-sensitive interrupt and collision latches.

### Modules

| Module | Purpose |
|--------|---------|
| `emulator.js` | `C64Emulator` — canvas rendering, Web Audio, keyboard, joysticks and gamepads. The machine behind `/` |
| `audio-worklet.js` | AudioWorklet processor streaming real-time SID samples off the main thread |
| `sid-player.js` | `SIDPlayer` and PSID/RSID parsing. Entry point for `/sid` |
| `machine.js` | `C64Machine` — the bus, banking, CIA timers, keyboard matrix, frame loop |
| `mos6510.js` | The CPU. All 256 opcodes including the undocumented ones |
| `vic-ii.js` | Scanline graphics renderer and sprites |
| `sid.js` | SID chip, DAC modelling and resampling |
| `voice.js` / `filter.js` | Oscillators, ADSR envelopes, and the 6581/8580 filters |
| `psid-driver.js` | The small 6502 driver that runs a SID tune's init/play routines |
| `cartridge.js` | CRT format and bank switching |
| `virtual-drive.js` | Drive 8: a 1541 emulated at the KERNAL's serial-bus level |
| `disk-formats.js` | LNX, zipcode and G64 disks converted to D64 |
| `datasette.js` | The cassette deck: `.tap` pulses, motor and PLAY |
| `disk-image.js` | D64 and T64 images: directory, files, BAM and the `LOAD"$"` listing |
| `archive.js` | Reads `.zip` files |
| `assembler.js` | 6502 assembler and disassembler |
| `basic-tokenizer.js` | BASIC V2 tokenizer and syntax highlighting |
| `comment-concepts.js` | The teaching-comment convention, as the editor reads it |
| `debugger.js` | Stepping, breakpoints and memory inspection |
| `editor.js` | Syntax-highlighted code editor with teaching-comment cards and the explain line |
| `roms.js` | BASIC, KERNAL and character ROM data |

Page tools outside the emulator folder build on it without changing it:

| Module | Purpose |
|--------|---------|
| `lab/emulator-boot.js`, `lab/emulator-page.js` | The emulator page bootstrap and composition root: makes the C64 and its drive, and each mode's controller when it is first shown |
| `lab/mode-router.js` | The mode in the address's fragment |
| `lab/basic-mode.js`, `lab/asm-mode.js`, `lab/load-mode.js` | The modes; GAMES is the ASSEMBLY controller with its own library and options |
| `lab/input-controls.js` | Where typing goes, joystick ports, the key strip and gamepads |
| `lab/media-shelf.js` | LOAD's shelf of files, in IndexedDB |
| `lab/code-explain.js`, `lab/code-help.js` | The editors' explain line |
| `lab/screen-tools.js` | Pause, turbo, CRT, snapshot, cinema, full screen, paste, and the screen inspector |
| `lab/monitor-dock.js`, `lab/memory-viewer.js` | The docked debugger/monitor panel and live hex dump |
| `lab/program-files.js`, `lab/files.js` | File menu, drafts and share links |
| `lab/basic-monitor.js` | Reads BASIC's state from memory: running line, variables, arrays, memory layout |
| `lab/program-view.js` | BASIC mode's live program view and line profiler |
| `bus-trace.js`, `hardware-page.js`, `sid-page.js`, `sid-chip3d.js` | Bus trace recorder and page controllers/3D chips for `/hardware` and `/sid` |

The assembler accepts labels with or without a colon (in column one), `ORG` or
`*=`, `NAME = value` / `EQU` constants, expressions with `$hex`, `%binary`,
`'c'`, `*` (current address), `+ - * /`, parentheses and `<`/`>` byte selection,
and `BYTE`/`WORD`/`TEXT`/`ASCIIZ` data (also as `.byte` or ACME's `!byte`).
Quoted text is stored as PETSCII as typed on a C64.

The games in `web/static/games/` are one self-contained `.asm` file each,
listed in its `index.json` along with the text of their tiles and captions. They
share a shape, so reading one helps with the rest: code from `$0810`
(`SYS 2064`), the ROM font copied to `$3800` with the game's own characters
after it, a raster interrupt that paces a main loop at 50 frames a second, a table-driven sound effects player (Shigeru, Karaja and Rockfall play
three-voice title themes and calm, smoothly fading start tunes with PWM and
6581 filtering before handing all three SID voices to gameplay sound effects,
while Nishikado stays minimal with sound effects and a filtered four-note march), and
the settings to play with as constants at the top. The comments at the top of each file explain what to
look for and what to try changing. Rat72 is the exception: it is built from
parts and the web game's art by [tools/rat72](tools/rat72/README.md), uses all 64K
with the ROMs switched out, and plays turbo-sid music on an 8580 from a CIA
timer.

## What the emulator covers

**CPU** — all 151 documented opcodes plus the undocumented ones (LAX, SAX, DCP,
ISB, SLO, RLA, SRE, RRA, ANC, ALR, ARR, SBX, LXA, LAS, ANE, SHA/SHX/SHY/TAS and
the JAM opcodes), with per-instruction cycle counts including page-crossing
penalties, BCD arithmetic, and the `JMP ($xxFF)` page-wrap bug.

**VIC-II** — rendered a scanline at a time, so raster interrupts can change
registers mid-frame and split-screen effects work. Text rows follow the chip's
own row counters: a row starts on its Bad Line, keeps the screen codes fetched
there for its eight lines, and the VIC idles between rows, so changing YSCROLL
partway down the screen (status panels, FLD) shows the rows a real C64 does.
All five display modes (standard and multicolor character, standard and
multicolor bitmap, extended background colour), 8 hardware sprites with
multicolor, X/Y expansion, priority and collision latches, plus smooth
scrolling, 24-row and 38-column border masking, screen blanking with DEN, VIC
bank selection and Bad Line CPU stalling. The border hides sprites without
stopping their collisions, and unconnected register bits read as 1 (so
`PEEK(53280)` is 254 after start-up, as on a real C64).

**SID** — 6581 and 8580 waveform generation with combined-waveform tables and
noise-register writeback, ADSR envelopes (including the 8-bit counter wrap some
players trip), ring modulation and oscillator sync, and non-linear waveform and
envelope DACs. The filter, mixer and DC levels follow reSID 0.16's linear model:
each chip's measured cutoff curve, resonance that peaks at the cutoff without
cutting the passband, and the 6581's DC offsets, which are what make
volume-register (`$D418`) samples audible. The C64's output stage follows, then
a two-stage windowed-sinc resampler brings the 1 MHz stream to the audio rate
without folding ultrasonic harmonics back into it, and a soft limiter catches
rare peaks. libsidplayfp's non-linear 6581 op-amp filter is not modelled.
Register writes are timestamped by CPU cycle and applied at the right point in
the sample stream.
Both audio frontends consume interleaved machine frames. The SID player retains
unused frame samples between output requests, and validates tune metadata,
payload bounds and driver relocation space before replacing the current tune.

**CIA** — Timer A/B on both chips in one-shot and continuous modes, Timer B
counting Timer A underflows, IRQ from CIA1 and NMI from CIA2 (used by digi
playback), the time-of-day clocks and their alarms, the 8×8 keyboard matrix
scanned in both directions, and two joysticks.

**Cartridges** — the CRT container format (CCS64/VICE), with bank switching
through the `$DE00-$DFFF` I/O window for the common hardware types (Normal,
Ocean, Action Replay, Final Cartridge III, EasyFlash and others) and EXROM/GAME
line handling for 8K, 16K and Ultimax modes. The freezer cartridges have their
RAM and control registers, but there is no freeze button to press.

**Disk drive** — a 1541 on drive 8, emulated at the KERNAL's serial-bus level:
`LOAD`, `SAVE`, files, the directory and the command channel work, with the
1541's own messages, on D64 (35, 40 or 42 tracks) and read-only D71, D81 and T64
images. LNX, zipcode and unprotected G64 disks are converted to D64. The
drive's own 6502 is not emulated, so fastloaders do not work.

**Cassette deck** — `.tap` recordings are played pulse by pulse into CIA 1, so
the KERNAL and tape turbo loaders read them with their own code.

Timing is accurate per instruction rather than per cycle: the CPU runs whole
instructions and the VIC-II steals a flat 40 cycles on a Bad Line, so effects
that depend on sub-instruction bus timing or sprite DMA will not be exact. Each
line is drawn from the registers as they stand halfway along it, so a write in
the middle of a line shows on the whole line or none of it.

## Testing

Tests run the emulator's JavaScript inside Python using
[py_mini_racer](https://github.com/bpcreech/PyMiniRacer), so the CPU, SID, VIC-II
and cartridge code are all covered without a browser.

```powershell
.\dd.ps1 test
```

Some cartridge tests skip unless the matching CRT dump is present locally — CRT
files live in Cloud Storage rather than in the repo.

Current baseline: **962 passed, 25 skipped, 0 failed** (987 collected), with no
unchecked boolean-return test warnings.

The suite also covers browser-wrapper audio/input/lifecycle behavior using
small DOM and Web Audio substitutes, fresh-boot loading against the real
machine, sample-selection races, SID page error/retry paths, and Flask routes.
Every BASIC sample is run on the emulated C64 and must finish without a BASIC
error, and must have a description; every game must assemble, take over the
interrupt, and still be running after fire starts it; the program view's
decoding is checked against what BASIC's own `PRINT` shows; and the hardware
page's traces are checked against what the KERNAL really does. The disk drive
is driven through the real KERNAL, and the published 64READY disk must match
its generator and start a game from its menu.
These tests need no browser or extra frontend dependencies. Real-browser checks
remain important for native keyboard/undo behavior and responsive layout.
When changing the emulator layout, check a 300-line program at desktop and
phone widths: the editor should scroll internally rather than stretch the page
to the source's height.
Check validation feedback too: wrapped mobile controls must not clip the status
row below the code area.

## License

MIT
