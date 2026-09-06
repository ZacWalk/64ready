# Rat72 build

The sources and tools for Rat72, the C64 version of the zacwalk.com shooter, one of 64Ready's
games. The result is one file, [web/static/games/rat72.asm](../../web/static/games/rat72.asm).
[ENGINE.md](ENGINE.md) explains how the game works.

Needs Node.js 20 or later. From the repository root:

```powershell
node tools\rat72\build.mjs               # assemble the parts into web\static\games\rat72.asm
node tools\rat72\build.mjs --convert     # first draw gen\ afresh from the web game
node tools\rat72\c64run.mjs web\static\games\rat72.asm tools\rat72\play.json out   # play it headless
```

- Edit the `rat72_*.asm` parts, not `rat72.asm`: `build.mjs` joins them, assembles them with the
  site's assembler, maps any errors back to the parts and writes `rat72.asm` only if it assembles.
- `--convert` runs `convert.py` (Python 3), which extracts the web game's `art.js`, `stage.js`,
  and `hardware.js` from the zacwalk repository next to this one (or the path in `ZACWALK`),
  aligns each stage cleanly to the C64's 8x8 character grid with circuit-board/cable terrain and
  guarded ground-level retro-computer shrines, and writes `gen/` plus preview sheets. `gen/` is
  kept in the repository, so a plain build does not need it.
- `music_a000.asm` is turbo-sid's ZacWalk build for `$A000`. To remake it, in turbo-sid run
  `python tools/mid2sid.py zacwalk --org $A000`, then here
  `node tools\rat72\prg2asm.mjs <turbo-sid>\sid\ZacWalk.prg`, then build turbo-sid again without
  `--org` to put back the `$1000` files the website uses.
- `c64run.mjs` runs the game on the site's emulator with a script of joystick moves, saves
  screenshots and reports; its options are listed at the top of the file. `play.json` lets an
  autopilot play through every stage (with lives topped up); `bench.json` measures how many
  frames each update takes.
