# How Rat72 works

Design notes for the C64 version of the zacwalk.com shooter. For building and testing, see
[README.md](README.md).

## Sources

| File | Contents |
| --- | --- |
| `rat72_head.asm` | Header comments, settings, constants, zero page and variables |
| `rat72_engine.asm` | Start-up, interrupts, multiplexer, the two screens, terrain columns, character objects |
| `rat72_game.asm` | Main loop, states, stages, difficulty, scrolling |
| `rat72_util.asm` | Tables, random numbers, sound effects, multiply and divide, angles, the old computers |
| `rat72_boss.asm` | The bosses: entry, eye, centipede leg animation, walking steps, attacks, hits, dying |
| `rat72_ship.asm` | Ship, shots, beam, pods, pickups, score, HUD |
| `rat72_enemies.asm` | Waves, the ten enemy kinds, bullets, collisions, explosions, popups |
| `rat72_text.asm` | Drawing shots, bullets and text; the cards (READY, WARNING...); high scores |
| `rat72_data.asm` | Hand-written tables and texts |
| `gen/` | Made by `convert.py` (8x8-aligned circuit/shrine tileset, sprites, stages, bosses) and `build.mjs` (tables, multiplexer setters) |
| `music_a000.asm` | turbo-sid's player and the ZacWalk tunes, built for `$A000` with zero page `$FB-$FE` |

`build.mjs` joins them in address order: part 1 from `$0810` (plus packed prop/intro tables in
`gen_part1.asm`), the characters and sprites (with packed prop tables in `$3500-$3BFF`), part 2
from `$4000`, the music at `$A000`, and part 3 (the bosses and packed tables) from `$C480`.

## Memory

| Range | Contents |
| --- | --- |
| `$0400` | Screen A (the HUD lives on rows 22-24; row 21 stays blank black) |
| `$0810-$1FFF` | Program, part 1 + packed hardware prop/intro tables (`gen_part1.asm`) |
| `$2000-$27FF` | Characters (the bosses, opening CPU specimens, and floor props share `$C0-$DF`/`$82-$FF`) |
| `$2800-$3BFF` | Sprites (52 sprites from pointers `$A0` up) plus packed retro-computer/peripheral tables |
| `$3C00` | Screen B |
| `$4000-$9FFF` | Program, part 2, and its data |
| `$A000-$C47F` | Music |
| `$C480-$CFFF` | Program, part 3 (boss logic, leg animation frames, and packed hardware tables) |
| `$E000-$FDFF` | Variables and tables, in the RAM under the KERNAL |

