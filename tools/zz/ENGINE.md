# How ZZ works

Design notes for the C64 version of the zacwalk.com shooter. For building and testing, see
[README.md](README.md).

## Sources

| File | Contents |
| --- | --- |
| `zz_head.asm` | Header comments, settings, constants, zero page and variables |
| `zz_engine.asm` | Start-up, interrupts, multiplexer, the two screens, terrain columns, character objects |
| `zz_game.asm` | Main loop, states, stages, difficulty, scrolling |
| `zz_util.asm` | Tables, random numbers, sound effects, multiply and divide, angles, the old computers |
| `zz_boss.asm` | The bosses: entry, eye, attacks, limbs, hits, dying |
| `zz_ship.asm` | Ship, shots, beam, pods, pickups, score, HUD |
| `zz_enemies.asm` | Waves, the ten enemy kinds, bullets, collisions, explosions, popups |
| `zz_text.asm` | Drawing shots, bullets and text; the cards (READY, WARNING...); high scores |
| `zz_data.asm` | Hand-written tables and texts |
| `gen/` | Made by `convert.mjs` (characters, sprites, stages, bosses) and `build.mjs` (tables, the multiplexer's setters) |
| `music_a000.asm` | turbo-sid's player and the ZacWalk tunes, built for `$A000` with zero page `$FB-$FE` |

`build.mjs` joins them in address order: part 1 from `$0810`, the characters and sprites, part 2
from `$4000`, the music at `$A000`, part 3 (the bosses) from `$C410`.

## Memory

| Range | Contents |
| --- | --- |
| `$0400` | Screen A (the HUD lives here) |
| `$0810-$1FFF` | Program, part 1 |
| `$2000-$27FF` | Characters (the bosses and old computers take some over) |
| `$2800-$3BFF` | Sprites (pointers `$A0` up) |
| `$3C00` | Screen B |
| `$4000-$9FFF` | Program, part 2, and its data |
| `$A000-$C400` | Music |
| `$C410-$CFFF` | Program, part 3 |
| `$E000-$FCFF` | Variables and tables, in the RAM under the KERNAL |

`$01 = $35`: BASIC and KERNAL out, I/O in. Interrupts come through `$FFFE` (the address is also put
in `$0314` for 64ready's test). `$D018` is `$18` for screen A, `$F8` for screen B.

## Timing

- PAL, 50 frames a second. The game uses the web game's per-frame numbers as they are, so it runs
  at 5/6 of the web game's speed, like a PAL conversion. The world scrolls a pixel every two frames.
- The main loop: `wait_frame`, `screen_work` (erase, swap, copy, draw), `read_joystick`,
  `run_state`, `build_display`, `update_hud`.
- The music plays from CIA 1's timer A, 50 times a second (19656 cycles, a PAL frame), the rate the
  ZacWalk tunes are written for; on its own timer it keeps time when the game's updates run long.
  The interrupt entry checks `$D019`: a raster interrupt goes through `irq_vec`; otherwise it is the
  CIA, which acknowledges, allows raster interrupts again (CLI), starts any tune asked for in
  `tune_req`, and calls the player.
- Raster chain: TOP at line 20 (the playfield's scroll, screen and colours; the first eight
  sprites), the multiplexer's interrupts, then the HUD at line 219 (hi-res, screen A, sprites off),
  which counts the frame and releases the main loop.
- Game logic depends only on its updates, never on frame timing or the interrupts: the only
  frame-counted things are blinking and colours. The harness's `perUpdate` mode relies on this.

## Screens

- Two screens: one is shown while the next is made from it. After each swap, `copy_step` copies two
  rows a frame from the shown screen, one character left, into the other (11 of the 16 frames
  between swaps), then the new column 39 is drawn from the stage's terrain runs.
- The swap happens when the fine scroll wraps. Colour RAM is shared, so the rows of an old computer
  or a boss (the band) are shifted at the swap; elsewhere the playfield's colour RAM is constant.
- Terrain, old computers and bosses are characters. Collisions with them use each character's
  solid rows (`solid_lo`/`solid_hi`).
- The C64 boss is hi-res: its fight switches the playfield to hi-res characters.

## Objects

- x is in 2-pixel units plus 32 (0-255 covers -64 to 446 pixels), y in pixels plus 32; both have
  fraction bytes.
- Bullets are packed: the first `bl_n` entries; one that goes is replaced by the last. Shots and
  enemies keep their places (enemies are referred to by index), but loops start below `s_top` and
  `e_top`, past the highest one there.
- `update_enemies` ends by listing the enemies there (`act_list`) with where they are and how near a
  shot or the ship must come (`act_x`, `act_y`, `act_hw`, `act_hh`, `act_rh`), and the box the
  shootable ones are in. `collide` uses only these: a shot outside the box skips the enemies.
- Shots and bullets are characters drawn over open sky only (`air`), each frame, into the shown
  screen, and taken out again (a LIFO save stack) before the screen is touched. Drawing them also
  tests the terrain: a shot or bullet over something solid goes.
- The cards (GET READY, WARNING, the boss's name and bar, game over, high scores) sit at the bottom
  of the same stack. They are drawn when they change, and while rows are copied or the screens swap;
  blinking is done in colour RAM.

## Sprites

- Everything that moves adds sprites to this frame's half of the `vs_` tables.
- `build_display` sorts them by their top line, starting from last frame's order (the same things
  add their sprites in the same order, so it is nearly sorted; `vs_order` keeps places in the half,
  and the sort's operands are patched for the half). The display list holds, for each entry, the
  sprite, the line its interrupt comes and the line its hardware sprite is free from.
- Entry n uses hardware sprite n AND 7. The first eight are set at the top of the screen
  (`set_eight`); each later one waits until the sprite before it in that hardware sprite has been
  drawn. One that cannot be free in time is left out for the frame.
- `gen/gen_mux.asm` has a setter for each hardware sprite, reading the sprite through its index.
  Multicolour and expansion are written only when they change for that hardware sprite.
- A boss's limb is a chain of balls 7 pixels apart; sprites hold two balls each, drawn at 16
  angles, which halves the limb's sprites. The limbs are worked out every other frame.

## Speed

Measured with the harness (`cprof`), playing the same game whatever the speed (`perUpdate`). Stage
play takes about 1.03 frames per update, with 9% of updates over a frame. Boss fights take about
1.08, with about half over a frame: they have the most shots, bullets and sprites. Per frame and
thing:

| Thing | Cycles |
| --- | --- |
| Sprite (add, sort, display list, interrupt) | about 330 |
| Shot (move, collide, draw, erase) | about 400 |
| Bullet (move, collide, draw, erase) | about 400 |
| Music player | about 1000 a call, once a frame |

## Lessons

- Labels are not case-sensitive: the states' routines are `do_*` and their numbers `ST_*`.
- `centred_xy` returns the sprite's x in X; `kill_enemy`, `damage_enemy` and `burst` use t0-t9.
- Call the player's sound effects through `sfx_play`, which keeps X and Y.
- The assembler's `<` and `>` must lead the whole expression: write `#>(COLORS-SCREEN_A)`.
- `fixbranch.mjs file line...` rewrites branches that are out of range; `build.mjs` maps assembly
  errors back to the part files.
