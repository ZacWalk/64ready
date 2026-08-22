# ZZ build

The sources and tools for ZZ, the Games page's C64 version of the zacwalk.com shooter. The
result is one file, [web/static/games/zz1.asm](../../web/static/games/zz1.asm).
[ENGINE.md](ENGINE.md) explains how the game works.

Needs Node.js 20 or later. From the repository root:

```powershell
node tools\zz\build.mjs                  # assemble the parts into web\static\games\zz1.asm
node tools\zz\build.mjs --convert        # first draw gen\ afresh from the web game
node tools\zz\c64run.mjs web\static\games\zz1.asm tools\zz\play.json out   # play it headless
```

- Edit the `zz_*.asm` parts, not `zz1.asm`: `build.mjs` joins them, assembles them with the
  site's assembler, maps any errors back to the parts and writes `zz1.asm` only if it assembles.
- `--convert` runs `convert.mjs`, which draws the characters, sprites, stages and bosses with the
  web game's own `art.js` and `stage.js`, from the zacwalk repository next to this one (or the
  path in `ZACWALK`). `gen\` is kept in the repository, so a plain build does not need it.
- `music_a000.asm` is turbo-sid's ZacWalk build for `$A000`. To remake it, in turbo-sid run
  `python tools/mid2sid.py zacwalk --org $A000`, then here
  `node tools\zz\prg2asm.mjs <turbo-sid>\sid\ZacWalk.prg`, then build turbo-sid again without
  `--org` to put back the `$1000` files the website uses.
- `c64run.mjs` runs the game on the site's emulator with a script of joystick moves, saves
  screenshots and reports; its options are listed at the top of the file. `play.json` lets an
  autopilot play through every stage (with lives topped up); `bench.json` measures how many
  frames each update takes.