`$01 = $35`: BASIC and KERNAL out, I/O in. Interrupts come through `$FFFE` (the address is also put
in `$0314` for 64ready's test). `$D018` is `$18` for screen A, `$F8` for screen B.

## Timing

- PAL, 50 frames a second. The game uses the web game's per-frame numbers as they are, so it runs
  at 5/6 of the web game's speed, like a PAL conversion. The world scrolls a pixel every two frames.
- The main loop: `wait_frame`, `screen_work` (erase, swap, copy, draw), `read_joystick`,
  `run_state`, `build_display`, `update_hud`.
- The music plays from CIA 1's timer A, 50 times a second (19656 cycles, a PAL frame), the rate the
  ZacWalk tunes are written for; started on raster line 136 (mid-frame during non-visual game logic)
  so it stays away from `IRQ_TOP` (line 20), `IRQ_HUD` (line 218), and the VBL `screen_work` window.
  On its own timer it keeps time when the game's updates run long. The interrupt entry checks
  `$D019`: a raster interrupt goes through `irq_vec`; otherwise it is the CIA, which acknowledges,
  allows raster interrupts again (CLI), starts any tune asked for in `tune_req`, and calls the
  player.
- Raster chain: TOP at line 20 (the playfield's scroll, screen and colours; the first eight
  sprites), the multiplexer's interrupts (capped before line 214), then the HUD at line 218 (the
  last line of row 20, switching to hi-res, screen A, sprites off before row 21's Bad Line at 219),
  which counts the frame and releases the main loop. `wait_frame` releases only inside lines
  218–239 so `screen_work` always has the full VBL budget ahead of it; non-visual work
  (`shift_floors`, `render_column`/`start_prop`) runs after `draw_objects`.
- Game logic depends only on its updates, never on frame timing or the interrupts: the only
  frame-counted things are blinking and colours. The harness's `perUpdate` mode relies on this.

## Screens

- Two screens: one is shown while the next is made from it. After each swap (skipping `cs_rows` on
  the flip frame itself), `cs_rows` copies two rows a frame from the shown screen, one character
  left, into the other (11 of the 15 non-flip frames between swaps), then the new column 39 is
  drawn from the stage's 8x8-aligned terrain runs (`[f_style<<4|cf_rows, c_style<<4|cc_rows, len]`).
- The swap happens when the fine scroll wraps. Colour RAM is shared, so `shift_band` uses a
  2x-unrolled windowed loop shifting only the active horizontal span `[band_x0, band_x1)` of an
  intro, retro computer, or boss; elsewhere the playfield's colour RAM is constant.
- Terrain, ground-level retro-computer shrines, and bosses are multicolour characters aligned to
  the 8x8 grid with 45-degree slopes, bulkhead corners, circuit-board interior strips, domes,
  pillars, and braided floor cable connectors (`$B0-$BF` non-solid backdrop boots). Collisions use
  each character's solid rows (`solid_lo`/`solid_hi`), and `overlay_prop` raises `new_floor` to the
  retro computer's top so patrolling guard robots turn cleanly at its flanks.
- Parallax is stars only: 16 dim blue, single-pixel stars at `0.25x` and `0.5x` foreground
  speed. Each has a screen-space position and crosses character boundaries without wrapping
  inside a tile. Characters `$70-$7F` provide eight horizontal phases at two heights.
  Drawing cancels the foreground fine scroll; the normal object stack removes stars before
  terrain copying and restores colours. Terrain, computers, bosses and cards occlude them.
  The former rotating canopy/skyline strips are omitted.

## Objects

- Boss projectile attacks use ordinary round bullets; fans, rings, aimed guns, spirals and
  enemy-spawning patterns retain their stage progression.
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
- The cards (GET READY, WARNING, the boss's chip code and bar, game over, high scores) sit at
  the bottom of the same stack. At stage start, `draw_stage_intro` stamps the stage's accurate
  CPU specimen (non-solid tiles in `C_PROP_POOL`, rows 7-10) and a 3-line yellow/cyan blurb
  (rows 12-14) directly into `SCREEN_A` and `COLORS` with a scrolling colour band (`band_rows=8`,
  `band_left=36`), so they scroll cleanly off the left edge once `ST_PLAY` starts before the
  first floor computer enters at column 78. During a boss fight, `card_boss` places dim blue
  assembly fragments for that CPU architecture in open sky around the boss. Shots and bullets
  recognise `BLUE`/`CYAN`/`YELLOW` backdrop text so they draw over it and restore it cleanly
  next frame. Cards are drawn when they change, and while rows are copied or the screens swap;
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
- Bosses have no tail limbs; instead their IC legs animate in `CHARSET` (`C_BOSS_FIRST`) in a
  4-frame centipede wave (`8`–`16` tiles copied every 4 frames) and `boss_apply_step` steps the
  chip around the arena in `screen_work` in lockstep with its eye sprite.

## Speed

Measured with the harness (`cprof`), playing the same game whatever the speed (`perUpdate`). Stage
and boss play (`bench.json`, 8,000 updates) averages about 14,154 mean busy cycles (32% idle
`WAIT_FRAME` headroom, down from 18,167 mean cycles / 33.7% over-frame), with precomputed
`vel`/`vel6`/`vel9` bullet tables, `y_row`/`x_div4` lookup tables, cached unchanged-scroll stars,
a fast `<= 8`-sprite `build_display` path, windowed `shift_band`, and 99.98% of visible screen/colour
writes completing ahead of the VIC-II raster beam. Per frame and thing:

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
