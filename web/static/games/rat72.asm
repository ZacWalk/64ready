; == Rat72 ==
; The shooter from zacwalk.com, on the Commodore 64: five stages across
; five 1980s CPU architectures, from 6502 to 80286,
; each with its boss, its waves of enemies and its own dark synth tune.
; Written in 6502 assembly; everything is in this one file.
;
; == How to play ==
; Joystick in port 2 (on this page: arrow keys, and Space for fire).
; Fly in any direction. Hold fire to shoot; keep holding to charge the BEAM
; gauge, then let go to fire a beam that cuts through everything in its
; path. Shoot the carriers for power-ups: S speed, W weapon, B a pod that
; orbits the ship and soaks up bullets. Don't touch the terrain, the
; enemies or their bullets. Each boss can only be hurt through its eye,
; and only while the eye is open.
;
; == What to look for ==
; - The stages, enemies, bosses and old computers are the web game's: a
;   converter drew them with zacwalk.com's own code and fitted them to the
;   C64's characters and sprites. The music is turbo-sid's ZacWalk
;   soundtrack, built for $A000.
; - Two screens, at $0400 and $3C00: one is shown while the next is made
;   from it, two rows a frame, and $D016 slides it. The terrain is stored
;   as runs of column heights; each column is drawn from tiles as it
;   scrolls in.
; - A sprite multiplexer: everything that moves is sorted top to bottom
;   each frame (starting from last frame's order), and raster interrupts
;   ($D012) reuse the eight sprites down the screen.
; - Bullets and shots are characters, drawn into the screen each frame and
;   taken out again before it scrolls.
; - The music runs on CIA 1's timer A ($DC04), 50 times a second,
;   separately from the game's main loop, so it keeps its tempo when the
;   game slows down.
;
; == Memory map ==
; - $0400-$07FF  screen A (and the HUD)
; - $0810-$1FFF  the program
; - $2000-$27FF  characters (the boss and old computers take some over)
; - $2800-$3BFF  sprites (pointers $A0-$EF)
; - $3C00-$3FFF  screen B
; - $4000-$9FFF  the program and its data
; - $A000-$C47F  the music, in the RAM under BASIC
; - $C480-$CFFF  the rest of the program (the bosses)
; - $E000-$FF9F  variables and tables, in the RAM under the KERNAL
; NOTE: $01 = $35 switches BASIC and the KERNAL out to use the RAM under
; them. The KERNAL's interrupt handler goes too, so the interrupts come
; straight through the vector at $FFFE, in RAM.
;
; ===========================================================================

; ---------------------------------------------------------------------------
; Settings
; ---------------------------------------------------------------------------
; TRY: More ships: raise START_LIVES (the HUD shows up to 4 in reserve).
START_LIVES  = 2
; TRY: Start at a later stage: set FIRST_STAGE (0-4).
FIRST_STAGE  = 0
; TRY: A longer GET READY: raise READY_TIME (up to 255).
READY_TIME   = 150          ; frames of GET READY
WARNING_TIME = 200          ; frames of WARNING before a boss
CLEAR_TIME   = 330          ; frames of STAGE CLEAR
CLEAR_TIME_LAST = 420       ; ... after the fifth stage

; ---------------------------------------------------------------------------
; The C64
; ---------------------------------------------------------------------------
VIC         = $D000
SID         = $D400
SCREEN_A    = $0400
SCREEN_B    = $3C00
COLORS      = $D800
CHARSET     = $2000
JOYSTICK    = $DC00

JOY_UP      = 1
JOY_DOWN    = 2
JOY_LEFT    = 4
JOY_RIGHT   = 8
JOY_FIRE    = 16

BLACK       = 0
WHITE       = 1
RED         = 2
CYAN        = 3
PURPLE      = 4
GREEN       = 5
BLUE        = 6
YELLOW      = 7
ORANGE      = 8
BROWN       = 9
LIGHT_RED   = 10
DARK_GREY   = 11
GREY        = 12
LIGHT_GREEN = 13
LIGHT_BLUE  = 14
LIGHT_GREY  = 15
MULTI       = 8

; ---------------------------------------------------------------------------
; The music: turbo-sid's player and the ZacWalk tunes at $A000
; ---------------------------------------------------------------------------
MUSIC_INIT  = $A000         ; A = tune
MUSIC_PLAY  = $A003         ; 50 times a second
MUSIC_SFX   = $A006         ; A = effect
MUSIC_STOP  = $A009
TUNE_BOSS   = 5
TUNE_STOP   = $FE
SFX_SHOT    = 0
SFX_BEAM    = 1
SFX_HIT     = 2
SFX_TINK    = 3
SFX_POP     = 4
SFX_BOOM    = 5
SFX_POWER   = 6
SFX_ONEUP   = 7
SFX_DIE     = 8
SFX_WARN    = 9
SFX_ENEMY   = 10
SFX_ZAP     = 11
SFX_SELECT  = 12

; ---------------------------------------------------------------------------
; The screen and its interrupts
; ---------------------------------------------------------------------------
TOP_LINE    = 20            ; IRQ_TOP, in the top border
HUD_LINE    = 218           ; IRQ_HUD: last line of row 20, switching before row 21's Bad Line
MIN_SPR_Y   = 30            ; sprites above or below these are not shown
MAX_SPR_Y   = 212
MAX_VSPR    = 32            ; sprites a frame, before multiplexing
DL_HALF     = 32            ; the display list has two halves of 32
F_HIRES     = 1             ; sprite flags
F_XE        = 2
F_YE        = 4
MAX_OBJ     = 255           ; characters drawn into the screen a frame
MAX_STARS   = 16

; ---------------------------------------------------------------------------
; Characters
; ---------------------------------------------------------------------------
C_SKY       = $20
C_QUARTER   = $40           ; big text: 16 quarter-block characters
C_BULLET0   = $50           ; an orb at 2-pixel steps, 5 a row of steps
C_SHOT0     = $60           ; the ship's shot, at four heights
C_BAR0      = $64           ; the boss's bar, 0-8 pixels
C_STRIPE0   = $6D
C_STRIPE1   = $6E
C_STAR0     = $70           ; hi-res stars: eight x phases at each of two heights

; ---------------------------------------------------------------------------
; The game's states, enemies, bullets and power-ups
; ---------------------------------------------------------------------------
ST_TITLE    = 0
ST_READY    = 1
ST_PLAY     = 2
ST_WARNING  = 3
ST_BOSS     = 4
ST_CLEAR    = 5
ST_OVER     = 6
ST_INITIALS = 7
ST_SCORES   = 8

K_DRIFTER   = 1
K_DARTER    = 2
K_SPORE     = 3
K_HEAD      = 4
K_SEGMENT   = 5
K_TURRET    = 6
K_ROBOT     = 7
K_CRUISER   = 8
K_CARRIER   = 9
K_REAR      = 10

BK_ORB      = 1             ; bullet kinds; $80 + a letter for the C64's
BK_PLASMA   = 2

PK_S        = 1
PK_W        = 2
PK_B        = 3
PK_STAR     = 4

BP_ENTER    = 1             ; the boss's phases
BP_FIGHT    = 2
BP_DYING    = 3
BP_GONE     = 4

ATK_FAN     = 0
ATK_RING    = 1
ATK_GUNS    = 2
ATK_SPIRAL  = 3
ATK_SPAWN   = 4

MAX_ENEMIES = 24
MAX_BULLETS = 32
MAX_SHOTS   = 24
MAX_PICKUPS = 4
MAX_BOOMS   = 12
MAX_POPUPS  = 4
MAX_SKULLS  = 4
MAX_GROUPS  = 4

; ---------------------------------------------------------------------------
; Zero page
; ---------------------------------------------------------------------------
t0          = $02           ; temporaries
t1          = $03
t2          = $04
t3          = $05
t4          = $06
t5          = $07
t6          = $08
t7          = $09
t8          = $0A
t9          = $0B
ptr         = $0C
ptr2        = $0E
cptr        = $10
src         = $12
run_ptr     = $14           ; the stage's terrain runs
props_ptr   = $16           ; ... old computers
wave_ptr    = $18           ; ... waves
spots_ptr   = $1A           ; ... places for turrets and robots
frame       = $1C           ; counts frames
frame_flag  = $1D           ; set by IRQ_HUD
dl_base     = $1E           ; the display list the interrupts use
dl_count    = $1F
dl_pos      = $20
dl_end      = $21
it_end      = $22
top_d016    = $23           ; what IRQ_TOP sets
top_d018    = $24
top_d021    = $25
top_d022    = $26
top_d023    = $27
irq_vec     = $28           ; the next raster handler
tune_req    = $2A           ; a tune for the music interrupt to start
joy         = $2B
joy_was     = $2C
joy_new     = $2D
state       = $2E
state_t     = $2F           ; frames in this state (2 bytes)
scroll_x    = $31           ; how far the stage has scrolled, pixels
scroll_sub  = $33
scrolling   = $34
show_xscroll = $35          ; $D016's scroll for the next frame
disp_xscroll = $36          ; ... for the frame being shown
mode_d016   = $37           ; $10 multicolour, 0 hi-res
flip_now    = $38
front       = $39           ; high byte of the screen shown
back        = $3A           ; ... and of the one being made
copy_row    = $3B
new_dl_base = $3C
new_dl_count = $3D
vs_n        = $3E
spr_xhi     = $3F           ; for ADD_SPRITE
spr_col     = $40
spr_flags   = $41
as_y        = $42
se_msb      = $43           ; SET_EIGHT's combined $D010 byte (IRQ-only)
box_x1      = $44           ; right edge of the shootable-enemies bounding box
obj_n       = $46
obj_air     = $47
obj_colour  = $48
pc_char     = $49
world_col   = $4A           ; the stage column drawn next (2 bytes)
run_left    = $4C
run_len     = $4D
run_pos     = $4E
cf_rows     = $4F           ; the column's floor & ceiling (8x8 char rows) and styles
cf_style    = $50
cc_rows     = $51
cc_style    = $52
band_x0     = $53           ; active colour-band horizontal window [band_x0, band_x1)
band_x1     = $54
eo_xor      = $55           ; EOR mask from front screen high byte to COLORS ($DC/$E4)
new_floor   = $56
new_ceil    = $57
band_top    = $58           ; rows of colour RAM that move with the screen
band_rows   = $59
band_hold   = $5A           ; flips remaining while right edge stays at col 40
play_cram   = $5B
prop_on     = $5C
prop_map    = $5D
prop_cram   = $5F
prop_row    = $61
prop_w      = $62
prop_h      = $63
prop_left   = $64
next_prop_col = $65
boss_draw   = $67
boss_col    = $68
boss_mapp   = $6A
boss_cramp  = $6C
boss_row    = $6E
boss_w      = $6F
boss_h      = $70
boss_left   = $71
seed        = $72
ex          = $74           ; the enemy being moved
p_x         = $75           ; the ship
p_xf        = $76
p_y         = $77
p_yf        = $78
p_alive     = $79
p_flyin     = $7A
p_invuln    = $7B
p_orbit     = $7C
p_speed     = $7D           ; S, W, B in this order
p_weapon    = $7E
p_pods      = $7F
p_charge    = $80           ; 0-70
p_held      = $81
p_cool      = $82
respawn_in  = $83
lives       = $84
score       = $85           ; BCD, 4 bytes, low first
hi_score    = $89           ; score+4
next_life   = $8D           ; BCD: hundreds, ten thousands, millions
stage_index = $90           ; 0, 1, ... (stage + 5 * loop)
stage5      = $91
loop        = $92
no_miss     = $93
bonus       = $94
hud_dirty   = $95
hud_charge  = $96
col_flesh   = $97           ; the stage's sprite colours
col_armour  = $98
col_metal   = $99
col_eye     = $9A
b_speed     = $9B           ; bullet speed, 64ths of a pixel a frame
fire_rate   = $9C
fire_chance = $9D
toughness   = $9E
stage_len   = $9F
wave_at     = $A1
w_kind      = $A3
w_y         = $A4
w_count     = $A5
w_aux       = $A6
ship_sx     = $A7
ship_sxh    = $A8
ship_sy     = $A9
aim_off     = $AA
b_kind      = $AB
b_mul       = $AC
b_ang       = $AD
b_x0        = $AE
b_y0        = $AF
sh_x        = $B0
atan_dx     = $B1
atan_dy     = $B3
at_x        = $B5
at_sx       = $B6
at_sy       = $B7
at_t        = $B8
d_r         = $B9
d_q         = $BA
d_div       = $BB
sm_a        = $BC
sm_b        = $BD
sm_x        = $BE
snake_on    = $BF
snake_head  = $C0
trail_pos   = $C1
warn_y      = $C2
warn_t      = $C3
boss_phase  = $C4
boss_k      = $C5
boss_t      = $C6
boss_flash  = $C8
boss_eye    = $C9
boss_pattern = $CA
boss_turn   = $CB
boss_dying  = $CC
boss_hp     = $CD
boss_hp_max = $CF
boss_sx     = $D1
boss_sxh    = $D2
boss_sy     = $D3
boss_stop   = $D4
bar_fill    = $D6
ra_x        = $D7
boss_anim   = $D8           ; centipede leg animation frame (0-3)
boss_walk_i = $D9           ; index into boss_walk_dx/dy patrol path
boss_step_dx = $DA          ; pending walking step for screen_work (-1, 0, +1)
boss_step_dy = $DB
erase_req   = $DC
pr_row      = $DF
pr_col      = $E0
pr_i        = $E1
big_row     = $E2
big_col     = $E3
big_i       = $E4
big_glyph   = $E5
big_cx      = $E6
big_cy      = $E7
big_col_fixed = $E8
bfp         = $E9
ini_pos     = $EB
new_entry   = $EC
dv_n        = $ED
dv_d        = $EF
dv_r        = $F1
dv_q        = $F3
m_b         = $F5
m_lo        = $F6
m_hi        = $F7
card_n      = $F8           ; the card's characters: the bottom of the stack
card_on     = $F9
card_dirty  = $FA
; $FB-$FE belong to the music

; ---------------------------------------------------------------------------
; Variables
; ---------------------------------------------------------------------------
e_kind      = $E000         ; enemies, MAX_ENEMIES each
e_x         = $E018
e_xf        = $E030
e_y         = $E048
e_yf        = $E060
e_vx        = $E078
e_vxf       = $E090
e_vy        = $E0A8
e_vyf       = $E0C0
e_hp        = $E0D8
e_flash     = $E0F0
e_t         = $E108
e_st        = $E120
e_tm        = $E138
e_y0        = $E150
e_ang       = $E168
e_angf      = $E180
e_amp       = $E198
e_grp       = $E1B0
e_aux       = $E1C8
e_wx        = $E1E0
e_wxh       = $E1F8
e_dying     = $E210
e_beam      = $E228
bl_kind     = $E240         ; bullets, MAX_BULLETS each
bl_x        = $E260
bl_xf       = $E280
bl_y        = $E2A0
bl_yf       = $E2C0
bl_vx       = $E2E0
bl_vxf      = $E300
bl_vy       = $E320
bl_vyf      = $E340
; $E360-$E380 is the star cache, below; $E381-$E3EF is free
k_type      = $E3F0         ; power-ups
k_x         = $E3F4
k_xf        = $E3F8
k_y         = $E3FC
k_y0        = $E400
k_t         = $E404
x_t         = $E408         ; explosions
x_x         = $E414
x_y         = $E420
x_size      = $E42C
x_col       = $E438
u_t         = $E444         ; popups
u_row       = $E448
u_col       = $E44C
u_lo        = $E450
u_hi        = $E454
pop_text    = $E458         ; 8 bytes each
sk_t        = $E478         ; skulls
sk_x        = $E47C
sk_xf       = $E480
sk_y        = $E484
sk_yf       = $E488
sk_vx       = $E48C
sk_vxf      = $E490
sk_vy       = $E494
sk_vyf      = $E498
sk_still    = $E49C
grp_size    = $E4A0
grp_killed  = $E4A4
bm_on       = $E4A8         ; beams
bm_x        = $E4AA
bm_xf       = $E4AC
bm_y        = $E4AE
bm_h        = $E4B0
bm_dmg      = $E4B2
bm_len      = $E4B4
boss_beam   = $E4B6
atk_kind    = $E4B8         ; the boss's attacks in progress
atk_n       = $E4BA
atk_t       = $E4BC
atk_i       = $E4BE
pod_x       = $E4C0
pod_y       = $E4C2
wants       = $E4DC
ini_letters = $E4E0
ini_one     = $E4E3
hs_name0    = $E4E8         ; the best five: 8 tables of 5
hs_name1    = $E4ED
hs_name2    = $E4F2
hs_score0   = $E4F7
hs_score1   = $E4FC
hs_score2   = $E501
hs_score3   = $E506
hs_stage    = $E50B
colbuf      = $E510         ; the column being drawn
seq         = $E525
band_new    = $E530
col_floor   = $E540         ; the floor and ceiling of each screen column
col_ceil    = $E568
slot_end    = $E590
scr_lo      = $E5A0
scr_hi      = $E5C0
trail_x     = $E600         ; the snake's trail
trail_y     = $E680
vel_x       = $E700         ; bullet velocities at 64 angles
vel_xh      = $E740
vel_y       = $E780
vel_yh      = $E7C0
solid_lo    = $E800
solid_hi    = $E900
air         = $EA00
vs_ptr      = $EB00         ; sprites: this frame's half, and the half shown
vs_x        = $EB40
vs_y        = $EB80
vs_xhi      = $EBC0
vs_col      = $EC00
vs_flags    = $EC40
vs_order    = $EC80         ; this frame's, top to bottom
dl_idx      = $ECC0         ; the display list, two halves: the sprite,
dl_line     = $ED00         ; ... the line its interrupt comes,
dl_wait     = $ED40         ; ... and the line its hardware sprite is free from
obj_lo      = $EF00         ; what is under each character drawn
obj_hi      = $F000
obj_ch      = $F100
obj_co      = $F200
qb_cells    = $F300         ; big text: 12 tables of 64 (INIT_BIG)
blink_from  = $F600         ; the card's blinking line: its characters,
blink_to    = $F601
blink_mask  = $F602         ; ... which bit of the frame count shows it
blink_col   = $F603
bar_obj     = $F604         ; the boss's bar: its first character drawn
sfx_x       = $F605
sfx_y       = $F606
boss_c      = $F607         ; the frame in the boss's eye cycle (2 bytes)
cl_s        = $F609         ; COLLIDE's shot or beam, place in the list,
cl_k        = $F60A         ; ... and the beam's tail and half height
cl_tail     = $F60B
cl_half     = $F60C
act_n       = $F60D         ; the enemies there this frame
boss_ux     = $F60E         ; the boss's left edge, in units
xs_base     = $F60F         ; 32 + half the fine scroll shown, rounded up: where
                            ; column 0 starts, in units
act_list    = $F610         ; ... MAX_ENEMIES of them
act_x       = $F628         ; ... where they are, in units,
act_y       = $F640
act_hw      = $F658         ; ... how near a shot must come across,
act_hh      = $F670         ; ... and up or down (0: it can't be hit),
act_rh      = $F688         ; ... and the ship (0: it can't ram)
bar_last    = $F6A0         ; the boss's bar as last drawn: fill, colour
hw_attr     = $F6A8         ; each hardware sprite's F_ flags as set
ss_a        = $F6B0         ; SET_SPRITE's own
ss_bit      = $F6B1
box_x       = $F6B2         ; the box the enemies shots can hit are in:
box_y0      = $F6B3         ; ... left, top and bottom, in units
box_y1      = $F6B4
vs_base     = $F6B5         ; this frame's half of the VS_ tables (0/32),
vs_lim      = $F6B6         ; ... where it ends,
bo_n        = $F6B7         ; ... last frame's count and this frame's
bd_n        = $F6B8
rb_k        = $F6B9         ; ROBOT_BLOCKED's place in ACT_LIST
bl_n        = $F6BA         ; bullets there: the first BL_N of the tables
eye_x       = $F6BF         ; the boss's eye this frame (units)
eye_y       = $F6F0
frow_front  = $F6F1         ; the screen FROW_HI is for
db_c1       = $F6F3         ; this frame's colours for orbs and plasma
db_c2       = $F6F4
e_top       = $F6F5         ; past the highest enemy there: loops start below it
s_top       = $F6F6         ; ... and shot
shot_sfx    = $F6FC         ; toggles shot SFX on alternate volleys while holding fire
arena_col   = $F6FD         ; column where the boss arena starts (2 bytes)
star_x      = $EE80         ; screen-space star positions, in single pixels
star_xh     = $EE90
star_rlo    = $EEA0         ; precomputed per-star row screen & colour addresses
star_rhi_a  = $EEB0
star_rhi_b  = $EEC0
star_chi    = $EED0
star_base   = $EEE0
star_col_c  = $E360         ; cached screen column ($FF = off-screen) for unchanged scroll
star_ch_c   = $E370         ; cached star character code
star_last_xs = $E380        ; disp_xscroll the cache was built for ($FF = invalid)
frow_hi     = $ED80         ; the shown screen's rows: high bytes
crow_hi     = $EDA0         ; ... and their colours'
y_c5        = $EDC0         ; 5 * an orb's step down at each pixel row (168)
vel6_x      = $F700         ; precomputed 0.75x bullet velocities (burst, ring, spiral)
vel6_xh     = $F740
vel6_y      = $F780
vel6_yh     = $F7C0
vel9_x      = $F800         ; precomputed 1.125x bullet velocities (darter, robot, guns)
vel9_xh     = $F840
vel9_y      = $F880
vel9_yh     = $F8C0
sq_lo       = $F900         ; quarter squares for SMUL, 512 of them
sq_hi       = $FB00
s_kind      = $FD00         ; shots, MAX_SHOTS each (all within page $FD)
s_x         = $FD18
s_xf        = $FD30
s_y         = $FD48
s_yf        = $FD60
s_vx        = $FD78
s_vxf       = $FD90
s_vy        = $FDA8
s_vyf       = $FDC0
y_row       = $FE00         ; y (0-255) -> playfield row 0-20, or $FF out of bounds
x_div4      = $FF00         ; x - xs_base (0-159) -> screen column 0-39 (stays below $FFFA)
C_HUD_LINE      = $1E
C_LIFE          = $1F
C_GAUGE         = $22
C_LOGO          = $6F
C_SURF_F        = $80
C_CSURF_F       = $81
C_SLOPE_FU      = $82
C_SLOPE_FD      = $83
C_CORNER_FL     = $84
C_CORNER_FR     = $85
C_WALL_FL       = $86
C_WALL_FR       = $87
C_SLOPE_CD      = $88
C_SLOPE_CU      = $89
C_CORNER_CL     = $8A
C_CORNER_CR     = $8B
C_WALL_CL       = $8C
C_WALL_CR       = $8D
C_INNER_FL      = $8E
C_INNER_FR      = $8F
C_PCB_DARK      = $90
C_PCB_TRACE_H   = $91
C_PCB_TRACE_V   = $92
C_PCB_TRACE_45U = $93
C_PCB_TRACE_45D = $94
C_PCB_CHIP_L    = $95
C_PCB_CHIP_R    = $96
C_PCB_BUS_H     = $97
C_PCB_VENT      = $98
C_PCB_PLATE     = $99
C_PCB_PORT      = $9A
C_PCB_CAP       = $9B
C_PCB_DEEP      = $9C
C_PCB_DECK_C    = $9D
C_DOME_L        = $9E
C_DOME_M        = $9F
C_DOME_R        = $A0
C_PILLAR_L      = $A1
C_PILLAR_R      = $A2
C_PILLAR_1      = $A3
C_PILLAR_CAP_F  = $A4
C_PILLAR_CAP_C  = $A5
C_PLINTH_L      = $A6
C_PLINTH_M      = $A7
C_PLINTH_R      = $A8
C_PLINTH_PORT   = $A9
C_CABLE_F_L     = $AA
C_CABLE_F_R     = $AB
C_CABLE_BUS_L   = $AC
C_CABLE_BUS_R   = $AD
C_GANTRY_L      = $AE
C_GANTRY_M      = $AF
C_BG_CABLE_V    = $B0
C_BG_CABLE_V2   = $B1
C_BG_CABLE_DR   = $B2
C_BG_CABLE_DL   = $B3
C_BG_CABLE_UR   = $B4
C_BG_CABLE_UL   = $B5
C_BG_CABLE_H    = $B6
C_BG_STRUT_L    = $B7
C_BG_STRUT_R    = $B8
C_BG_PILLAR_BG  = $B9
C_BG_ARCH_L     = $BA
C_BG_ARCH_M     = $BB
C_BG_ARCH_R     = $BC
C_BG_PCB_1      = $BD
C_BG_PCB_2      = $BE
C_BG_NODE       = $BF
C_TERRAIN_END   = $C0
C_BG_FIRST      = $B0
C_PROP_POOL     = $C0
C_BOSS_FIRST    = $82
P_SHIP_L        = $A0
P_SHIP_R        = $A1
P_SHIP_C2       = $A2
P_SHIP_C3       = $A3
P_SHIP_C4       = $A4
P_POD0          = $A5
P_POD1          = $A6
P_DRIFTER0      = $A7
P_DRIFTER1      = $A8
P_DARTER        = $A9
P_REAR          = $AA
P_SPORE0        = $AB
P_SPORE1        = $AC
P_HEAD          = $AD
P_SEGMENT       = $AE
P_CARRIER0      = $AF
P_CARRIER1      = $B0
P_TURRET0       = $B1
P_TURRET1       = $B2
P_TURRET2       = $B3
P_TURRET3       = $B4
P_TURRET4       = $B5
P_CRUISER0      = $B6
P_CRUISER1      = $B7
P_CRUISER2      = $B8
P_ROBOTL0       = $B9
P_ROBOTL1       = $BA
P_ROBOTL2       = $BB
P_ROBOTL3       = $BC
P_ROBOTL4       = $BD
P_ROBOTR0       = $BE
P_ROBOTR1       = $BF
P_ROBOTR2       = $C0
P_ROBOTR3       = $C1
P_ROBOTR4       = $C2
P_SKULL         = $C3
P_CAPS          = $C4
P_CAPW          = $C5
P_CAPB          = $C6
P_CAPX          = $C7
P_BOOM0         = $C8
P_BOOM1         = $C9
P_BOOM2         = $CA
P_BOOM3         = $CB
P_BOOM4         = $CC
P_BEAM4         = $CD
P_BEAM8         = $CE
P_BEAM12        = $CF
P_BEAM16        = $D0
P_EYE0          = $D1
P_EYE1          = $D2
P_EYE2          = $D3
ROBOT_MUZZLE_X  = $04
ROBOT_MUZZLE_Y  = $0D
FS_FLAT         = $00
FS_SLOPE_U      = $01
FS_SLOPE_D      = $02
FS_EDGE_L       = $03
FS_EDGE_R       = $04
FS_PILLAR       = $05
FS_DOME         = $06
FS_DECK         = $07
FS_SHRINE_L     = $08
FS_SHRINE_R     = $09
FS_PLINTH       = $0A
FS_CABLE_BG     = $0B
CS_FLAT         = $00
CS_SLOPE_D      = $01
CS_SLOPE_U      = $02
CS_EDGE_L       = $03
CS_EDGE_R       = $04
CS_PILLAR       = $05
CS_GANTRY       = $06
CS_CABLE        = $07
; ===========================================================================
; START
; ===========================================================================
        ORG $0810           ; SYS 2064
mod_0:

start:
        SEI
        CLD
        LDX #$FF
        TXS
        LDA #$35            ; BASIC and the KERNAL out: RAM at $A000 (the music)
        STA $01            ; and at $E000 (variables); the chips still at $D000
        LDA #0
        STA VIC+$15
        STA VIC+$20
        STA VIC+$21
        STA VIC+$17
        STA VIC+$1D
        STA VIC+$1B
        LDA #DARK_GREY
        STA VIC+$25
        LDA #WHITE
        STA VIC+$26
        LDA #$18            ; screen A at $0400, characters at $2000
        STA VIC+$18
        LDA #$1B
        STA VIC+$11
        JSR init_tables
        LDA #0
        JSR MUSIC_INIT      ; set the player up, then silence it
        JSR MUSIC_STOP
        LDA #$FF
        STA tune_req
        STA JOYSTICK
        ; sync CIA 1 timer A to line 136 (mid-frame during game logic, well away from
        ; IRQ_TOP at 20, IRQ_HUD at 218, and the VBL screen_work window!). irq_cia runs
        ; CLI immediately so any multiplexer raster split preempts it cleanly.
st_sync:
        LDA VIC+$11
        BMI st_sync
        LDA VIC+$12
        CMP #136
        BNE st_sync
        ; the CIA's timer A plays the music 50 times a second, as it was written:
        ; a PAL frame (312 lines of 63 cycles), however long the game takes
        LDA #<(312*63-1)
        STA $DC04
        LDA #>(312*63-1)
        STA $DC05
        LDA #$11
        STA $DC0E
        LDA #$7F
        STA $DC0D
        LDA #$81
        STA $DC0D
        LDA $DC0D
        LDA #<irq           ; with the KERNAL out, interrupts come straight
        STA $FFFE          ; through the vectors at the top of memory
        STA $0314          ; (and where the KERNAL would look, too)
        LDA #>irq
        STA $FFFF
        STA $0315
        LDA #<nmi           ; RESTORE does nothing
        STA $FFFA
        LDA #>nmi
        STA $FFFB
        LDA #<irq_top
        STA irq_vec
        LDA #>irq_top
        STA irq_vec+1
        LDA #TOP_LINE
        STA VIC+$12
        LDA VIC+$11
        AND #$7F
        STA VIC+$11
        LDA #1
        STA VIC+$1A
        STA VIC+$19
        CLI
        JMP main

; == Raster interrupts and CIA timer music ==
; The raster interrupt runs three kinds of handler down the screen: IRQ_TOP
; in the top border sets the playfield up and the first eight sprites; the
; multiplexer's handlers reuse sprites further down; IRQ_HUD at line 218 sets
; the HUD up and starts the next frame. CIA 1's timer A interrupts 50 times a
; second for the music, and executes CLI so raster interrupts can preempt it
; cleanly whenever a split falls due.
irq:
        PHA
        TXA
        PHA
        TYA
        PHA
        CLD
        LDA VIC+$19
        AND #1
        BEQ irq_cia
        STA VIC+$19
        JMP (irq_vec)

irq_cia:
        LDA $DC0D           ; acknowledge the timer
        CLI                 ; the raster may interrupt the music
        LDA tune_req
        CMP #$FF
        BEQ ic_play
        CMP #TUNE_STOP
        BEQ ic_stop
        JSR MUSIC_INIT
        JMP ic_done
ic_stop:
        JSR MUSIC_STOP
ic_done:
        LDA #$FF
        STA tune_req
ic_play:
        JSR MUSIC_PLAY
irq_exit:
        PLA
        TAY
        PLA
        TAX
        PLA
nmi:
        RTI

irq_top:
        LDA top_d016
        STA VIC+$16
        LDA top_d018
        STA VIC+$18
        LDA top_d021
        STA VIC+$21
        LDA top_d022
        STA VIC+$22
        LDA top_d023
        STA VIC+$23
        ; the first eight sprites of this frame's list
        LDA dl_base
        STA dl_pos
        CLC
        ADC dl_count
        STA dl_end
        LDA dl_count
        CMP #9
        BCC it_few
        LDA #8
it_few:
        TAY
        LDA on_mask,Y
        STA VIC+$15
        TYA
        CLC
        ADC dl_base
        STA it_end
        LDX dl_base
        JSR set_eight       ; (gen_mux)
        STX dl_pos
        JMP mux_schedule

; Sets the hardware sprite of display list entry X (X AND 7) from its
; sprite: through the setter for that hardware sprite (gen_mux). Keeps X.
set_sprite:
        TXA
        AND #7
        TAY
        LDA ss_hi,Y
        PHA
        LDA ss_lo,Y
        PHA
        LDY dl_idx,X
        RTS

; A = the F_ flags for hardware sprite Y, now different: multicolour,
; and expanded across or down.
ss_attr:
        STA hw_attr,Y
        STA ss_a
        LDA sprite_bit,Y
        STA ss_bit
        LDA VIC+$1C         ; multicolour, unless F_HIRES
        ORA ss_bit
        LSR ss_a
        BCC ss_mc
        EOR ss_bit
ss_mc:
        STA VIC+$1C
        LDA VIC+$1D         ; F_XE
        ORA ss_bit
        LSR ss_a
        BCS ss_xe
        EOR ss_bit
ss_xe:
        STA VIC+$1D
        LDA VIC+$17         ; F_YE
        ORA ss_bit
        LSR ss_a
        BCS ss_ye
        EOR ss_bit
ss_ye:
        STA VIC+$17
        RTS

; The multiplexer: each entry waits until the sprite it replaces has been
; drawn, then takes its place; entries due within a couple of lines go
; together.
irq_mux:
        LDX dl_pos
im_next:
        LDA dl_wait,X
im_wait:
        CMP VIC+$12
        BCS im_wait
        JSR set_sprite
        INX
        STX dl_pos
mux_schedule:
        LDX dl_pos
        CPX dl_end
        BEQ im_hud
        LDA dl_line,X
        SEC
        SBC #2
        CMP VIC+$12
        BCC im_next         ; due already: do it now
        BEQ im_next
        LDA dl_line,X
        STA VIC+$12
        LDA #<irq_mux
        STA irq_vec
        LDA #>irq_mux
        STA irq_vec+1
        JMP irq_exit
im_hud:
        LDA VIC+$12
        CMP #HUD_LINE-1
        BCS irq_hud
        LDA #HUD_LINE
        STA VIC+$12
        LDA #<irq_hud
        STA irq_vec
        LDA #>irq_hud
        STA irq_vec+1
        JMP irq_exit

irq_hud:
        LDA #$08            ; hi-res, 40 columns, no scroll
        STA VIC+$16
        LDA #$18            ; screen A, where the HUD is
        STA VIC+$18
        LDA #0
        STA VIC+$15
        STA VIC+$21
        INC frame
        LDA #1
        STA frame_flag
        LDA #TOP_LINE
        STA VIC+$12
        LDA #<irq_top
        STA irq_vec
        LDA #>irq_top
        STA irq_vec+1
        JMP irq_exit

; Wait for the HUD split at line 218 so SCREEN_WORK always runs in the bottom
; border with the full VBL budget ahead of it. If a heavy update overran past
; line 255 (too close to top of frame) or into lines 0-217, skip the stale flag
; and wait for the next line 218 so objects and double buffers never tear.
wait_frame:
        LDA frame_flag
        BEQ wait_frame
        LDA #0
        STA frame_flag
        LDA VIC+$11
        BMI wait_frame      ; lines 256-311: too little VBL left, wait for next line 218
        LDA VIC+$12
        CMP #HUD_LINE
        BCC wait_frame      ; lines 0-217: wait for next line 218
        CMP #240
        BCS wait_frame      ; lines 240-255: ensure >= 124 lines of VBL ahead of SCREEN_WORK
        RTS

; == The sorted sprite multiplexer ==
; Everything that moves adds its sprites to a list with ADD_SPRITE: this
; frame's half of the VS_ tables, while the interrupts show last frame's.
; Once a frame the list is sorted top to bottom (starting from last frame's
; order, which is nearly right) into the display list the interrupts use
; next frame: entry n takes hardware sprite n AND 7, the first eight at the
; top of the screen, each later one once the sprite before it in that
; hardware sprite has been drawn. One that cannot be free in time is left
; out this frame.

; A = pointer, X = sprite x (low 8 bits), Y = sprite y; spr_xhi (0/1),
; spr_col and spr_flags (F_HIRES, F_XE, F_YE) set beforehand.
add_sprite:
        STY as_y
        LDY vs_n
        CPY vs_lim
        BCS as_full
        STA vs_ptr,Y
        TXA
        STA vs_x,Y
        LDA as_y
        STA vs_y,Y
        LDA spr_xhi
        STA vs_xhi,Y
        LDA spr_col
        STA vs_col,Y
        LDA spr_flags
        STA vs_flags,Y
        INC vs_n
as_full:
        RTS

; Sorts this frame's sprites by their top line and makes the display list
; from them, in the half the interrupts are not using; SCREEN_WORK hands it
; over next frame.
build_display:
        ; the sort reads this frame's half of the tables (VS_ORDER holds
        ; places in it)
        LDA vs_base
        CLC
        ADC #<vs_y
        STA bd_fy+1
        STA bs_y1+1
        STA bs_y2+1
        STA bs_y3+1
        STA bd_y4+1
        LDA vs_base
        CLC
        ADC #<vs_flags
        STA bd_f5+1
        LDA vs_n
        SEC
        SBC vs_base
        STA bd_n
        ; fast path (<= 8 sprites): all valid sprites go straight into SET_EIGHT
        ; at IRQ_TOP without sorting or multiplexer interrupt scheduling
        CMP #9
        BCS bd_mux_full
        LDA #0
        STA bo_n
        LDA dl_base
        EOR #DL_HALF
        STA new_dl_base
        TAX
        LDY bd_n
        BEQ bd_fast_done
        DEY
bd_fast_loop:
bd_fy:
        LDA vs_y,Y
        CMP #MIN_SPR_Y
        BCC bd_fast_next
        CMP #MAX_SPR_Y
        BCS bd_fast_next
        TYA
        ORA vs_base
        STA dl_idx,X
        INX
bd_fast_next:
        DEY
        BPL bd_fast_loop
bd_fast_done:
        JMP bd_done
bd_mux_full:
        ; start from last frame's order: the same things add their sprites in
        ; the same order each frame
        CMP bo_n
        BEQ bs_sort         ; as many as last frame, the usual: all of them
        LDY #0
        LDX #0
bo_old:
        CPX bo_n
        BCS bo_new
        LDA vs_order,X
        INX
        CMP bd_n
        BCS bo_old          ; not there this frame
        STA vs_order,Y
        INY
        BNE bo_old
bo_new:
        LDX bo_n            ; and any more there are this frame
bo_more:
        CPX bd_n
        BCS bo_save
        TXA
        STA vs_order,Y
        INY
        INX
        BNE bo_more
bo_save:
        LDA bd_n
        STA bo_n
bs_sort:
        ; insertion sort by the top line
        LDX #1
bs_outer:
        CPX bd_n
        BCS bd_sorted
        LDY vs_order,X
        STY t0
bs_y1:
        LDA vs_y,Y
        STA t1
        LDY vs_order-1,X
bs_y2:
        CMP vs_y,Y
        BCS bs_next         ; in its place already, the usual
        STX t4
bs_shift:
        TYA
        STA vs_order,X
        DEX
        BEQ bs_put
        LDY vs_order-1,X
bs_y3:
        LDA vs_y,Y
        CMP t1
        BEQ bs_put
        BCS bs_shift
bs_put:
        LDA t0
        STA vs_order,X
        LDX t4
bs_next:
        INX
        BNE bs_outer
bd_sorted:
        LDA dl_base
        EOR #DL_HALF
        STA new_dl_base
        TAX
        LDA #0
        STA t4              ; place in the order
        LDY #7
bd_clear:
        STA slot_end,Y
        DEY
        BPL bd_clear
bd_loop:
        LDY t4
        CPY bd_n
        BCS bd_done
        INC t4
        LDA vs_order,Y
        TAY
bd_y4:
        LDA vs_y,Y
        CMP #MIN_SPR_Y
        BCC bd_loop
        CMP #MAX_SPR_Y
        BCS bd_loop
        STA t1              ; its top line
        STY t0
bd_f5:
        LDA vs_flags,Y      ; and the line after its last
        AND #F_YE
        BEQ bd_short
        LDA #21
bd_short:
        ADC #21             ; (carry is clear)
        ADC t1
        STA t2
        ; its hardware sprite comes round in turn: free in time?
        TXA
        AND #7
        TAY
        LDA slot_end,Y
        STA t5
        ADC #3              ; (carry is clear)
        BCS bd_loop
        CMP t1
        BCS bd_loop         ; no: left out this frame
        CMP #HUD_LINE-4     ; never stall the multiplexer into the HUD split
        BCS bd_loop
        LDA t2
        STA slot_end,Y
        LDA t0
        ORA vs_base
        STA dl_idx,X
        LDA t5
        STA dl_wait,X       ; the line that hardware sprite is free from
        ; its interrupt: 7 lines before it starts, or once it is free
        LDA t1
        SBC #6              ; (carry is clear: - 7)
        CMP t5
        BCS bd_line
        LDA t5
        ADC #1
bd_line:
        STA dl_line,X
        INX
        JMP bd_loop
bd_done:
        TXA
        SEC
        SBC new_dl_base
        STA new_dl_count
        ; next frame's sprites go in the other half
        LDA vs_base
        EOR #DL_HALF
        STA vs_base
        STA vs_n
        CLC
        ADC #MAX_VSPR
        STA vs_lim
        RTS


; == Double-buffered smooth scrolling ==
; There are two screens ($0400 and $3C00). One is shown while the next is
; built from it, two rows a frame, each row moved one character left; then
; the column coming in on the right is drawn from the stage's terrain. When
; the fine scroll has gone through all eight pixels, the screens swap.
; Bullets, shots and text are drawn into the screen shown each frame, saving
; what was under them, and put back before the screen is touched again.
screen_work:
        LDA new_dl_base     ; this frame's sprites
        STA dl_base
        LDA new_dl_count
        STA dl_count
        JSR erase_objects
        JSR erase_card_maybe
        JSR boss_apply_step
        LDA flip_now
        BEQ sw_same
        JSR flip
        JSR front_tables
        JSR sw_commit_vic
        JSR draw_objects
        ; Non-visual collision-column shift runs AFTER draw_objects (off the VBL critical path!)
        JMP shift_floors
sw_same:
        LDA front
        CMP frow_front
        BEQ sw_rows
        JSR front_tables
sw_rows:
        JSR sw_commit_vic
        LDX copy_row
        CPX #21
        BCS sw_nocopy
        JSR cs_rows         ; copy 2 rows while front is clean (only ~1000 cycles)
        JMP draw_objects
sw_nocopy:
        JSR draw_objects
        ; render_column + start_prop only write to the invisible back buffer and unused
        ; charset pool, so run them AFTER draw_objects (zero raster tearing!).
        LDA copy_row
        CMP #21
        BNE sw_ret
        JSR render_column
        LDA #22
        STA copy_row
sw_ret:
        RTS

sw_commit_vic:
        LDA show_xscroll
        STA disp_xscroll
        CLC
        ADC #1
        LSR
        CLC
        ADC #32
        STA xs_base         ; where column 0 starts, in units
        LDA disp_xscroll
        ORA mode_d016
        STA top_d016
        LDA front
        CMP #>SCREEN_A
        BEQ sw_a
        LDA #$F8
        BNE sw_d018
sw_a:
        LDA #$18
sw_d018:
        STA top_d018
        RTS

flip:
        LDA #0
        STA flip_now
        LDA front
        LDX back
        STX front
        STA back
        LDA band_rows
        BEQ fl_noband
        JSR shift_band
fl_noband:
        LDA #0
        STA copy_row
        RTS

shift_floors:
        LDX #0
fl_floor:
        LDA col_floor+1,X
        STA col_floor,X
        LDA col_ceil+1,X
        STA col_ceil,X
        INX
        CPX #39
        BNE fl_floor
        LDA new_floor
        STA col_floor+39
        LDA new_ceil
        STA col_ceil+39
        RTS

; Windowed colour-RAM shift (2x unrolled): only moves the active horizontal span
; [band_x0, band_x1) of the rows holding an intro, retro computer, or boss!
shift_band:
        LDA band_x0
        BEQ sb_x0ok
        DEC band_x0
sb_x0ok:
        LDA band_x1
        SEC
        SBC #1
        STA t1              ; rightmost column written (0..39)
        LDX band_top
        LDA #0
        STA t0
sb_row:
        LDA scr_hi,X
        ORA #>COLORS
        STA sb_s0+2
        STA sb_s1+2
        STA sb_d0+2
        STA sb_d1+2
        STA sb_os+2
        STA sb_od+2
        STA sb_put+2
        LDA scr_lo,X        ; (never >= $FE, so +1/+2 never carry)
        STA sb_d0+1
        STA sb_od+1
        STA sb_put+1
        CLC
        ADC #1
        STA sb_s0+1
        STA sb_os+1
        STA sb_d1+1
        ADC #1
        STA sb_s1+1
        LDY band_x0
        CPY t1
        BCS sb_edge
        TYA
        EOR t1
        AND #1
        BEQ sb_copy         ; even count: straight into 2x unrolled loop
sb_os:
        LDA COLORS+1,Y
sb_od:
        STA COLORS,Y
        INY
        CPY t1
        BEQ sb_edge
sb_copy:
sb_s0:
        LDA COLORS+1,Y
sb_d0:
        STA COLORS,Y
sb_s1:
        LDA COLORS+2,Y
sb_d1:
        STA COLORS+1,Y
        INY
        INY
        CPY t1
        BNE sb_copy
sb_edge:
        LDY t0
        LDA band_new,Y
        LDY t1
sb_put:
        STA COLORS,Y
        INX
        INC t0
        LDA t0
        CMP band_rows
        BNE sb_row
        LDA band_hold
        BEQ sb_shrink
        DEC band_hold
        RTS
sb_shrink:
        DEC band_x1
        BNE sb_done
        LDA #0
        STA band_rows
sb_done:
        RTS
; Two rows of the shown screen, moved left, into the other one, each frame
; (11 frames of the 15 non-flip frames between swaps).
cs_rows:
        LDA #2
        STA t0
cs_row:
        LDA scr_lo,X
        STA cs_d0+1
        CLC
        ADC #1
        STA cs_s0+1
        STA cs_d1+1
        ADC #1
        STA cs_s1+1
        STA cs_d2+1
        LDA scr_lo,X
        ADC #3
        STA cs_s2+1
        LDA scr_hi,X
        CLC
        ADC front
        STA cs_s0+2
        STA cs_s1+2
        STA cs_s2+2
        LDA scr_hi,X
        CLC
        ADC back
        STA cs_d0+2
        STA cs_d1+2
        STA cs_d2+2
        LDY #0
cs_copy:
cs_s0:
        LDA SCREEN_A+1,Y
cs_d0:
        STA SCREEN_B,Y
cs_s1:
        LDA SCREEN_A+2,Y
cs_d1:
        STA SCREEN_B+1,Y
cs_s2:
        LDA SCREEN_A+3,Y
cs_d2:
        STA SCREEN_B+2,Y
        INY
        INY
        INY
        CPY #39
        BNE cs_copy
        INX
        CPX #21
        BEQ cs_last
        DEC t0
        BNE cs_row
cs_last:
        STX copy_row
        RTS
; Fills both screens from the stage, as at the start of a stage, a column
; at a time.
fill_screen:
        LDA #0
        STA t8
fs_col:
        JSR render_column_data
        ; colbuf -> column t8 of both screens
        LDX #0
fs_row:
        LDA scr_lo,X
        CLC
        ADC t8
        STA ptr
        STA ptr2
        LDA scr_hi,X
        ADC #>SCREEN_A
        STA ptr+1
        ADC #$38            ; screen B is $3800 after screen A
        STA ptr2+1
        LDY #0
        LDA colbuf,X
        STA (ptr),Y
        STA (ptr2),Y
        INX
        CPX #21
        BNE fs_row
        LDX t8
        LDA new_floor
        STA col_floor,X
        LDA new_ceil
        STA col_ceil,X
        INC t8
        LDA t8
        CMP #40
        BNE fs_col
        RTS

; ---------------------------------------------------------------------------
; The terrain, a column at a time
; ---------------------------------------------------------------------------
render_column:
        JSR render_column_data
        LDX #0
rc_put:
        LDA scr_lo,X
        CLC
        ADC #39
        STA ptr
        LDA scr_hi,X
        ADC back
        STA ptr+1
        LDY #0
        LDA colbuf,X
        STA (ptr),Y
        INX
        CPX #21
        BNE rc_put
        RTS

; The next 8x8-aligned column of the stage into COLBUF (and BAND_NEW, NEW_FLOOR).
render_column_data:
        JSR column_data
        ; Clear open sky (stars are drawn in screen space, never baked into scrolling terrain).
        LDX #20
        LDA #C_SKY
rd_sky:
        STA colbuf,X
        DEX
        BPL rd_sky
        ; Compute new_floor = 200 - cf_rows*8, new_ceil = cc_rows*8 + 32
        LDA cf_rows
        ASL
        ASL
        ASL
        STA t0
        LDA #200
        SEC
        SBC t0
        STA new_floor
        LDA cc_rows
        ASL
        ASL
        ASL
        CLC
        ADC #32
        STA new_ceil
        ; Precompute deterministic PCB interior tiles for this world_col:
        ; t2 = depth 1 (pcb_row1), t3 = depth 2 (pcb_row2), t4 = depth 3 (pcb_row3)
        LDA world_col
        AND #7
        TAX
        LDA pcb_row1,X
        STA t2
        LDA world_col
        CLC
        ADC #3
        AND #7
        TAX
        LDA pcb_row2,X
        STA t3
        LDA world_col
        CLC
        ADC #5
        AND #7
        TAX
        LDA pcb_row3,X
        STA t4
        ; --- Floor ---
        LDA cf_rows
        BNE rd_has_floor
        JMP rd_ceiling
rd_has_floor:
        LDA #21
        SEC
        SBC cf_rows
        TAX                 ; X = fr (first solid floor row)
        STX t5
        ; Ground-hugging 1-row braided floor cable boot right beside a retro PC's lower base
        ; (non-solid $B0-$BF tile; open flight sky stays 100% unobstructed)
        LDA cf_style
        CMP #FS_SHRINE_L
        BNE rd_ck_sr
        LDA run_pos
        BEQ rd_no_boot
        LDA #C_BG_CABLE_UR
        BNE rd_put_boot
rd_ck_sr:
        CMP #FS_SHRINE_R
        BNE rd_no_boot
        LDA run_pos
        BNE rd_no_boot
        LDA #C_BG_CABLE_UL
rd_put_boot:
        STA t6
        TXA
        SEC
        SBC #1
        CMP cc_rows
        BCC rd_no_boot
        BEQ rd_no_boot
        TAY
        LDA t6
        STA colbuf,Y
rd_no_boot:
        LDA cf_style
        CMP #FS_PILLAR
        BNE rd_f_not_pil
        LDA #C_PILLAR_CAP_F
        STA colbuf,X
        INX
        CPX #21
        BCS rd_to_ceil
        JSR pillar_tile
rd_fpil:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_fpil
rd_to_ceil:
        JMP rd_ceiling
rd_f_not_pil:
        CMP #FS_EDGE_L
        BNE rd_f_not_el
        LDA #C_CORNER_FL
        STA colbuf,X
        LDA #C_WALL_FL
        BNE rd_f_fill
rd_f_not_el:
        CMP #FS_EDGE_R
        BNE rd_f_std
        LDA #C_CORNER_FR
        STA colbuf,X
        LDA #C_WALL_FR
rd_f_fill:
        INX
        CPX #21
        BCS rd_to_ceil
rd_f_floop:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_f_floop
        BCS rd_to_ceil
rd_f_std:
        ; Pick floor surface tile & optional depth-1 override (t1) by cf_style
        LDA t2
        STA t1              ; default depth-1 interior = pcb_row1
        LDA cf_style
        BEQ rd_to_flat
        CMP #FS_SLOPE_U
        BNE rd_fs1
        LDA #C_INNER_FL
        STA t1
        LDA #C_SLOPE_FU
        JMP rd_f_draw
rd_fs1:
        CMP #FS_SLOPE_D
        BNE rd_fs2
        LDA #C_INNER_FR
        STA t1
        LDA #C_SLOPE_FD
        JMP rd_f_draw
rd_fs2:
        CMP #FS_DOME
        BNE rd_fs3
        LDY run_pos
        LDA dome_tiles,Y
        JMP rd_f_draw
rd_fs3:
        CMP #FS_DECK
        BNE rd_fs4
        LDA #C_PCB_BUS_H
        STA t1
        LDA #C_PCB_DECK_C
        JMP rd_f_draw
rd_to_flat:
        JMP rd_fs_flat
rd_fs4:
        CMP #FS_SHRINE_L
        BNE rd_fs5
        LDA run_pos
        BNE rd_fsl1
        LDA #C_CABLE_BUS_L
        STA t1
        LDA #C_PCB_DECK_C
        BNE rd_f_draw
rd_fsl1:
        LDA #C_PCB_BUS_H
        STA t1
        LDA #C_CABLE_F_L
        BNE rd_f_draw
rd_fs5:
        CMP #FS_SHRINE_R
        BNE rd_fs6
        LDA run_pos
        BEQ rd_fsr0
        LDA #C_CABLE_BUS_R
        STA t1
        LDA #C_PCB_DECK_C
        BNE rd_f_draw
rd_fsr0:
        LDA #C_PCB_BUS_H
        STA t1
        LDA #C_CABLE_F_R
        BNE rd_f_draw
rd_fs6:
        CMP #FS_PLINTH
        BNE rd_fs_flat
        ; Depth-1: centered glowing LED power core directly under the retro PC
        LDA run_len
        LSR
        STA t6
        CMP run_pos
        BEQ rd_fpl_port
        LDA run_len
        CMP #6
        BCC rd_fpl_bus
        LDY t6
        DEY
        CPY run_pos
        BEQ rd_fpl_port
rd_fpl_bus:
        LDA #C_PCB_BUS_H
        BNE rd_fpl_d1
rd_fpl_port:
        LDA #C_PLINTH_PORT
rd_fpl_d1:
        STA t1
        LDA run_pos
        BEQ rd_fpl_l
        LDA run_left
        BEQ rd_fpl_r
        LDA #C_PLINTH_M
        BNE rd_f_draw
rd_fpl_l:
        LDA #C_PLINTH_L
        BNE rd_f_draw
rd_fpl_r:
        LDA #C_PLINTH_R
        BNE rd_f_draw
rd_fs_flat:
        LDA #C_SURF_F
rd_f_draw:
        STA colbuf,X        ; depth 0: surface
        INX
        CPX #21
        BCS rd_ceiling
        LDA t1              ; depth 1
        STA colbuf,X
        INX
        CPX #21
        BCS rd_ceiling
        LDA t3              ; depth 2
        STA colbuf,X
        INX
        CPX #21
        BCS rd_ceiling
        LDA t4              ; depth 3
        STA colbuf,X
        INX
        CPX #21
        BCS rd_ceiling
        LDA #C_PCB_DEEP     ; depth 4+
rd_fdeep:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_fdeep

        ; --- Ceiling ---
rd_ceiling:
        LDA cc_rows
        BNE rd_has_ceil
        JMP rd_over
rd_has_ceil:
        TAX
        DEX                 ; X = cr (bottom solid ceiling row)
        LDA cc_style
        CMP #CS_PILLAR
        BNE rd_c_not_pil
        LDA #C_PILLAR_CAP_C
        STA colbuf,X
        DEX
        BMI rd_over
        JSR pillar_tile
rd_cpil:
        STA colbuf,X
        DEX
        BPL rd_cpil
        BMI rd_over
rd_c_not_pil:
        CMP #CS_EDGE_L
        BNE rd_c_not_el
        LDA #C_CORNER_CL
        STA colbuf,X
        LDA #C_WALL_CL
        BNE rd_c_fill
rd_c_not_el:
        CMP #CS_EDGE_R
        BNE rd_c_std
        LDA #C_CORNER_CR
        STA colbuf,X
        LDA #C_WALL_CR
rd_c_fill:
        DEX
        BMI rd_over
rd_c_floop:
        STA colbuf,X
        DEX
        BPL rd_c_floop
        BMI rd_over
rd_c_std:
        BEQ rd_cs_flat
        CMP #CS_SLOPE_D
        BNE rd_cs1
        LDA #C_SLOPE_CD
        BNE rd_c_draw
rd_cs1:
        CMP #CS_SLOPE_U
        BNE rd_cs2
        LDA #C_SLOPE_CU
        BNE rd_c_draw
rd_cs2:
        CMP #CS_GANTRY
        BNE rd_cs_flat
        LDA run_pos
        BEQ rd_cg_end
        LDA run_left
        BEQ rd_cg_end
        LDA #C_GANTRY_M
        BNE rd_c_draw
rd_cg_end:
        LDA #C_GANTRY_L
        BNE rd_c_draw
rd_cs_flat:
        LDA #C_CSURF_F
rd_c_draw:
        STA colbuf,X        ; depth 0: ceiling surface
        DEX
        BMI rd_over
        LDA t2              ; depth 1
        STA colbuf,X
        DEX
        BMI rd_over
        LDA t3              ; depth 2
        STA colbuf,X
        DEX
        BMI rd_over
        LDA t4              ; depth 3
        STA colbuf,X
        DEX
        BMI rd_over
        LDA #C_PCB_DEEP     ; depth 4+
rd_cdeep:
        STA colbuf,X
        DEX
        BPL rd_cdeep

rd_over:
        ; default colours of the band, if one is moving
        LDA band_rows
        BEQ rd_noband
        TAX
        DEX
        LDA play_cram
rd_band:
        STA band_new,X
        DEX
        BPL rd_band
rd_noband:
        JSR overlay_prop
        JSR overlay_boss
        INC world_col
        BNE rd_done
        INC world_col+1
rd_done:
        RTS

dome_tiles:
        BYTE C_DOME_L,C_DOME_M,C_DOME_R

; A cylindrical conduit pillar: its left, right or single column.
pillar_tile:
        LDA run_len
        CMP #1
        BEQ pil_one
        LDA run_pos
        BEQ pil_left
        LDA #C_PILLAR_R
        RTS
pil_left:
        LDA #C_PILLAR_L
        RTS
pil_one:
        LDA #C_PILLAR_1
        RTS

; The next column's 8x8-aligned floor/ceiling rows & styles from the stage's runs:
; Byte 0 = (cf_style << 4) | cf_rows, Byte 1 = (cc_style << 4) | cc_rows, Byte 2 = len.
column_data:
        LDA run_left
        BNE cd_same
        LDY #0
        LDA (run_ptr),Y
        CMP #$FF
        BEQ cd_end          ; past the end: the arena goes on
        TAX
        AND #$0F
        STA cf_rows
        TXA
        LSR
        LSR
        LSR
        LSR
        STA cf_style
        INY
        LDA (run_ptr),Y
        TAX
        AND #$0F
        STA cc_rows
        TXA
        LSR
        LSR
        LSR
        LSR
        STA cc_style
        INY
        LDA (run_ptr),Y
        STA run_left
        STA run_len
        LDA run_ptr
        CLC
        ADC #3
        STA run_ptr
        BCC cd_new
        INC run_ptr+1
cd_new:
        LDA #0
        STA run_pos
        BEQ cd_take
cd_same:
        INC run_pos
cd_take:
        DEC run_left
        RTS
cd_end:
        LDA #1
        STA cf_rows
        STA cc_rows
        LDA #0
        STA cf_style
        STA cc_style
        RTS

; ---------------------------------------------------------------------------
; Things drawn into the screen
; ---------------------------------------------------------------------------
; Puts character A at row X, column Y of the shown screen in colour
; obj_colour, saving what was there. With obj_air set, only over open sky.
put_cell:
        STA pc_char
        CPY #40
        BCS pc_skip
        CPX #21+4
        BCS pc_skip
        LDA scr_lo,X
        STA ptr
        STA cptr
        LDA scr_hi,X
        CLC
        ADC front
        STA ptr+1
        LDA scr_hi,X
        ORA #>COLORS
        STA cptr+1
        LDA (ptr),Y
        LDX obj_air
        BEQ pc_any
        TAX
        LDA air,X
        BEQ pc_skip
        TXA
pc_any:
        LDX obj_n
        CPX #MAX_OBJ
        BCS pc_skip
        STA obj_ch,X
        LDA (cptr),Y
        STA obj_co,X
        TYA
        CLC
        ADC ptr
        STA obj_lo,X
        LDA ptr+1
        ADC #0
        STA obj_hi,X
        INC obj_n
        LDA pc_char
        STA (ptr),Y
        LDA obj_colour
        STA (cptr),Y
pc_skip:
        RTS

; Takes out this frame's objects, down to the card under them.
; Uses single-cycle EOR mask ($DC for SCREEN_A, $E4 for SCREEN_B) to map
; screen high byte directly to Color RAM without CLC/ADC!
erase_objects:
        LDX obj_n
        CPX card_n
        BEQ eo_done
eo_loop:
        DEX
        LDA obj_lo,X
        STA eo_s+1
        STA eo_c+1
        LDA obj_hi,X
        STA eo_s+2
eo_e:
        EOR #$DC            ; patched by FRONT_TABLES (front ^ >COLORS)
        STA eo_c+2
        LDA obj_ch,X
eo_s:
        STA SCREEN_A
        LDA obj_co,X
eo_c:
        STA COLORS
        CPX card_n
        BNE eo_loop
eo_done:
        STX obj_n
        RTS

; For drawing into the screen shown: its rows (FROW_HI), the fast EOR mask
; for ERASE_OBJECTS, and DRAW_STARS's precomputed row high-byte table.
front_tables:
        LDA front
        STA frow_front
        LDX #24
ft_row:
        LDA scr_hi,X
        CLC
        ADC front
        STA frow_hi,X
        DEX
        BPL ft_row
        LDA front
        EOR #>COLORS
        STA eo_e+1
        LDA front
        CMP #>SCREEN_A
        BEQ ft_sta
        LDA #<star_rhi_b
        BNE ft_sts
ft_sta:
        LDA #<star_rhi_a
ft_sts:
        STA dst_rhi+1
        RTS
; The overlays: an old computer or the boss, drawn over the column as it is
; made, with their colours for the band.
overlay_prop:
        LDA prop_on
        BNE op_draw
        LDA world_col
        CMP next_prop_col
        BNE op_none
        LDA world_col+1
        CMP next_prop_col+1
        BNE op_none
        JSR start_prop
op_draw:
        ; Raise effective column floor to the retro PC's top so patrolling robots
        ; turn cleanly at its flanks and invulnerable ship nudges clear over it!
        LDA prop_row
        ASL
        ASL
        ASL
        CLC
        ADC #32
        CMP new_floor
        BCS op_nf_ok
        STA new_floor
op_nf_ok:
        LDA prop_map
        STA ptr
        LDA prop_map+1
        STA ptr+1
        LDA prop_cram
        STA ptr2
        LDA prop_cram+1
        STA ptr2+1
        LDX prop_row
        LDA #0
        STA t0
op_row:
        LDY #0
        LDA (ptr),Y
        CMP #C_SKY
        BEQ op_empty
        STA colbuf,X
        LDA (ptr2),Y
        LDY t0
        STA band_new,Y
op_empty:
        LDA ptr
        CLC
        ADC prop_w
        STA ptr
        BCC op_c
        INC ptr+1
op_c:
        LDA ptr2
        CLC
        ADC prop_w
        STA ptr2
        BCC op_c2
        INC ptr2+1
op_c2:
        INX
        INC t0
        LDA t0
        CMP prop_h
        BNE op_row
        ; on to its next column
        INC prop_map
        BNE op_m
        INC prop_map+1
op_m:
        INC prop_cram
        BNE op_k
        INC prop_cram+1
op_k:
        DEC prop_left
        BNE op_none
        LDA #0
        STA prop_on
        JSR next_prop
op_none:
        RTS

overlay_boss:
        LDA boss_draw
        BEQ ob_none
        BMI ob_draw
        LDA world_col
        CMP boss_col
        BNE ob_none
        LDA world_col+1
        CMP boss_col+1
        BNE ob_none
        LDA #$FF
        STA boss_draw
ob_draw:
        LDA boss_mapp
        STA ptr
        LDA boss_mapp+1
        STA ptr+1
        LDA boss_cramp
        STA ptr2
        LDA boss_cramp+1
        STA ptr2+1
        LDX boss_row
        LDA #0
        STA t0
ob_row:
        LDY #0
        LDA (ptr),Y
        CMP #C_SKY
        BEQ ob_empty
        STA colbuf,X
        LDA (ptr2),Y
        LDY t0
        STA band_new,Y
ob_empty:
        LDA ptr
        CLC
        ADC boss_w
        STA ptr
        BCC ob_c
        INC ptr+1
ob_c:
        LDA ptr2
        CLC
        ADC boss_w
        STA ptr2
        BCC ob_c2
        INC ptr2+1
ob_c2:
        INX
        INC t0
        LDA t0
        CMP boss_h
        BNE ob_row
        INC boss_mapp
        BNE ob_m
        INC boss_mapp+1
ob_m:
        INC boss_cramp
        BNE ob_k
        INC boss_cramp+1
ob_k:
        DEC boss_left
        BNE ob_none
        LDA #0
        STA boss_draw
ob_none:
        RTS
mod_1:
; ---- the multiplexer's setters, one for each hardware sprite (build.mjs)
ss_lo:  BYTE <(ss_0-1),<(ss_1-1),<(ss_2-1),<(ss_3-1),<(ss_4-1),<(ss_5-1),<(ss_6-1),<(ss_7-1)
ss_hi:  BYTE >(ss_0-1),>(ss_1-1),>(ss_2-1),>(ss_3-1),>(ss_4-1),>(ss_5-1),>(ss_6-1),>(ss_7-1)
ss_0:
        LDA vs_x,Y
        STA VIC+$0
        LDA vs_y,Y
        STA VIC+$1
        LDA vs_ptr,Y
        STA SCREEN_A+$3F8
        STA SCREEN_B+$3F8
        LDA vs_col,Y
        STA VIC+$27
        LDA vs_xhi,Y
        BEQ ss_0_lo
        LDA VIC+$10
        ORA #$1
        BNE ss_0_hi
ss_0_lo:
        LDA VIC+$10
        AND #$FE
ss_0_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+0
        BNE ss_0_attr
        RTS
ss_0_attr:
        LDY #0
        JMP ss_attr
ss_1:
        LDA vs_x,Y
        STA VIC+$2
        LDA vs_y,Y
        STA VIC+$3
        LDA vs_ptr,Y
        STA SCREEN_A+$3F9
        STA SCREEN_B+$3F9
        LDA vs_col,Y
        STA VIC+$28
        LDA vs_xhi,Y
        BEQ ss_1_lo
        LDA VIC+$10
        ORA #$2
        BNE ss_1_hi
ss_1_lo:
        LDA VIC+$10
        AND #$FD
ss_1_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+1
        BNE ss_1_attr
        RTS
ss_1_attr:
        LDY #1
        JMP ss_attr
ss_2:
        LDA vs_x,Y
        STA VIC+$4
        LDA vs_y,Y
        STA VIC+$5
        LDA vs_ptr,Y
        STA SCREEN_A+$3FA
        STA SCREEN_B+$3FA
        LDA vs_col,Y
        STA VIC+$29
        LDA vs_xhi,Y
        BEQ ss_2_lo
        LDA VIC+$10
        ORA #$4
        BNE ss_2_hi
ss_2_lo:
        LDA VIC+$10
        AND #$FB
ss_2_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+2
        BNE ss_2_attr
        RTS
ss_2_attr:
        LDY #2
        JMP ss_attr
ss_3:
        LDA vs_x,Y
        STA VIC+$6
        LDA vs_y,Y
        STA VIC+$7
        LDA vs_ptr,Y
        STA SCREEN_A+$3FB
        STA SCREEN_B+$3FB
        LDA vs_col,Y
        STA VIC+$2A
        LDA vs_xhi,Y
        BEQ ss_3_lo
        LDA VIC+$10
        ORA #$8
        BNE ss_3_hi
ss_3_lo:
        LDA VIC+$10
        AND #$F7
ss_3_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+3
        BNE ss_3_attr
        RTS
ss_3_attr:
        LDY #3
        JMP ss_attr
ss_4:
        LDA vs_x,Y
        STA VIC+$8
        LDA vs_y,Y
        STA VIC+$9
        LDA vs_ptr,Y
        STA SCREEN_A+$3FC
        STA SCREEN_B+$3FC
        LDA vs_col,Y
        STA VIC+$2B
        LDA vs_xhi,Y
        BEQ ss_4_lo
        LDA VIC+$10
        ORA #$10
        BNE ss_4_hi
ss_4_lo:
        LDA VIC+$10
        AND #$EF
ss_4_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+4
        BNE ss_4_attr
        RTS
ss_4_attr:
        LDY #4
        JMP ss_attr
ss_5:
        LDA vs_x,Y
        STA VIC+$A
        LDA vs_y,Y
        STA VIC+$B
        LDA vs_ptr,Y
        STA SCREEN_A+$3FD
        STA SCREEN_B+$3FD
        LDA vs_col,Y
        STA VIC+$2C
        LDA vs_xhi,Y
        BEQ ss_5_lo
        LDA VIC+$10
        ORA #$20
        BNE ss_5_hi
ss_5_lo:
        LDA VIC+$10
        AND #$DF
ss_5_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+5
        BNE ss_5_attr
        RTS
ss_5_attr:
        LDY #5
        JMP ss_attr
ss_6:
        LDA vs_x,Y
        STA VIC+$C
        LDA vs_y,Y
        STA VIC+$D
        LDA vs_ptr,Y
        STA SCREEN_A+$3FE
        STA SCREEN_B+$3FE
        LDA vs_col,Y
        STA VIC+$2D
        LDA vs_xhi,Y
        BEQ ss_6_lo
        LDA VIC+$10
        ORA #$40
        BNE ss_6_hi
ss_6_lo:
        LDA VIC+$10
        AND #$BF
ss_6_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+6
        BNE ss_6_attr
        RTS
ss_6_attr:
        LDY #6
        JMP ss_attr
ss_7:
        LDA vs_x,Y
        STA VIC+$E
        LDA vs_y,Y
        STA VIC+$F
        LDA vs_ptr,Y
        STA SCREEN_A+$3FF
        STA SCREEN_B+$3FF
        LDA vs_col,Y
        STA VIC+$2E
        LDA vs_xhi,Y
        BEQ ss_7_lo
        LDA VIC+$10
        ORA #$80
        BNE ss_7_hi
ss_7_lo:
        LDA VIC+$10
        AND #$7F
ss_7_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+7
        BNE ss_7_attr
        RTS
ss_7_attr:
        LDY #7
        JMP ss_attr
; The first eight entries of the display list, from X up to it_end, at the top of the
; screen: entry n is hardware sprite n, batching all eight X bit-8 flags into one $D010 write.
set_eight:
        LDA #0
        STA se_msb
        CPX it_end
        BNE se_0_go
        JMP se_done
se_0_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$0
        LDA vs_y,Y
        STA VIC+$1
        LDA vs_ptr,Y
        STA SCREEN_A+$3F8
        STA SCREEN_B+$3F8
        LDA vs_col,Y
        STA VIC+$27
        LDA vs_xhi,Y
        BEQ se_0_lo
        LDA se_msb
        ORA #$1
        STA se_msb
se_0_lo:
        LDA vs_flags,Y
        CMP hw_attr+0
        BEQ se_0_ok
        LDY #0
        JSR ss_attr
se_0_ok:
        INX
        CPX it_end
        BNE se_1_go
        JMP se_done
se_1_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$2
        LDA vs_y,Y
        STA VIC+$3
        LDA vs_ptr,Y
        STA SCREEN_A+$3F9
        STA SCREEN_B+$3F9
        LDA vs_col,Y
        STA VIC+$28
        LDA vs_xhi,Y
        BEQ se_1_lo
        LDA se_msb
        ORA #$2
        STA se_msb
se_1_lo:
        LDA vs_flags,Y
        CMP hw_attr+1
        BEQ se_1_ok
        LDY #1
        JSR ss_attr
se_1_ok:
        INX
        CPX it_end
        BNE se_2_go
        JMP se_done
se_2_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$4
        LDA vs_y,Y
        STA VIC+$5
        LDA vs_ptr,Y
        STA SCREEN_A+$3FA
        STA SCREEN_B+$3FA
        LDA vs_col,Y
        STA VIC+$29
        LDA vs_xhi,Y
        BEQ se_2_lo
        LDA se_msb
        ORA #$4
        STA se_msb
se_2_lo:
        LDA vs_flags,Y
        CMP hw_attr+2
        BEQ se_2_ok
        LDY #2
        JSR ss_attr
se_2_ok:
        INX
        CPX it_end
        BNE se_3_go
        JMP se_done
se_3_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$6
        LDA vs_y,Y
        STA VIC+$7
        LDA vs_ptr,Y
        STA SCREEN_A+$3FB
        STA SCREEN_B+$3FB
        LDA vs_col,Y
        STA VIC+$2A
        LDA vs_xhi,Y
        BEQ se_3_lo
        LDA se_msb
        ORA #$8
        STA se_msb
se_3_lo:
        LDA vs_flags,Y
        CMP hw_attr+3
        BEQ se_3_ok
        LDY #3
        JSR ss_attr
se_3_ok:
        INX
        CPX it_end
        BNE se_4_go
        JMP se_done
se_4_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$8
        LDA vs_y,Y
        STA VIC+$9
        LDA vs_ptr,Y
        STA SCREEN_A+$3FC
        STA SCREEN_B+$3FC
        LDA vs_col,Y
        STA VIC+$2B
        LDA vs_xhi,Y
        BEQ se_4_lo
        LDA se_msb
        ORA #$10
        STA se_msb
se_4_lo:
        LDA vs_flags,Y
        CMP hw_attr+4
        BEQ se_4_ok
        LDY #4
        JSR ss_attr
se_4_ok:
        INX
        CPX it_end
        BNE se_5_go
        JMP se_done
se_5_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$A
        LDA vs_y,Y
        STA VIC+$B
        LDA vs_ptr,Y
        STA SCREEN_A+$3FD
        STA SCREEN_B+$3FD
        LDA vs_col,Y
        STA VIC+$2C
        LDA vs_xhi,Y
        BEQ se_5_lo
        LDA se_msb
        ORA #$20
        STA se_msb
se_5_lo:
        LDA vs_flags,Y
        CMP hw_attr+5
        BEQ se_5_ok
        LDY #5
        JSR ss_attr
se_5_ok:
        INX
        CPX it_end
        BNE se_6_go
        JMP se_done
se_6_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$C
        LDA vs_y,Y
        STA VIC+$D
        LDA vs_ptr,Y
        STA SCREEN_A+$3FE
        STA SCREEN_B+$3FE
        LDA vs_col,Y
        STA VIC+$2D
        LDA vs_xhi,Y
        BEQ se_6_lo
        LDA se_msb
        ORA #$40
        STA se_msb
se_6_lo:
        LDA vs_flags,Y
        CMP hw_attr+6
        BEQ se_6_ok
        LDY #6
        JSR ss_attr
se_6_ok:
        INX
        CPX it_end
        BNE se_7_go
        JMP se_done
se_7_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$E
        LDA vs_y,Y
        STA VIC+$F
        LDA vs_ptr,Y
        STA SCREEN_A+$3FF
        STA SCREEN_B+$3FF
        LDA vs_col,Y
        STA VIC+$2E
        LDA vs_xhi,Y
        BEQ se_7_lo
        LDA se_msb
        ORA #$80
        STA se_msb
se_7_lo:
        LDA vs_flags,Y
        CMP hw_attr+7
        BEQ se_7_ok
        LDY #7
        JSR ss_attr
se_7_ok:
        INX
se_done:
        LDA se_msb
        STA VIC+$10
        RTS
mod_2:
; ===========================================================================
; THE GAME: one frame at a time
; ===========================================================================
main:
        JSR title_start
main_loop:
        JSR wait_frame
        JSR screen_work
        JSR read_joystick
        INC state_t
        BNE ml_t
        INC state_t+1
ml_t:
        JSR run_state
        JSR build_display
        JSR update_hud
        JMP main_loop

run_state:
        LDX state
        LDA state_hi,X
        PHA
        LDA state_lo,X
        PHA
        RTS

state_lo:
        BYTE <(do_title-1),<(do_ready-1),<(do_play-1),<(do_warning-1),<(do_boss-1)
        BYTE <(do_clear-1),<(do_over-1),<(do_initials-1),<(do_scores-1)
state_hi:
        BYTE >(do_title-1),>(do_ready-1),>(do_play-1),>(do_warning-1),>(do_boss-1)
        BYTE >(do_clear-1),>(do_over-1),>(do_initials-1),>(do_scores-1)

; A = the state to go to
enter_state:
        STA state
        LDA #0
        STA state_t
        STA state_t+1
        LDA #1
        STA card_dirty      ; its card
        RTS

read_joystick:
        LDA joy
        STA joy_was
        LDA JOYSTICK
        EOR #$FF
        AND #%00011111
        STA joy
        EOR joy_was
        AND joy
        STA joy_new         ; just pressed this frame
        RTS

; ---------------------------------------------------------------------------
; The title: the first stage's world going by, the name, and the best pilots
; ---------------------------------------------------------------------------
title_start:
        LDA #TUNE_STOP
        STA tune_req
        LDA #0
        STA stage_index
        STA score
        STA score+1
        STA score+2
        STA score+3
        JSR setup_stage
        LDA #0
        STA p_alive
        STA scrolling       ; the title is still
        LDA #22             ; no scroll pending: skip redundant copy_step/card redraws
        STA copy_row
        LDA #$1B            ; display back on after setup_stage
        STA VIC+$11
        ; the high score: the table's best
        LDA hs_score0
        STA hi_score
        LDA hs_score1
        STA hi_score+1
        LDA hs_score2
        STA hi_score+2
        LDA hs_score3
        STA hi_score+3
        LDA #ST_TITLE
        JMP enter_state

do_title:
        LDA state_t+1
        CMP #3              ; about 15 seconds: the title afresh
        BCC tt_go
        JMP title_start
tt_go:
        LDA state_t+1       ; deaf to fire for the first 30 frames
        BNE tt_ready
        LDA state_t
        CMP #30
        BCC tt_wait
tt_ready:
        LDA joy_new
        AND #JOY_FIRE
        BEQ tt_wait
        JMP new_game
tt_wait:
        RTS

; ---------------------------------------------------------------------------
; A new game, and each stage
; ---------------------------------------------------------------------------
new_game:
        LDA #0
        STA score
        STA score+1
        STA score+2
        STA score+3
        STA p_speed
        STA p_pods
        STA new_entry
        LDA #FIRST_STAGE
        STA stage_index
        LDA #1
        STA p_weapon
        LDA #START_LIVES
        STA lives
        LDA #$00            ; the first extra ship at 20000
        STA next_life
        LDA #$02
        STA next_life+1
        LDA #0
        STA next_life+2
        LDA #SFX_SELECT
        JSR sfx_play
        JMP start_stage

start_stage:
        JSR setup_stage
        JSR draw_stage_intro
        LDA #22             ; keep copy_step idle during GET READY (no 41k-cycle card redraws!)
        STA copy_row
        LDA #$1B            ; display back on now that screen & intro are ready
        STA VIC+$11
        ; the ship flies in
        LDA #12
        STA p_x
        LDA #110
        STA p_y
        LDA #0
        STA p_xf
        STA p_yf
        STA p_charge
        STA p_held
        STA p_cool
        STA respawn_in
        LDA #1
        STA p_alive
        STA p_flyin
        STA no_miss
        LDA #120
        STA p_invuln
        LDA #0              ; the world waits while GET READY shows
        STA scrolling
        LDA stage5
        STA tune_req        ; its tune, which begins with the ramp in
        LDA #ST_READY
        JMP enter_state

; The stage's world, looks and difficulty, from stage_index (0, 1, ...)
setup_stage:
        LDA #0
        STA VIC+$15
        STA scrolling
        LDA #$0B            ; blank screen while rebuilding the 40x21 playfield cleanly
        STA VIC+$11
        LDA stage_index
        LDX #0
ss_mod:
        CMP #5
        BCC ss_got
        SBC #5
        INX
        BNE ss_mod
ss_got:
        STA stage5
        STX loop
        ; its colours
        TAX
        LDA look_sky,X
        STA top_d021
        STA VIC+$21
        LDA look_dark,X
        STA top_d022
        LDA look_mid,X
        STA top_d023
        LDA look_light,X
        ORA #MULTI
        STA play_cram
        LDA look_flesh,X
        STA col_flesh
        LDA look_armour,X
        STA col_armour
        LDA #LIGHT_GREY
        STA col_metal
        LDA look_eye,X
        STA col_eye
        LDA #$10            ; multicolour, 38 columns
        STA mode_d016
        ; its data
        LDA stage_runs_lo,X
        STA run_ptr
        LDA stage_runs_hi,X
        STA run_ptr+1
        LDA stage_props_lo,X
        STA props_ptr
        LDA stage_props_hi,X
        STA props_ptr+1
        LDA stage_waves_lo,X
        STA wave_ptr
        LDA stage_waves_hi,X
        STA wave_ptr+1
        LDA stage_spots_lo,X
        STA spots_ptr
        LDA stage_spots_hi,X
        STA spots_ptr+1
        LDA stage_length_lo,X
        STA stage_len
        LDA stage_length_hi,X
        STA stage_len+1
        LDA stage_arena_lo,X
        STA arena_col
        LDA stage_arena_hi,X
        STA arena_col+1
        JSR difficulty
        JSR restore_terrain
        JSR clear_objects
        JSR next_prop
        JSR first_wave
        ; the screens, from the stage's first 40 columns
        LDA #0
        STA world_col
        STA world_col+1
        STA run_left
        STA prop_on
        STA band_rows
        STA boss_draw
        STA scroll_x
        STA scroll_x+1
        STA scroll_sub
        STA flip_now
        LDX #MAX_STARS-1
ss_stars:
        LDA star_init_lo,X
        STA star_x,X
        LDA star_init_hi,X
        STA star_xh,X
        DEX
        BPL ss_stars
        LDA #$FF
        STA star_last_xs
        LDA #7
        STA show_xscroll
        STA disp_xscroll
        LDA #>SCREEN_A
        STA front
        LDA #>SCREEN_B
        STA back
        JSR fill_screen
        LDA #0
        STA copy_row
        ; colour RAM: the playfield in the rock's light colour
        LDX #0
        LDA play_cram
ss_cram:
        STA COLORS,X
        STA COLORS+$100,X
        STA COLORS+$200,X
        INX
        BNE ss_cram
        LDX #(21*40-$300)-1
ss_cram2:
        STA COLORS+$300,X
        DEX
        BPL ss_cram2
        JSR draw_hud
        LDA #1
        STA scrolling
        RTS

; How hard stage_index is, as in the web game: bullet speed 1.25+0.14i
; pixels a frame, fire rate 1+0.22i, toughness i/2, boss 110+45i.
difficulty:
        LDA stage_index
        CMP #15
        BCC df_i
        LDA #15
df_i:
        TAX
        STX fire_rate       ; reloads shorten by tables indexed by this
        LDA bspeed_tab,X    ; bullet speed, 64ths of a pixel a frame
        STA b_speed
        LDA chance_tab,X    ; formation flyers' potshots
        STA fire_chance
        TXA
        LSR
        STA toughness
        LDA boss_hp_lo,X
        STA boss_hp_max
        LDA boss_hp_hi,X
        STA boss_hp_max+1
        JMP make_velocities

; Puts back the terrain's characters after a boss has borrowed them.
restore_terrain:
        LDX #0
rt_loop:
        LDA terrain_chars,X
        STA CHARSET+$80*8,X
        LDA terrain_chars+$100,X
        STA CHARSET+$80*8+$100,X
        INX
        BNE rt_loop
        ; and which of their rows are solid ($80-$FF, 128 bytes)
        LDX #127
rt_solid:
        LDA solid_lo_init,X
        STA solid_lo+$80,X
        LDA solid_hi_init,X
        STA solid_hi+$80,X
        DEX
        BPL rt_solid
        RTS

; ---------------------------------------------------------------------------
; The states of a stage
; ---------------------------------------------------------------------------
do_ready:
        JSR update_world
        LDA state_t
        CMP #READY_TIME
        BCC sr_wait
        LDA #0
        STA copy_row        ; start building back buffer from SCREEN_A (with intro) now!
        LDA #1
        STA scrolling
        LDA #ST_PLAY
        JMP enter_state
sr_wait:
        RTS

do_play:
        JSR update_world
        LDA scrolling       ; stopped: that was the last ship
        BEQ sp_on
        ; the end of the stage: the arena
        LDA scroll_x+1
        CMP stage_len+1
        BCC sp_on
        BNE sp_end
        LDA scroll_x
        CMP stage_len
        BCC sp_on
sp_end:
        LDA #0
        STA scrolling
        LDA #TUNE_STOP
        STA tune_req
        LDA #SFX_WARN
        JSR sfx_play
        JSR load_boss       ; the arena is all there is on screen now
        LDA #ST_WARNING
        JMP enter_state
sp_on:
        RTS

do_warning:
        JSR update_world
        JSR slide_stripes
        LDA state_t
        CMP #WARNING_TIME
        BCC sw_wait
        LDA #TUNE_BOSS
        STA tune_req
        JSR boss_enter
        LDA #ST_BOSS
        JMP enter_state
sw_wait:
        RTS

do_boss:
        JSR update_world
        LDA boss_phase
        CMP #BP_GONE
        BNE sb_on
        JMP clear_stage
sb_on:
        RTS

clear_stage:
        LDA #0
        STA bonus
        STA respawn_in
        LDA no_miss
        BEQ cs_nobonus
        LDA #$50            ; no miss: 5000
        STA bonus
        LDA #0
        LDX #$50
        LDY #0
        JSR add_score
cs_nobonus:
        JSR kill_all_enemies
        LDA #TUNE_STOP
        STA tune_req
        LDA #SFX_ONEUP
        JSR sfx_play
        LDA #ST_CLEAR
        JMP enter_state

do_clear:
        JSR update_world
        ; more of the card at 40, 80 and 130 frames
        LDA state_t+1
        BNE sc_card
        LDA state_t
        CMP #40
        BEQ sc_more
        CMP #80
        BEQ sc_more
        CMP #130
        BNE sc_card
sc_more:
        LDA #1
        STA card_dirty
sc_card:
        LDA stage5
        CMP #4
        BEQ sc_long
        LDA #<CLEAR_TIME
        LDX #>CLEAR_TIME
        JMP sc_cmp
sc_long:
        LDA #<CLEAR_TIME_LAST
        LDX #>CLEAR_TIME_LAST
sc_cmp:
        CPX state_t+1
        BCC sc_next
        BNE sc_wait
        CMP state_t
        BCC sc_next
        BEQ sc_next
sc_wait:
        RTS
sc_next:
        INC stage_index
        JMP start_stage

game_over:
        LDA #TUNE_STOP
        STA tune_req
        LDA #0
        STA scrolling
        LDA #ST_OVER
        JMP enter_state

do_over:
        JSR update_world
        LDA state_t+1
        BNE so_next
        LDA state_t
        CMP #250
        BCS so_next
        CMP #60
        BCC so_wait
        LDA joy_new
        AND #JOY_FIRE
        BEQ so_wait
so_next:
        JMP after_game
so_wait:
        RTS

; ---------------------------------------------------------------------------
; The world: everything that happens while a stage is on
; ---------------------------------------------------------------------------
update_world:
        JSR scroll_world
        JSR update_ship
        JSR update_shots
        JSR update_beams
        JSR update_enemies
        JSR update_boss
        JSR update_bullets
        JSR update_pickups
        JSR update_effects
        JSR collide
        JSR ship_sprites
        RTS

; Half a pixel a frame; a new screen every 16 frames.
scroll_world:
        LDA scrolling
        BEQ sc_still
        LDA scroll_sub
        EOR #1
        STA scroll_sub
        BNE sc_still
        INC scroll_x
        BNE sc_lo
        INC scroll_x+1
sc_lo:
        LDA scroll_x
        AND #7
        EOR #7
        STA show_xscroll
        CMP #7
        BNE sc_par
        LDA #1
        STA flip_now
sc_par:
        JSR move_stars
sc_waves:
        JMP spawn_waves
sc_still:
        RTS

; Stars cross character and screen boundaries in screen space. Moving individual
; pixels, rather than rotating a tile, avoids its six-pixel wraparound jump.
move_stars:
        LDA scroll_x
        AND #1
        BNE mst_done
        LDA #$FF
        STA star_last_xs
        LDX #MAX_STARS-1
mst_loop:
        CPX #MAX_STARS/2
        BCS mst_move
        LDA scroll_x
        AND #3
        BNE mst_next
mst_move:
        LDA star_x,X
        BNE mst_dec
        LDA star_xh,X
        BNE mst_borrow
        LDA #>320
        STA star_xh,X
        LDA #<320
        STA star_x,X
mst_dec:
        DEC star_x,X
        JMP mst_next
mst_borrow:
        DEC star_xh,X
        DEC star_x,X
mst_next:
        DEX
        BPL mst_loop
mst_done:
        RTS
mod_3:
; ===========================================================================
; TABLES AND ARITHMETIC
; ===========================================================================
init_tables:
        ; rows of the screen: offsets from its start
        LDX #0
        LDA #0
        STA t0
        STA t1
it_rows:
        LDA t0
        STA scr_lo,X
        LDA t1
        STA scr_hi,X
        LDA t0
        CLC
        ADC #40
        STA t0
        BCC it_r
        INC t1
it_r:
        INX
        CPX #25
        BNE it_rows
        ; which characters are open sky, for bullets and shots
        LDX #0
        TXA
it_air0:
        STA air,X
        INX
        BNE it_air0
        LDA #1
        STA air+C_SKY
        LDX #C_BULLET0
it_bul:
        STA air,X
        INX
        CPX #C_SHOT0+4
        BNE it_bul
        LDX #C_STAR0
it_stars:
        STA air,X
        INX
        CPX #C_STAR0+16
        BNE it_stars
        ; non-solid background cable tiles ($B0-$BF) let ship, shots & bullets pass cleanly
        LDX #C_BG_FIRST
it_bg:
        STA air,X
        INX
        CPX #C_TERRAIN_END
        BNE it_bg
        ; solid rows of each character: $00-$7F non-solid, $80-$FF from init tables
        LDX #127
it_solid0:
        LDA #8
        STA solid_lo,X
        LDA #0
        STA solid_hi,X
        LDA solid_lo_init,X
        STA solid_lo+$80,X
        LDA solid_hi_init,X
        STA solid_hi+$80,X
        DEX
        BPL it_solid0
        ; the best pilots
        LDX #5*8-1
it_hs:
        LDA hs_init,X
        STA hs_name0,X
        DEX
        BPL it_hs
        LDA #$FF
        STA new_entry
        LDA #$A7
        STA seed
        LDA #$3C
        STA seed+1
        ; both screens and the colours clear
        LDX #0
it_clear:
        LDA #C_SKY
        STA SCREEN_A,X
        STA SCREEN_A+$100,X
        STA SCREEN_A+$200,X
        STA SCREEN_A+$2E8,X
        STA SCREEN_B,X
        STA SCREEN_B+$100,X
        STA SCREEN_B+$200,X
        STA SCREEN_B+$2E8,X
        LDA #0
        STA COLORS,X
        STA COLORS+$100,X
        STA COLORS+$200,X
        STA COLORS+$2E8,X
        INX
        BNE it_clear
        LDA #DL_HALF
        STA new_dl_base
        LDA #0
        STA dl_base
        STA dl_count
        STA new_dl_count
        STA vs_n
        STA vs_base
        STA bo_n
        STA bl_n
        STA e_top
        STA s_top
        LDA #MAX_VSPR
        STA vs_lim
        LDA #0
        STA obj_n
        STA card_n
        STA card_on
        JSR init_squares    ; (before anything uses SMUL)
        ; for drawing shots and bullets: the colour rows, and the orbs' steps
        LDX #24
it_crow:
        LDA scr_hi,X
        ORA #>COLORS
        STA crow_hi,X
        DEX
        BPL it_crow
        LDX #167
it_yc5:
        TXA
        LSR
        AND #3
        CMP #3
        BCC it_y5
        LDA #2
it_y5:
        STA t0
        ASL
        ASL
        ADC t0
        STA y_c5,X
        DEX
        CPX #255
        BNE it_yc5
        ; precomputed per-star row screen & colour pointers (huge speedup in DRAW_STARS)
        LDX #MAX_STARS-1
it_strow:
        LDY star_rows,X
        LDA scr_lo,Y
        STA star_rlo,X
        LDA scr_hi,Y
        CLC
        ADC #>SCREEN_A
        STA star_rhi_a,X
        LDA scr_hi,Y
        CLC
        ADC #>SCREEN_B
        STA star_rhi_b,X
        LDA crow_hi,Y
        STA star_chi,X
        TXA
        AND #1
        ASL
        ASL
        ASL
        ORA #C_STAR0
        STA star_base,X
        DEX
        BPL it_strow
        ; y_row[0..255]: y -> playfield row 0..20 (for 32..199), else $FF
        LDX #0
it_yrow:
        TXA
        SEC
        SBC #32
        CMP #168
        BCC it_yrin
        LDA #$FF
        BNE it_yrput
it_yrin:
        LSR
        LSR
        LSR
it_yrput:
        STA y_row,X
        INX
        BNE it_yrow
        ; x_div4[0..159]: (x - xs_base) -> screen column 0..39
        LDX #0
it_xd4:
        TXA
        LSR
        LSR
        STA x_div4,X
        INX
        CPX #160
        BNE it_xd4
        LDA #$FF
        STA frow_front
        STA star_last_xs
        LDA #$FF            ; no sprite's flags set yet
        LDX #7
it_hw:
        STA hw_attr,X
        DEX
        BPL it_hw
        JMP init_big

; A random number, 0-255 (a 16-bit shift register)
rnd:
        LDA seed
        ASL
        ROL seed+1
        BCC rn_done
        EOR #$2D
rn_done:
        STA seed
        EOR seed+1
        RTS

; Sound effect A: the music player's own routine, keeping X and Y.
sfx_play:
        STX sfx_x
        STY sfx_y
        JSR MUSIC_SFX
        LDX sfx_x
        LDY sfx_y
        RTS

; == Quarter-square multiplication ==
; The 6502 has no multiply instruction. Using a 512-entry table of f(n) = n^2/4
; built once at start-up (INIT_SQUARES), SMUL computes a * b as f(a + b) - f(|a - b|)
; in constant time with no bit-shift loop.
; A = sin * Y / 128, sin signed (-127..127), Y 0-255. Keeps X.
smul:
        STX sm_x
        STY sm_b
        CMP #$80            ; keep the sign
        PHP
        BCC sm_pos
        EOR #$FF
        ADC #0              ; carry is set: + 1
sm_pos:
        STA sm_a
        SEC
        SBC sm_b
        BCS sm_d
        EOR #$FF
        ADC #1
sm_d:
        TAX                 ; |a - b|
        LDA sm_a
        CLC
        ADC sm_b
        TAY                 ; a + b
        BCS sm_big
        LDA sq_lo,Y
        SEC
        SBC sq_lo,X
        STA sm_a
        LDA sq_hi,Y
        SBC sq_hi,X
        JMP sm_shift
sm_big:
        LDA sq_lo+256,Y
        SEC
        SBC sq_lo,X
        STA sm_a
        LDA sq_hi+256,Y
        SBC sq_hi,X
sm_shift:
        ASL sm_a            ; the product / 128
        ROL
        PLP
        BCC sm_done
        EOR #$FF            ; negative: carry is set, so this adds 1
        ADC #0
sm_done:
        LDX sm_x
        RTS

; The quarter squares SMUL uses, f(0..511): f(n + 1) = f(n) + (n + 1) / 2.
init_squares:
        LDA #0
        STA t0              ; f(n)
        STA t1
        STA t2              ; n
        STA t3
isq_loop:
        LDX t2
        LDA t3
        BNE isq_hi
        LDA t0
        STA sq_lo,X
        LDA t1
        STA sq_hi,X
        JMP isq_next
isq_hi:
        LDA t0
        STA sq_lo+256,X
        LDA t1
        STA sq_hi+256,X
isq_next:
        INC t2
        BNE isq_n
        INC t3
isq_n:
        LDA t3
        CMP #2
        BCS isq_done
        LSR                 ; n / 2
        LDA t2
        ROR
        CLC
        ADC t0
        STA t0
        BCC isq_loop
        INC t1
        JMP isq_loop
isq_done:
        RTS

; A = A * Y / 256, unsigned. Keeps X.
mul_hi:
        STX sm_x
        STY sm_b
        STA sm_a
        LDA #0
        LDY #8
        LSR sm_a
mh_loop:
        BCC mh_no
        CLC
        ADC sm_b
mh_no:
        ROR
        ROR sm_a
        DEY
        BNE mh_loop
        LDX sm_x
        RTS

; A frames shortened by the fire rate (Y = difficulty 0-15)
scale_reload:
        STA t9
        LDA inv_rate,Y
        TAY
        LDA t9
        JSR mul_hi
        CMP #1
        BCS sr_ok
        LDA #1
sr_ok:
        RTS

; dv_n = dv_n * Y
mul16x8:
        STY m_b
        LDA dv_n
        STA m_lo
        LDA dv_n+1
        STA m_hi
        LDA #0
        STA dv_n
        STA dv_n+1
        LDY #8
m16_loop:
        LSR m_b
        BCC m16_no
        CLC
        LDA dv_n
        ADC m_lo
        STA dv_n
        LDA dv_n+1
        ADC m_hi
        STA dv_n+1
m16_no:
        ASL m_lo
        ROL m_hi
        DEY
        BNE m16_loop
        RTS

; dv_q = dv_n / dv_d (16 bits)
div16:
        LDA #0
        STA dv_r
        STA dv_r+1
        LDY #16
d16_loop:
        ASL dv_n
        ROL dv_n+1
        ROL dv_r
        ROL dv_r+1
        LDA dv_r
        SEC
        SBC dv_d
        TAX
        LDA dv_r+1
        SBC dv_d+1
        BCC d16_skip
        STA dv_r+1
        STX dv_r
        INC dv_n
d16_skip:
        DEY
        BNE d16_loop
        LDA dv_n
        STA dv_q
        LDA dv_n+1
        STA dv_q+1
        RTS

; A = the angle of (atan_dx, atan_dy), 16-bit signed: 0 is right, 64 down,
; 256 to the turn. Keeps X.
atan2:
        STX at_x
        LDA atan_dx+1
        STA at_sx
        BPL at_dxp
        LDA #0
        SEC
        SBC atan_dx
        STA atan_dx
        LDA #0
        SBC atan_dx+1
        STA atan_dx+1
at_dxp:
        LDA atan_dy+1
        STA at_sy
        BPL at_scale
        LDA #0
        SEC
        SBC atan_dy
        STA atan_dy
        LDA #0
        SBC atan_dy+1
        STA atan_dy+1
at_scale:
        LDA atan_dx+1
        ORA atan_dy+1
        BEQ at_small
        LSR atan_dx+1
        ROR atan_dx
        LSR atan_dy+1
        ROR atan_dy
        JMP at_scale
at_small:
        LDA atan_dx
        CMP atan_dy
        BCC at_steep
        LDA atan_dy
        LDY atan_dx
        JSR div32
        TAY
        LDA atan_tab,Y
        JMP at_quad
at_steep:
        LDA atan_dx
        LDY atan_dy
        JSR div32
        TAY
        LDA #64
        SEC
        SBC atan_tab,Y
at_quad:
        BIT at_sx
        BPL at_q2
        STA at_t
        LDA #128
        SEC
        SBC at_t
at_q2:
        BIT at_sy
        BPL at_done
        EOR #$FF
        CLC
        ADC #1
at_done:
        LDX at_x
        RTS

; A = A * 32 / Y, for A <= Y (0-32)
div32:
        CPY #0
        BEQ d32_zero
        STY d_div
        STA d_r
        CMP d_div
        BCC d32_go
        LDA #32
        RTS
d32_go:
        LDA #0
        STA d_q
        LDY #5
d32_loop:
        ASL d_q
        ASL d_r
        BCS d32_sub
        LDA d_r
        CMP d_div
        BCC d32_next
d32_sub:
        LDA d_r
        SEC
        SBC d_div
        STA d_r
        INC d_q
d32_next:
        DEY
        BNE d32_loop
        LDA d_q
        RTS
d32_zero:
        LDA #0
        RTS

; The stage's bullet velocities at 64 angles: x in units, y in pixels, 8.8,
; precomputed at 1.0x (vel_*), 0.75x (vel6_*) and 1.125x (vel9_*) so SHOOT
; is a pure table lookup with zero per-bullet shifting or scaling loops.
make_velocities:
        LDX #63
mv_angle:
        TXA
        ASL
        ASL
        STA t0              ; the angle
        TAY
        LDA sin_tab,Y
        LDY #5              ; y: speed (64ths) * sin / 32
        JSR vel_part
        LDA t1
        STA vel_y,X
        LDA t2
        STA vel_yh,X
        JSR vel_scale69
        LDA t5
        STA vel6_y,X
        LDA t6
        STA vel6_yh,X
        LDA t7
        STA vel9_y,X
        LDA t8
        STA vel9_yh,X
        LDA t0
        CLC
        ADC #64
        TAY
        LDA sin_tab,Y
        LDY #6              ; x: in units, half that
        JSR vel_part
        LDA t1
        STA vel_x,X
        LDA t2
        STA vel_xh,X
        JSR vel_scale69
        LDA t5
        STA vel6_x,X
        LDA t6
        STA vel6_xh,X
        LDA t7
        STA vel9_x,X
        LDA t8
        STA vel9_xh,X
        DEX
        BPL mv_angle
        RTS

; From signed 16-bit (t1/t2): (t5/t6) = v * 6/8 = v - v/4, (t7/t8) = v * 9/8 = v + v/8.
vel_scale69:
        LDA t1
        STA t5
        LDA t2
        STA t6
        ; t5/t6 = v >> 2 (arithmetic)
        CMP #$80
        ROR t6
        ROR t5
        LDA t6
        CMP #$80
        ROR t6
        ROR t5
        ; v9 = v + (v >> 3)
        LDA t5
        STA t7
        LDA t6
        STA t8
        CMP #$80
        ROR t8
        ROR t7
        LDA t1
        CLC
        ADC t7
        STA t7
        LDA t2
        ADC t8
        STA t8
        ; v6 = v - (v >> 2)
        LDA t1
        SEC
        SBC t5
        STA t5
        LDA t2
        SBC t6
        STA t6
        RTS

; t1/t2 = A (signed) * b_speed >> Y
vel_part:
        STY t4
        STA t3
        BPL vp_pos
        EOR #$FF
        CLC
        ADC #1
vp_pos:
        LDY b_speed
        STA sm_a
        STY sm_b
        LDA #0
        LDY #8
        LSR sm_a
vp_mul:
        BCC vp_no
        CLC
        ADC sm_b
vp_no:
        ROR
        ROR sm_a
        DEY
        BNE vp_mul
        STA t2
        LDA sm_a
        STA t1
        LDY t4
vp_shift:
        LSR t2
        ROR t1
        DEY
        BNE vp_shift
        LDA t3
        BPL vp_done
        LDA #0
        SEC
        SBC t1
        STA t1
        LDA #0
        SBC t2
        STA t2
vp_done:
        RTS

; A list of (row, column, colour, text, 0) ending in $FF, A/X its address,
; printed straight into screen A: the HUD.
print_list_a:
        STA src
        STX src+1
pla_next:
        LDY #0
        LDA (src),Y
        CMP #$FF
        BEQ pla_done
        TAX
        INY
        LDA (src),Y
        CLC
        ADC scr_lo,X
        STA ptr
        STA cptr
        LDA scr_hi,X
        ADC #>SCREEN_A
        STA ptr+1
        CLC
        ADC #>(COLORS-SCREEN_A)
        STA cptr+1
        INY
        LDA (src),Y
        STA t0
        LDA src
        CLC
        ADC #3
        STA src
        BCC pla_t
        INC src+1
pla_t:
        LDY #0
pla_loop:
        LDA (src),Y
        BEQ pla_end
        AND #$3F
        STA (ptr),Y
        LDA t0
        STA (cptr),Y
        INY
        BNE pla_loop
pla_end:
        INY
        TYA
        CLC
        ADC src
        STA src
        BCC pla_next
        INC src+1
        BNE pla_next
pla_done:
        RTS

; The old computer coming in: its characters into the pool, its windowed band
; of colours, and where it stands flush on the ground-level shrine deck.
start_prop:
        LDY #2
        LDA (props_ptr),Y
        TAX                 ; which
        INY
        LDA #21
        SEC
        SBC (props_ptr),Y   ; base_rows -> floor surface row (21 - base_rows)
        SEC
        SBC prop_rows,X
        STA prop_row
        LDA prop_cols,X
        STA prop_w
        STA prop_left
        LDA prop_rows,X
        STA prop_h
        LDA prop_map_lo,X
        STA prop_map
        LDA prop_map_hi,X
        STA prop_map+1
        LDA prop_cram_lo,X
        STA prop_cram
        LDA prop_cram_hi,X
        STA prop_cram+1
        ; its characters
        LDA prop_chars_lo,X
        STA src
        LDA prop_chars_hi,X
        STA src+1
        LDA prop_nchars,X
        ASL
        ASL
        ASL
        STA t0              ; bytes (up to 32 characters)
        LDY #0
spr_copy:
        LDA (src),Y
        STA CHARSET+C_PROP_POOL*8,Y
        INY
        CPY t0
        BNE spr_copy
        ; and their solid rows: from the top of each down
        LDA prop_tops_lo,X
        STA src
        LDA prop_tops_hi,X
        STA src+1
        LDA prop_nchars,X
        STA t0
        LDY #0
spr_solid:
        LDA (src),Y
        STA solid_lo+C_PROP_POOL,Y
        LDA #7
        STA solid_hi+C_PROP_POOL,Y
        INY
        CPY t0
        BNE spr_solid
        ; windowed colour band: shifts ONLY the prop's active columns!
        LDA prop_row
        STA band_top
        LDA prop_h
        STA band_rows
        LDA #39
        STA band_x0
        LDA #40
        STA band_x1
        LDA prop_w
        STA band_hold
        LDA #1
        STA prop_on
        LDA props_ptr
        CLC
        ADC #4
        STA props_ptr
        BCC spr_done
        INC props_ptr+1
spr_done:
        RTS

; The column the next old computer starts at ($FFFF: none)
next_prop:
        LDY #0
        LDA (props_ptr),Y
        STA next_prop_col
        INY
        LDA (props_ptr),Y
        STA next_prop_col+1
        RTS

; Stage-opening accurate CPU specimen + blurb stamped into SCREEN_A/COLORS
; (rows 7-14) so it sits cleanly inside GET READY and scrolls smoothly off
; the left edge as ST_PLAY begins, finishing before the first floor prop.
draw_stage_intro:
        LDX stage5
        LDA intro_chars_lo,X
        STA src
        LDA intro_chars_hi,X
        STA src+1
        LDA intro_nchars,X
        STA t1
        ASL
        ASL
        ASL
        STA t0
        LDY #0
dsi_copy:
        LDA (src),Y
        STA CHARSET+C_PROP_POOL*8,Y
        INY
        CPY t0
        BNE dsi_copy
        ; non-solid backdrop: ship and shots pass safely in front of the CPU
        LDY #0
        LDA #8
dsi_solid:
        STA solid_lo+C_PROP_POOL,Y
        INY
        CPY t1
        BNE dsi_solid
        LDA intro_map_lo,X
        STA src
        LDA intro_map_hi,X
        STA src+1
        LDA intro_cram_lo,X
        STA prop_cram
        LDA intro_cram_hi,X
        STA prop_cram+1
        LDA intro_cols,X
        STA t4
        LDA #38
        SEC
        SBC t4
        LSR
        STA t2
        LDA intro_rows,X
        STA t5
        LDA #7
        STA t3
        LDY #0
dsi_row:
        LDX t3
        LDA scr_lo,X
        CLC
        ADC t2
        STA ptr
        STA cptr
        LDA scr_hi,X
        ADC #>SCREEN_A
        STA ptr+1
        CLC
        ADC #>(COLORS-SCREEN_A)
        STA cptr+1
        LDX #0
dsi_col:
        STY t6
        LDA (src),Y
        CMP #C_SKY
        BEQ dsi_skip
        STA t7
        LDA (prop_cram),Y
        PHA
        TXA
        TAY
        LDA t7
        STA (ptr),Y
        PLA
        STA (cptr),Y
        LDY t6
dsi_skip:
        INY
        INX
        CPX t4
        BNE dsi_col
        INC t3
        DEC t5
        BNE dsi_row
        LDX stage5
        LDA intro_text_lo,X
        PHA
        LDA intro_text_hi,X
        TAX
        PLA
        JSR print_list_a
        LDA #7
        STA band_top
        LDA #8
        STA band_rows
        LDA #3
        STA band_x0
        LDA #0
        STA band_hold
        LDA #37
        STA band_x1
        LDX #7
        LDA play_cram
dsi_bn:
        STA band_new,X
        DEX
        BPL dsi_bn
        RTS
mod_4:
; ---- packed hardware prop & CPU-intro data (Part 1 free space)
prop12_chars:   ; joystick: 8/8 chars, 3x4
        BYTE $00,$00,$00,$00,$00,$00,$FC,$DC,$FC,$FC,$FC,$30,$30,$30,$30,$30
        BYTE $00,$00,$00,$00,$15,$15,$7D,$7D,$10,$64,$54,$54,$55,$55,$55,$55
        BYTE $00,$00,$00,$00,$50,$50,$F4,$F4,$55,$55,$15,$15,$15,$15,$00,$00
        BYTE $55,$55,$55,$55,$55,$55,$00,$00,$54,$54,$50,$50,$50,$50,$00,$00
prop12_map:
        BYTE $20,$C0,$20
        BYTE $20,$C1,$20
        BYTE $C2,$C3,$C4
        BYTE $C5,$C6,$C7
prop12_cram:
        BYTE $08,$0A,$08
        BYTE $08,$0A,$08
        BYTE $0A,$08,$0A
        BYTE $08,$08,$08
prop12_tops:
        BYTE $06,$00,$01,$00,$04,$00,$00,$00
code1_end:
; ---- characters ($2000): font, sky, HUD, big text, bullets, circuit/shrine tileset
        ORG $2000
mod_5:
charset_data:
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$3C,$66,$66,$7E,$66,$66,$66,$00
        BYTE $7C,$66,$66,$7C,$66,$66,$7C,$00,$3C,$66,$60,$60,$60,$66,$3C,$00
        BYTE $7C,$66,$66,$66,$66,$66,$7C,$00,$7E,$60,$60,$7C,$60,$60,$7E,$00
        BYTE $7E,$60,$60,$7C,$60,$60,$60,$00,$3C,$66,$60,$7E,$66,$66,$3E,$00
        BYTE $66,$66,$66,$7E,$66,$66,$66,$00,$3C,$18,$18,$18,$18,$18,$3C,$00
        BYTE $1E,$0C,$0C,$0C,$0C,$6C,$38,$00,$66,$6C,$78,$70,$78,$6C,$66,$00
        BYTE $60,$60,$60,$60,$60,$60,$7E,$00,$66,$7E,$7E,$7E,$66,$66,$66,$00
        BYTE $66,$76,$7E,$6E,$66,$66,$66,$00,$3C,$66,$66,$66,$66,$66,$3C,$00
        BYTE $7C,$66,$66,$7C,$60,$60,$60,$00,$3C,$66,$66,$66,$7E,$6C,$3E,$00
        BYTE $7C,$66,$66,$7C,$78,$6C,$66,$00,$3E,$60,$60,$3C,$06,$06,$7C,$00
        BYTE $7E,$18,$18,$18,$18,$18,$18,$00,$66,$66,$66,$66,$66,$66,$3C,$00
        BYTE $66,$66,$66,$66,$66,$3C,$18,$00,$66,$66,$66,$7E,$7E,$7E,$66,$00
        BYTE $66,$66,$3C,$18,$3C,$66,$66,$00,$66,$66,$3C,$18,$18,$18,$18,$00
        BYTE $7E,$06,$0C,$18,$30,$60,$7E,$00,$3C,$30,$30,$30,$30,$30,$3C,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$3C,$0C,$0C,$0C,$0C,$0C,$3C,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$FF,$00,$70,$FE,$FE,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$18,$18,$18,$18,$18,$00,$18,$00
        BYTE $00,$FC,$FC,$FC,$FC,$FC,$FC,$00,$3C,$3C,$7E,$3C,$7E,$3C,$3C,$00
        BYTE $18,$3E,$78,$3C,$1E,$7C,$18,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$18,$18,$30,$00,$00,$00,$00,$00
        BYTE $0C,$18,$30,$30,$30,$18,$0C,$00,$30,$18,$0C,$0C,$0C,$18,$30,$00
        BYTE $00,$7E,$3C,$7E,$3C,$7E,$00,$00,$00,$18,$18,$7E,$18,$18,$00,$00
        BYTE $00,$00,$00,$00,$38,$18,$30,$00,$00,$00,$00,$3C,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$38,$38,$00,$06,$06,$0C,$18,$30,$60,$60,$00
        BYTE $3C,$66,$6E,$7E,$76,$66,$3C,$00,$18,$38,$18,$18,$18,$18,$3C,$00
        BYTE $3C,$66,$06,$0C,$18,$30,$7E,$00,$7E,$0C,$18,$0C,$06,$66,$3C,$00
        BYTE $0C,$1C,$3C,$6C,$7E,$0C,$0C,$00,$7E,$60,$7C,$06,$06,$66,$3C,$00
        BYTE $1C,$30,$60,$7C,$66,$66,$3C,$00,$7E,$06,$0C,$18,$30,$30,$30,$00
        BYTE $3C,$66,$66,$3C,$66,$66,$3C,$00,$3C,$66,$66,$3E,$06,$0C,$38,$00
        BYTE $00,$38,$38,$00,$38,$38,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $0C,$18,$30,$60,$30,$18,$0C,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $30,$18,$0C,$06,$0C,$18,$30,$00,$3C,$66,$06,$0C,$18,$00,$18,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$F0,$F0,$F0,$F0,$00,$00,$00,$00
        BYTE $0F,$0F,$0F,$0F,$00,$00,$00,$00,$FF,$FF,$FF,$FF,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0
        BYTE $0F,$0F,$0F,$0F,$F0,$F0,$F0,$F0,$FF,$FF,$FF,$FF,$F0,$F0,$F0,$F0
        BYTE $00,$00,$00,$00,$0F,$0F,$0F,$0F,$F0,$F0,$F0,$F0,$0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$FF,$FF,$FF,$FF,$0F,$0F,$0F,$0F
        BYTE $00,$00,$00,$00,$FF,$FF,$FF,$FF,$F0,$F0,$F0,$F0,$FF,$FF,$FF,$FF
        BYTE $0F,$0F,$0F,$0F,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $60,$F0,$F0,$60,$00,$00,$00,$00,$18,$3C,$3C,$18,$00,$00,$00,$00
        BYTE $06,$0F,$0F,$06,$00,$00,$00,$00,$01,$03,$03,$01,$00,$00,$00,$00
        BYTE $80,$C0,$C0,$80,$00,$00,$00,$00,$00,$00,$60,$F0,$F0,$60,$00,$00
        BYTE $00,$00,$18,$3C,$3C,$18,$00,$00,$00,$00,$06,$0F,$0F,$06,$00,$00
        BYTE $00,$00,$01,$03,$03,$01,$00,$00,$00,$00,$80,$C0,$C0,$80,$00,$00
        BYTE $00,$00,$00,$00,$60,$F0,$F0,$60,$00,$00,$00,$00,$18,$3C,$3C,$18
        BYTE $00,$00,$00,$00,$06,$0F,$0F,$06,$00,$00,$00,$00,$01,$03,$03,$01
        BYTE $00,$00,$00,$00,$80,$C0,$C0,$80,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $7F,$7F,$00,$00,$00,$00,$00,$00,$00,$00,$7F,$7F,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$7F,$7F,$00,$00,$00,$00,$00,$00,$00,$00,$7F,$7F
        BYTE $FF,$00,$00,$00,$00,$00,$00,$FF,$FF,$00,$80,$80,$80,$80,$00,$FF
        BYTE $FF,$00,$C0,$C0,$C0,$C0,$00,$FF,$FF,$00,$E0,$E0,$E0,$E0,$00,$FF
        BYTE $FF,$00,$F0,$F0,$F0,$F0,$00,$FF,$FF,$00,$F8,$F8,$F8,$F8,$00,$FF
        BYTE $FF,$00,$FC,$FC,$FC,$FC,$00,$FF,$FF,$00,$FE,$FE,$FE,$FE,$00,$FF
        BYTE $FF,$00,$FF,$FF,$FF,$FF,$00,$FF,$FF,$7F,$3F,$1F,$0F,$07,$03,$01
        BYTE $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$FF,$EA,$EA,$EA,$EA,$E9,$E5,$D5
        BYTE $00,$00,$80,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00,$00,$00,$00
        BYTE $00,$00,$20,$00,$00,$00,$00,$00,$00,$00,$10,$00,$00,$00,$00,$00
        BYTE $00,$00,$08,$00,$00,$00,$00,$00,$00,$00,$04,$00,$00,$00,$00,$00
        BYTE $00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$01,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$80,$00,$00,$00,$00,$00,$00,$00,$40,$00
        BYTE $00,$00,$00,$00,$00,$00,$20,$00,$00,$00,$00,$00,$00,$00,$10,$00
        BYTE $00,$00,$00,$00,$00,$00,$08,$00,$00,$00,$00,$00,$00,$00,$04,$00
        BYTE $00,$00,$00,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$01,$00
        BYTE $FE,$AA,$55,$55,$00,$A9,$55,$55,$55,$55,$56,$00,$55,$55,$AA,$BE
        BYTE $03,$0E,$09,$39,$25,$E5,$95,$55,$80,$90,$50,$58,$54,$56,$55,$55
        BYTE $3F,$EA,$95,$95,$80,$A9,$95,$95,$F8,$A4,$54,$54,$01,$54,$54,$54
        BYTE $95,$95,$E5,$95,$80,$95,$95,$95,$54,$54,$54,$54,$04,$54,$54,$54
        BYTE $55,$55,$56,$54,$58,$50,$90,$80,$55,$95,$E5,$25,$39,$09,$0E,$03
        BYTE $95,$95,$A9,$80,$95,$95,$EA,$2F,$54,$54,$54,$01,$54,$54,$A4,$A4
        BYTE $95,$95,$95,$80,$95,$E5,$95,$95,$54,$54,$54,$04,$54,$54,$54,$54
        BYTE $95,$55,$55,$55,$00,$A9,$55,$55,$55,$55,$55,$55,$00,$6A,$55,$55
        BYTE $55,$55,$55,$55,$55,$55,$55,$00,$55,$55,$AE,$55,$55,$AA,$55,$00
        BYTE $65,$65,$75,$65,$65,$65,$65,$65,$56,$59,$65,$B5,$55,$AA,$55,$00
        BYTE $55,$A5,$59,$5E,$56,$55,$55,$00,$77,$00,$15,$80,$15,$00,$77,$55
        BYTE $77,$00,$64,$00,$54,$00,$77,$55,$00,$AA,$69,$55,$00,$69,$55,$00
        BYTE $55,$41,$69,$41,$69,$41,$55,$00,$A8,$B4,$94,$94,$94,$54,$54,$00
        BYTE $55,$41,$7D,$41,$7D,$41,$55,$00,$55,$62,$62,$62,$51,$51,$55,$00
        BYTE $55,$55,$00,$55,$55,$41,$00,$00,$FB,$AA,$55,$00,$AE,$55,$55,$00
        BYTE $00,$0E,$39,$E5,$95,$AA,$95,$55,$FA,$A9,$95,$7D,$55,$AA,$55,$55
        BYTE $00,$90,$54,$54,$54,$A4,$54,$54,$1A,$2E,$1A,$19,$1A,$2E,$1A,$19
        BYTE $94,$A4,$94,$54,$94,$A4,$94,$54,$29,$B9,$29,$19,$29,$B9,$29,$19
        BYTE $3E,$A9,$55,$19,$2E,$19,$19,$19,$19,$19,$19,$2E,$19,$55,$A9,$2E
        BYTE $FF,$AA,$6D,$55,$AA,$55,$69,$55,$FF,$AA,$41,$6D,$AA,$55,$69,$55
        BYTE $FF,$AA,$79,$55,$AA,$55,$69,$55,$FF,$82,$BE,$82,$BE,$82,$BE,$AA
        BYTE $FB,$AA,$6E,$5A,$A6,$69,$96,$00,$EF,$AA,$B9,$A5,$9A,$69,$96,$00
        BYTE $5A,$6D,$B5,$55,$99,$66,$55,$00,$A5,$79,$5E,$55,$66,$99,$55,$00
        BYTE $55,$55,$AA,$00,$69,$AA,$B9,$55,$55,$82,$BE,$82,$BE,$AA,$69,$BE
        BYTE $18,$24,$14,$24,$18,$14,$18,$24,$61,$92,$51,$61,$92,$51,$61,$92
        BYTE $60,$90,$18,$24,$18,$09,$06,$09,$09,$06,$24,$18,$24,$60,$90,$60
        BYTE $09,$06,$24,$18,$90,$60,$90,$64,$60,$90,$18,$24,$06,$09,$06,$19
        BYTE $00,$00,$66,$99,$55,$00,$00,$00,$A4,$25,$19,$09,$05,$01,$00,$00
        BYTE $1A,$58,$64,$60,$50,$40,$00,$00,$60,$41,$60,$41,$60,$41,$60,$50
        BYTE $00,$6A,$55,$60,$41,$60,$41,$60,$00,$AA,$55,$04,$04,$18,$10,$10
        BYTE $00,$A9,$55,$09,$41,$09,$41,$09,$10,$10,$18,$04,$04,$04,$04,$04
        BYTE $04,$04,$10,$10,$24,$04,$04,$04,$14,$69,$69,$14,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
; ---- sprites ($2800)
        ORG $2800
mod_6:
sprite_data:
; ship_l
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0B,$00,$00,$0A,$00,$00
        BYTE $16,$80,$00,$16,$AB,$00,$55,$AA,$B0,$55,$AA,$AB,$55,$6A,$AA,$55,$55,$6A,$15,$55,$40
        BYTE $01,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; ship_r
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$C0,$00,$00,$AC,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; ship_c2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$80,$00,$C2,$A0,$00,$AE,$E0,$00,$02,$A0,$00,$00,$80,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; ship_c3
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$80,$00,$02,$A0,$00,$C2,$E0,$00,$AE,$E0,$00,$02,$E0,$00,$02,$A0,$00
        BYTE $00,$80,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; ship_c4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$80,$00,$02,$A0,$00,$02,$E0,$00,$CB,$F8,$00,$AB,$F8,$00,$0B,$F8,$00,$02,$E0,$00
        BYTE $02,$A0,$00,$00,$80,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; pod0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$F8,$00
        BYTE $00,$F8,$00,$02,$F9,$00,$02,$E9,$00,$02,$A9,$00,$02,$A9,$00,$00,$A4,$00,$00,$54,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; pod1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$F8,$00
        BYTE $00,$F8,$00,$02,$F9,$00,$02,$D9,$00,$02,$99,$00,$02,$A9,$00,$00,$A4,$00,$00,$54,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; drifter0
        BYTE $00,$00,$00,$00,$00,$C0,$00,$00,$80,$00,$03,$80,$00,$0E,$00,$00,$0A,$00,$00,$FA,$00
        BYTE $3F,$FA,$00,$3A,$FA,$80,$FA,$E9,$80,$BA,$AA,$6A,$69,$A9,$40,$29,$A9,$40,$15,$A5,$00
        BYTE $00,$56,$00,$00,$0A,$00,$00,$06,$00,$00,$01,$80,$00,$00,$80,$00,$00,$40,$00,$00,$00
        BYTE 0
; drifter1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$F8,$00
        BYTE $3F,$FB,$C0,$3A,$FA,$40,$FA,$E9,$80,$BA,$AA,$6A,$69,$A9,$40,$29,$A9,$40,$15,$A5,$40
        BYTE $00,$54,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; darter
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$00,$00,$0E,$00,$F0,$38
        BYTE $00,$DF,$E8,$0D,$55,$A8,$3F,$56,$AA,$AA,$5A,$A9,$1A,$AA,$A5,$05,$AA,$54,$00,$55,$68
        BYTE $00,$00,$18,$00,$00,$06,$00,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; rear
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$C0,$00,$00,$B0,$00,$00,$2C,$0F,$00
        BYTE $2B,$F7,$00,$2A,$55,$70,$AA,$95,$FC,$6A,$A5,$AA,$5A,$AA,$A4,$15,$AA,$50,$29,$55,$00
        BYTE $24,$00,$00,$90,$00,$00,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; spore0
        BYTE $00,$20,$00,$00,$20,$00,$00,$20,$00,$08,$A8,$80,$02,$FA,$00,$03,$FA,$00,$03,$EA,$00
        BYTE $0B,$EA,$80,$0B,$EA,$40,$2A,$AA,$68,$0A,$AA,$40,$06,$A5,$40,$02,$99,$00,$02,$A5,$00
        BYTE $01,$55,$00,$08,$54,$80,$00,$20,$00,$00,$20,$00,$00,$20,$00,$00,$10,$00,$00,$00,$00
        BYTE 0
; spore1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$A8,$00,$02,$FA,$00,$03,$FA,$00
        BYTE $2B,$EA,$A0,$0B,$EA,$40,$0B,$EA,$40,$0A,$AA,$40,$0A,$AA,$40,$06,$A5,$40,$26,$99,$60
        BYTE $02,$A5,$00,$01,$55,$00,$00,$54,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; head
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$C0,$00,$00,$AA,$00,$03,$FA,$80,$0B,$FE,$A0
        BYTE $3B,$EA,$90,$2B,$BA,$A0,$0B,$EA,$A0,$2A,$AA,$A4,$0A,$AA,$90,$2A,$A9,$90,$17,$96,$50
        BYTE $06,$A9,$50,$01,$55,$40,$00,$55,$00,$00,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; segment
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$38,$00
        BYTE $00,$FA,$00,$02,$FA,$40,$02,$EA,$40,$02,$AA,$40,$02,$A9,$40,$00,$A5,$00,$00,$14,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; carrier0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$00,$00,$3D,$03,$FF,$D8,$0F,$FE,$A4
        BYTE $3F,$FE,$A5,$2F,$C0,$A5,$2B,$D5,$95,$6A,$15,$15,$2A,$95,$55,$1A,$80,$55,$15,$55,$55
        BYTE $05,$55,$54,$01,$55,$54,$00,$00,$16,$00,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; carrier1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$00,$00,$3D,$03,$FF,$D8,$0F,$FE,$A4
        BYTE $3F,$FE,$A5,$2F,$C0,$A5,$2B,$EA,$95,$6A,$2A,$15,$2A,$AA,$55,$1A,$80,$55,$15,$55,$55
        BYTE $05,$55,$54,$01,$55,$54,$00,$00,$16,$00,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; turret0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$2A,$00,$00,$FE,$80
        BYTE $00,$FE,$80,$02,$FA,$90,$02,$AA,$90,$02,$AA,$90,$02,$AA,$AB,$00,$AA,$40,$00,$A5,$40
        BYTE $00,$15,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; turret1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$2A,$00,$00,$FE,$80
        BYTE $00,$FE,$80,$02,$FA,$90,$02,$AA,$90,$02,$AA,$90,$02,$AA,$50,$00,$AA,$40,$00,$A6,$40
        BYTE $00,$15,$80,$00,$00,$80,$00,$00,$20,$00,$00,$20,$00,$00,$30,$00,$00,$00,$00,$00,$00
        BYTE 0
; turret2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$2A,$00,$00,$FE,$80
        BYTE $00,$FE,$80,$02,$FA,$90,$02,$AA,$90,$02,$AA,$90,$02,$AA,$50,$00,$AA,$40,$00,$A5,$40
        BYTE $00,$19,$00,$00,$08,$00,$00,$08,$00,$00,$08,$00,$00,$08,$00,$00,$08,$00,$00,$0C,$00
        BYTE 0
; turret3
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$2A,$00,$00,$FE,$80
        BYTE $00,$FE,$80,$02,$FA,$90,$02,$AA,$90,$02,$AA,$90,$02,$AA,$50,$00,$AA,$40,$00,$A5,$40
        BYTE $00,$95,$00,$00,$80,$00,$02,$00,$00,$02,$00,$00,$03,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; turret4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$2A,$00,$00,$FE,$80
        BYTE $00,$FE,$80,$02,$FA,$90,$02,$AA,$90,$02,$AA,$90,$3A,$AA,$50,$00,$AA,$40,$00,$A5,$40
        BYTE $00,$15,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; cruiser0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0F
        BYTE $00,$00,$25,$00,$03,$FF,$00,$0F,$FF,$00,$3B,$FF,$00,$EA,$BF,$00,$AA,$AA,$00,$6A,$AA
        BYTE $00,$06,$2A,$00,$01,$6A,$00,$00,$15,$00,$00,$0A,$00,$00,$0A,$00,$00,$05,$00,$00,$00
        BYTE 0
; cruiser1
        BYTE $00,$00,$30,$00,$03,$FE,$00,$03,$EA,$00,$0A,$AA,$0F,$FE,$A9,$3F,$FD,$A5,$FF,$FA,$9A
        BYTE $AA,$AA,$AA,$EA,$AA,$A5,$F5,$55,$55,$FF,$EA,$AA,$FA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $2A,$2A,$29,$AA,$AA,$A5,$AA,$AA,$AA,$AA,$AA,$A9,$AA,$AA,$A5,$AA,$A9,$55,$55,$55,$55
        BYTE 0
; cruiser2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00,$00,$00,$00,$80,$00,$00,$AF,$00,$00
        BYTE $55,$00,$00,$6A,$3C,$00,$AA,$BC,$00,$AA,$BC,$00,$AA,$BC,$00,$AA,$7C,$00,$A9,$74,$00
        BYTE $15,$54,$00,$55,$14,$00,$50,$00,$00,$58,$00,$00,$54,$00,$00,$54,$00,$00,$40,$00,$00
        BYTE 0
; robotL0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$7E,$00
        BYTE $00,$5E,$00,$00,$78,$00,$01,$DD,$80,$07,$D9,$80,$1F,$FF,$C0,$00,$04,$00,$00,$38,$00
        BYTE $00,$36,$00,$00,$34,$00,$00,$34,$00,$00,$3C,$00,$00,$0F,$00,$00,$0F,$80,$00,$3C,$00
        BYTE 0
; robotL1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$7E,$00
        BYTE $00,$7E,$00,$00,$5C,$00,$01,$FD,$80,$03,$D9,$80,$17,$FF,$C0,$00,$44,$00,$00,$28,$00
        BYTE $00,$36,$00,$00,$74,$00,$00,$66,$00,$00,$E7,$00,$00,$C1,$C0,$01,$C1,$E0,$03,$C0,$00
        BYTE 0
; robotL2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$7E,$00
        BYTE $00,$7E,$00,$00,$5C,$00,$01,$DD,$80,$03,$D9,$80,$17,$FF,$C0,$00,$44,$00,$00,$28,$00
        BYTE $00,$36,$00,$00,$38,$00,$00,$18,$00,$00,$1C,$00,$00,$0C,$00,$00,$0E,$00,$00,$1E,$00
        BYTE 0
; robotL3
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$7E,$00
        BYTE $00,$5E,$00,$00,$7C,$00,$01,$DD,$80,$03,$D9,$80,$17,$FF,$C0,$00,$04,$00,$00,$38,$00
        BYTE $00,$36,$00,$00,$34,$00,$00,$76,$00,$00,$76,$00,$00,$66,$00,$00,$62,$00,$01,$F7,$00
        BYTE 0
; robotL4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$7E,$00
        BYTE $18,$5E,$00,$04,$7C,$00,$1F,$DD,$80,$01,$B9,$80,$00,$5E,$00,$00,$38,$00,$00,$3C,$00
        BYTE $00,$36,$00,$00,$34,$00,$00,$76,$00,$00,$76,$00,$00,$66,$00,$00,$62,$00,$01,$F7,$00
        BYTE 0
; robotR0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$7E,$00
        BYTE $00,$7A,$00,$00,$1E,$00,$01,$BB,$80,$01,$9B,$E0,$03,$FF,$F8,$00,$20,$00,$00,$1C,$00
        BYTE $00,$6C,$00,$00,$2C,$00,$00,$2C,$00,$00,$3C,$00,$00,$F0,$00,$01,$F0,$00,$00,$3C,$00
        BYTE 0
; robotR1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$7E,$00
        BYTE $00,$7E,$00,$00,$3A,$00,$01,$BF,$80,$01,$9B,$C0,$03,$FF,$E8,$00,$22,$00,$00,$14,$00
        BYTE $00,$6C,$00,$00,$2E,$00,$00,$66,$00,$00,$E7,$00,$03,$83,$00,$07,$83,$80,$00,$03,$C0
        BYTE 0
; robotR2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$7E,$00
        BYTE $00,$7E,$00,$00,$3A,$00,$01,$BB,$80,$01,$9B,$C0,$03,$FF,$E8,$00,$22,$00,$00,$14,$00
        BYTE $00,$6C,$00,$00,$1C,$00,$00,$18,$00,$00,$38,$00,$00,$30,$00,$00,$70,$00,$00,$78,$00
        BYTE 0
; robotR3
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$7E,$00
        BYTE $00,$7A,$00,$00,$3E,$00,$01,$BB,$80,$01,$9B,$C0,$03,$FF,$E8,$00,$20,$00,$00,$1C,$00
        BYTE $00,$6C,$00,$00,$2C,$00,$00,$6E,$00,$00,$6E,$00,$00,$66,$00,$00,$46,$00,$00,$EF,$80
        BYTE 0
; robotR4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$7E,$00
        BYTE $00,$7A,$18,$00,$3E,$20,$01,$BB,$F8,$01,$9D,$80,$00,$7A,$00,$00,$1C,$00,$00,$3C,$00
        BYTE $00,$6C,$00,$00,$2C,$00,$00,$6E,$00,$00,$6E,$00,$00,$66,$00,$00,$46,$00,$00,$EF,$80
        BYTE 0
; skull
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$38,$00,$00,$7C,$00,$00,$7C,$00,$00,$DC,$00,$00,$DC,$00,$00,$D8,$00,$00,$F8,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; capS
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$FF,$00
        BYTE $01,$C3,$00,$01,$BF,$00,$01,$BF,$00,$01,$C7,$00,$01,$FB,$00,$01,$FB,$00,$01,$87,$00
        BYTE $01,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; capW
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$FF,$00
        BYTE $01,$BB,$00,$01,$BB,$00,$01,$BB,$00,$01,$AB,$00,$01,$AB,$00,$01,$93,$00,$01,$BB,$00
        BYTE $01,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; capB
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$FF,$00
        BYTE $01,$87,$00,$01,$BB,$00,$01,$BB,$00,$01,$87,$00,$01,$BB,$00,$01,$BB,$00,$01,$87,$00
        BYTE $01,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; capX
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$FF,$00
        BYTE $01,$FF,$00,$01,$AB,$00,$01,$C7,$00,$01,$83,$00,$01,$C7,$00,$01,$AB,$00,$01,$FF,$00
        BYTE $01,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$08,$00,$00,$28,$00,$00,$38,$00,$00,$28,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$28,$00,$00,$28,$00,$00,$BE,$00,$00,$AE,$00,$00,$AA,$00,$00,$AA,$00,$00,$8A,$00
        BYTE $00,$20,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$45,$00,$00,$59,$00
        BYTE $00,$69,$00,$00,$69,$40,$00,$7A,$00,$01,$AD,$40,$00,$AE,$40,$00,$AA,$00,$00,$6A,$00
        BYTE $00,$54,$00,$00,$10,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom3
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$55,$00,$01,$69,$00,$01,$AA,$40
        BYTE $01,$A2,$40,$05,$82,$80,$05,$82,$40,$02,$02,$90,$02,$80,$80,$05,$82,$40,$02,$AA,$40
        BYTE $01,$6A,$40,$00,$55,$40,$00,$54,$00,$00,$10,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom4
        BYTE $00,$00,$00,$00,$00,$00,$00,$10,$00,$00,$14,$00,$00,$10,$40,$01,$45,$00,$00,$40,$00
        BYTE $05,$00,$40,$01,$00,$40,$01,$00,$10,$04,$00,$50,$04,$00,$40,$00,$00,$40,$00,$01,$40
        BYTE $00,$50,$40,$00,$54,$40,$00,$15,$00,$00,$54,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; beam4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$55,$55,$55,$FF,$FF,$FF,$FF,$FF,$FF,$55,$55,$55,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; beam8
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$55,$55,$55
        BYTE $AA,$AA,$AA,$AA,$AA,$AA,$FF,$FF,$FF,$FF,$FF,$FF,$AA,$AA,$AA,$AA,$AA,$AA,$55,$55,$55
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; beam12
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$55,$55,$55,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AA,$AA,$AA,$AA,$AA,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AA,$AA,$55,$55,$55,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; beam16
        BYTE $00,$00,$00,$00,$00,$00,$55,$55,$55,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AA,$AA,$AA,$AA,$AA,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$AA,$AA,$AA
        BYTE $AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$55,$55,$55,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; eye0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$AA,$00,$00,$AA,$00,$02,$AA,$80,$02,$AA,$80
        BYTE $0A,$AA,$A0,$0A,$AA,$A0,$00,$00,$00,$00,$00,$00,$05,$55,$50,$05,$55,$50,$01,$55,$40
        BYTE $01,$55,$40,$00,$55,$00,$00,$55,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; eye1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$AA,$00,$00,$AA,$00,$02,$AA,$80,$00,$00,$00
        BYTE $0F,$AA,$A0,$0F,$AA,$A0,$0F,$82,$A0,$0F,$82,$A0,$0F,$AA,$A0,$0B,$AA,$A0,$00,$00,$00
        BYTE $01,$55,$40,$00,$55,$00,$00,$55,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; eye2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FE,$00,$00,$FF,$00,$03,$FF,$80,$03,$EA,$80
        BYTE $0F,$AA,$A0,$0F,$AA,$A0,$0F,$82,$A0,$0F,$82,$A0,$0F,$AA,$A0,$0B,$AA,$A0,$02,$AA,$80
        BYTE $02,$AA,$80,$00,$AA,$00,$00,$AA,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; ---- retro computers & peripherals packed after sprites ($3500-$3BFF)
intro3_chars:   ; cpu_68000: 15/15 chars, 8x4
        BYTE $55,$AA,$55,$55,$55,$55,$55,$55,$55,$AA,$59,$55,$55,$55,$55,$55
        BYTE $00,$00,$00,$40,$00,$00,$00,$00,$55,$55,$14,$14,$14,$54,$55,$55
        BYTE $55,$55,$55,$55,$55,$55,$55,$55,$59,$5A,$5A,$55,$55,$55,$55,$55
        BYTE $55,$A5,$A5,$55,$AA,$55,$A9,$A9,$55,$55,$55,$55,$95,$55,$55,$55
        BYTE $55,$55,$55,$05,$05,$55,$55,$55,$55,$55,$55,$55,$40,$00,$95,$55
        BYTE $55,$55,$55,$55,$00,$00,$A6,$55,$55,$55,$55,$55,$00,$00,$AA,$55
        BYTE $55,$55,$55,$55,$00,$00,$95,$55,$55,$55,$55,$55,$00,$00,$99,$55
        BYTE $55,$00,$00,$00,$00,$00,$00,$00
intro3_map:
        BYTE $C0,$C1,$C0,$C0,$C0,$C0,$C0,$C2
        BYTE $C3,$C4,$C5,$C6,$C7,$C4,$C8,$20
        BYTE $C9,$CA,$CB,$CC,$CD,$CC,$CB,$20
        BYTE $CE,$CE,$CE,$CE,$CE,$CE,$CE,$20
intro3_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08
intro3_text:   ; MOTOROLA 68000  8 MHZ  1979
        BYTE $0C,$05,$07,$0D,$0F,$14,$0F,$12,$0F,$0C,$01,$20,$36,$38,$30,$30
        BYTE $30,$20,$20,$38,$20,$0D,$08,$1A,$20,$20,$31,$39,$37,$39,$00,$0D
        BYTE $03,$03,$03,$0C,$05,$01,$0E,$20,$33,$32,$2D,$02,$09,$14,$20,$10
        BYTE $0F,$17,$05,$12,$20,$06,$0F,$12,$20,$07,$12,$01,$10,$08,$09,$03
        BYTE $13,$00,$0E,$04,$03,$01,$0D,$09,$07,$01,$20,$35,$30,$30,$2C,$20
        BYTE $0D,$01,$03,$09,$0E,$14,$0F,$13,$08,$2C,$20,$01,$14,$01,$12,$09
        BYTE $20,$13,$14,$00,$FF
prop1_chars:   ; c64: 20/33 chars, 8x6
        BYTE $1F,$6A,$6A,$AA,$AA,$AA,$55,$50,$FF,$AA,$AA,$AA,$AA,$AA,$55,$00
        BYTE $40,$40,$40,$40,$40,$40,$40,$40,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $00,$00,$00,$00,$00,$00,$6A,$DD,$AA,$99,$66,$55,$00,$00,$AA,$A9
        BYTE $AA,$9B,$66,$55,$00,$00,$A0,$E0,$80,$80,$80,$40,$00,$00,$00,$00
        BYTE $66,$6A,$A6,$95,$91,$95,$95,$90,$66,$AA,$66,$95,$51,$55,$55,$0D
        BYTE $60,$A2,$66,$A6,$66,$E6,$66,$E6,$FF,$EA,$BA,$E9,$A6,$E5,$AA,$95
        BYTE $FE,$AF,$AB,$AB,$6B,$6A,$AA,$5A,$00,$80,$80,$80,$80,$80,$80,$80
        BYTE $55,$45,$AA,$AA,$AA,$99,$66,$AA,$55,$55,$01,$AA,$AA,$99,$66,$AA
        BYTE $66,$66,$A6,$A6,$A6,$96,$65,$A4,$95,$FF,$D5,$D5,$95,$80,$AA,$AA
        BYTE $5B,$FE,$5F,$5F,$5A,$0A,$AA,$AA,$80,$80,$80,$80,$80,$80,$00,$00
prop1_map:
        BYTE $20,$20,$C0,$C1,$C1,$C2,$20,$20
        BYTE $20,$20,$C3,$C3,$C3,$C2,$20,$20
        BYTE $20,$20,$C3,$C3,$C3,$C2,$20,$20
        BYTE $C4,$C4,$C5,$C5,$C6,$C7,$20,$20
        BYTE $C8,$C9,$C9,$C9,$CA,$CB,$CC,$CD
        BYTE $CE,$CF,$CF,$CE,$D0,$D1,$D2,$D3
prop1_cram:
        BYTE $08,$08,$0D,$0D,$0D,$08,$08,$08
        BYTE $08,$08,$0E,$0E,$0E,$08,$08,$08
        BYTE $08,$08,$0E,$0E,$0E,$08,$08,$08
        BYTE $0A,$0A,$08,$0D,$0A,$08,$08,$08
        BYTE $08,$08,$08,$0A,$0D,$09,$09,$01
        BYTE $09,$09,$09,$09,$09,$09,$09,$01
prop1_tops:
        BYTE $00,$00,$00,$00,$06,$00,$00,$00,$00,$00,$00,$00,$00,$01,$00,$00
        BYTE $00,$00,$00,$00
prop0_chars:   ; apple2: 20/32 chars, 7x6
        BYTE $00,$00,$00,$00,$00,$03,$07,$07,$00,$00,$00,$00,$00,$FF,$FF,$FF
        BYTE $00,$00,$00,$00,$00,$00,$80,$80,$0F,$0F,$0F,$0D,$0D,$0D,$0D,$0D
        BYTE $AA,$AA,$AA,$99,$55,$00,$7F,$FF,$FF,$FF,$BB,$9E,$5B,$1E,$5B,$5E
        BYTE $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$7F,$FF,$7D,$FD,$75,$FD,$75,$FD
        BYTE $5E,$5E,$7E,$FE,$7E,$FE,$56,$EA,$0D,$3D,$29,$3E,$2A,$3F,$25,$3A
        BYTE $55,$DD,$00,$AA,$66,$AA,$55,$AA,$C0,$F0,$A0,$F0,$A0,$E0,$60,$B0
        BYTE $FF,$FF,$BF,$FF,$7F,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FB,$55
        BYTE $BB,$EE,$BB,$EE,$AA,$EE,$AA,$5A,$F8,$FC,$FC,$FC,$FC,$FE,$FE,$FE
        BYTE $56,$55,$56,$F5,$FF,$FF,$55,$55,$57,$9B,$57,$7F,$FF,$FF,$55,$55
        BYTE $F9,$FD,$F9,$FD,$FD,$FC,$54,$50,$95,$94,$81,$94,$94,$95,$95,$AF
prop0_map:
        BYTE $C0,$C1,$C1,$C1,$C2,$20,$20
        BYTE $C3,$C4,$C4,$C5,$C6,$20,$20
        BYTE $C3,$C7,$C7,$C8,$C6,$20,$20
        BYTE $C9,$CA,$CA,$C8,$CB,$20,$20
        BYTE $CC,$CD,$CD,$CE,$C7,$CC,$CF
        BYTE $CD,$D0,$D0,$D1,$D2,$D3,$C8
prop0_cram:
        BYTE $01,$0F,$0F,$0F,$01,$08,$08
        BYTE $0F,$0D,$0D,$0F,$0F,$08,$08
        BYTE $0F,$0D,$0D,$0D,$0F,$08,$08
        BYTE $0F,$0D,$0D,$0F,$0F,$08,$08
        BYTE $0F,$0F,$0F,$09,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F,$0F,$0F,$0A
prop0_tops:
        BYTE $05,$05,$06,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00
intro1_chars:   ; cpu_z80: 15/23 chars, 6x4
        BYTE $58,$14,$AC,$58,$55,$40,$40,$40,$8A,$45,$EB,$96,$55,$00,$00,$00
        BYTE $25,$10,$7A,$65,$55,$00,$00,$01,$84,$44,$AE,$99,$55,$00,$01,$6A
        BYTE $A1,$51,$AB,$56,$55,$00,$00,$80,$40,$40,$00,$10,$10,$40,$40,$40
        BYTE $00,$06,$06,$00,$00,$01,$02,$00,$01,$A5,$62,$90,$92,$4A,$A9,$02
        BYTE $56,$6A,$26,$00,$A6,$A6,$40,$A0,$40,$80,$80,$40,$80,$40,$01,$00
        BYTE $40,$40,$40,$00,$00,$58,$AC,$14,$00,$00,$00,$00,$00,$56,$EB,$41
        BYTE $00,$00,$00,$00,$00,$65,$6A,$10,$A0,$00,$00,$00,$00,$59,$AE,$44
        BYTE $55,$00,$00,$00,$00,$00,$00,$00
intro1_map:
        BYTE $C0,$C1,$C2,$C3,$C4,$C2
        BYTE $C5,$C6,$C7,$C8,$C9,$20
        BYTE $CA,$CB,$CC,$CD,$CB,$CC
        BYTE $CE,$CE,$CE,$CE,$CE,$CE
intro1_cram:
        BYTE $09,$0F,$09,$0F,$09,$0F
        BYTE $08,$08,$08,$08,$08,$08
        BYTE $0B,$0B,$0B,$0B,$0B,$08
        BYTE $08,$08,$08,$08,$08,$08
intro1_text:   ; ZILOG Z80  4 MHZ  1976
        BYTE $0C,$08,$07,$1A,$09,$0C,$0F,$07,$20,$1A,$38,$30,$20,$20,$34,$20
        BYTE $0D,$08,$1A,$20,$20,$31,$39,$37,$36,$00,$0D,$04,$03,$12,$09,$03
        BYTE $08,$20,$38,$2D,$02,$09,$14,$20,$03,$0F,$04,$05,$2C,$20,$02,$15
        BYTE $09,$0C,$14,$20,$14,$0F,$20,$12,$15,$0E,$00,$0E,$04,$03,$1A,$18
        BYTE $20,$13,$10,$05,$03,$14,$12,$15,$0D,$2C,$20,$01,$0D,$13,$14,$12
        BYTE $01,$04,$20,$03,$10,$03,$2C,$20,$0D,$13,$18,$00,$FF
intro2_chars:   ; cpu_8088: 15/24 chars, 6x4
        BYTE $00,$00,$00,$00,$6C,$54,$FC,$EC,$00,$00,$00,$00,$CE,$44,$FF,$EF
        BYTE $00,$00,$00,$00,$B3,$11,$FF,$FF,$00,$00,$00,$00,$3C,$14,$BF,$FF
        BYTE $EB,$D9,$E6,$D9,$E6,$D9,$66,$99,$AB,$99,$66,$99,$65,$99,$65,$99
        BYTE $6A,$55,$FF,$FF,$FF,$FE,$FE,$FF,$D5,$D9,$55,$FF,$55,$99,$76,$99
        BYTE $FF,$FF,$FF,$FF,$FF,$FF,$FF,$DD,$55,$6C,$FC,$14,$5C,$00,$00,$00
        BYTE $55,$EE,$FB,$45,$CF,$00,$00,$00,$55,$6D,$7E,$11,$33,$00,$00,$00
        BYTE $55,$DD,$BF,$44,$C4,$00,$00,$00,$55,$DE,$AF,$51,$F3,$00,$00,$00
        BYTE $55,$6D,$7B,$14,$3C,$00,$00,$00
intro2_map:
        BYTE $C0,$C1,$C2,$C1,$C2,$C3
        BYTE $C4,$C5,$C6,$C6,$C5,$C5
        BYTE $C7,$C7,$C8,$C8,$C8,$C8
        BYTE $C9,$CA,$CB,$CC,$CD,$CE
intro2_cram:
        BYTE $0F,$0F,$0F,$0F,$0F,$0F
        BYTE $0B,$0B,$0F,$0F,$0B,$0B
        BYTE $0F,$0F,$0F,$0F,$0C,$0C
        BYTE $0F,$0F,$0F,$0F,$0F,$0F
intro2_text:   ; INTEL 8088  4.77 MHZ  1979
        BYTE $0C,$06,$07,$09,$0E,$14,$05,$0C,$20,$38,$30,$38,$38,$20,$20,$34
        BYTE $2E,$37,$37,$20,$0D,$08,$1A,$20,$20,$31,$39,$37,$39,$00,$0D,$05
        BYTE $03,$31,$36,$2D,$02,$09,$14,$20,$03,$0F,$12,$05,$20,$0F,$0E,$20
        BYTE $01,$0E,$20,$38,$2D,$02,$09,$14,$20,$02,$15,$13,$00,$0E,$05,$03
        BYTE $09,$02,$0D,$20,$10,$03,$20,$35,$31,$35,$30,$2C,$20,$14,$01,$0E
        BYTE $04,$19,$20,$31,$30,$30,$30,$2C,$20,$18,$14,$00,$FF
intro0_chars:   ; cpu_6502: 15/21 chars, 6x4
        BYTE $14,$14,$6D,$59,$66,$55,$55,$55,$45,$45,$D6,$95,$66,$55,$55,$55
        BYTE $11,$11,$7A,$65,$66,$55,$55,$55,$44,$44,$5D,$59,$66,$55,$55,$55
        BYTE $51,$51,$97,$96,$66,$55,$55,$55,$14,$14,$75,$65,$65,$55,$55,$55
        BYTE $55,$55,$55,$55,$55,$55,$55,$55,$69,$69,$6A,$69,$55,$69,$65,$65
        BYTE $69,$99,$95,$99,$55,$99,$95,$95,$55,$55,$55,$55,$55,$55,$65,$14
        BYTE $66,$55,$55,$55,$55,$65,$66,$11,$A5,$55,$55,$55,$55,$59,$59,$44
        BYTE $14,$00,$00,$00,$00,$00,$00,$00,$44,$00,$00,$00,$00,$00,$00,$00
        BYTE $11,$00,$00,$00,$00,$00,$00,$00
intro0_map:
        BYTE $C0,$C1,$C2,$C3,$C4,$C5
        BYTE $C6,$C6,$C7,$C8,$C6,$C6
        BYTE $C9,$C6,$CA,$CB,$C6,$C9
        BYTE $CC,$CD,$CE,$CD,$CE,$CC
intro0_cram:
        BYTE $09,$09,$09,$09,$09,$0F
        BYTE $08,$08,$08,$08,$08,$08
        BYTE $08,$08,$09,$08,$09,$09
        BYTE $08,$08,$08,$08,$08,$08
intro0_text:   ; MOS 6502  1-2 MHZ  1975
        BYTE $0C,$07,$07,$0D,$0F,$13,$20,$36,$35,$30,$32,$20,$20,$31,$2D,$32
        BYTE $20,$0D,$08,$1A,$20,$20,$31,$39,$37,$35,$00,$0D,$06,$03,$14,$08
        BYTE $05,$20,$01,$06,$06,$0F,$12,$04,$01,$02,$0C,$05,$20,$38,$2D,$02
        BYTE $09,$14,$20,$13,$10,$01,$12,$0B,$00,$0E,$04,$03,$01,$10,$10,$0C
        BYTE $05,$20,$09,$09,$2C,$20,$03,$36,$34,$2C,$20,$02,$02,$03,$20,$0D
        BYTE $09,$03,$12,$0F,$2C,$20,$0E,$05,$13,$00,$FF
prop13_chars:   ; dotmatrix: 12/16 chars, 5x4
        BYTE $00,$00,$00,$00,$FE,$F6,$FE,$36,$00,$00,$00,$00,$FF,$BF,$FB,$59
        BYTE $02,$02,$02,$02,$02,$3C,$7D,$7E,$FF,$96,$FF,$56,$FF,$55,$55,$FF
        BYTE $FE,$7A,$FE,$BA,$FE,$54,$55,$FE,$00,$00,$00,$00,$00,$F0,$F8,$F8
        BYTE $7E,$7C,$7B,$6E,$7F,$75,$70,$71,$FF,$00,$FF,$EE,$FF,$55,$00,$55
        BYTE $F8,$F8,$B8,$E8,$B8,$F8,$E8,$F8,$70,$75,$7F,$BF,$BA,$69,$15,$00
        BYTE $00,$55,$FF,$FF,$AA,$99,$55,$00,$F8,$F8,$B8,$F4,$B4,$A4,$50,$00
prop13_map:
        BYTE $C0,$C1,$C1,$C0,$20
        BYTE $C2,$C3,$C3,$C4,$C5
        BYTE $C6,$C7,$C7,$C7,$C8
        BYTE $C9,$CA,$CA,$CA,$CB
prop13_cram:
        BYTE $08,$09,$09,$09,$08
        BYTE $0F,$09,$09,$09,$0F
        BYTE $0F,$0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F,$0F
prop13_tops:
        BYTE $04,$04,$00,$00,$00,$05,$00,$00,$00,$00,$00,$00
sprites_end:
; ---- more of the program, and its data
        ORG $4000
code2:
mod_7:
; ===========================================================================
; THE SHIP
; Positions: x in units of two pixels, plus 32 (so a byte covers the screen
; and a margin), y in pixels plus 32; each with a fraction byte. The ship's
; position is its top left corner, as in the web game.
; ===========================================================================
update_ship:
        LDA p_alive
        BNE us_alive
        LDA respawn_in
        BEQ us_out
        DEC respawn_in
        BNE us_out
        JMP respawn
us_out:
        RTS
us_alive:
        LDA p_flyin
        BEQ us_noflyin
        ; flying in at 1.5 pixels a frame
        LDA p_xf
        CLC
        ADC #$C0
        STA p_xf
        BCC us_fi
        INC p_x
us_fi:
        LDA p_x
        CMP #50             ; 36 pixels in
        BCS us_moved_j30
        JMP us_moved
us_moved_j30:
        LDA #0
        STA p_flyin
        BNE us_moved_j33
        JMP us_moved
us_moved_j33:
us_noflyin:
        LDA state
        CMP #ST_CLEAR
        BNE us_steer
        ; leaving: faster and faster, up to 5 pixels a frame (0.5 + t/40)
        LDA state_t
        CMP #85
        BCC us_lv
        LDA #85
us_lv:
        STA t0
        ASL
        ADC t0
        ASL
        STA t0
        LDA #0
        ROL
        STA t1
        LDA t0
        CLC
        ADC #128
        STA t0
        LDA t1
        ADC #0
        STA t1
        LDA p_xf
        CLC
        ADC t0
        STA p_xf
        LDA p_x
        ADC t1
        BCS us_lv3
        CMP #220
        BCC us_lv4
us_lv3:
        LDA #220
us_lv4:
        STA p_x
        JMP us_moved
us_steer:
        LDA state
        CMP #ST_OVER
        BNE us_moved_j76
        JMP us_moved
us_moved_j76:
        LDX p_speed
        LDA ship_spd_lo,X   ; units of two pixels a frame, 8.8
        STA t0
        LDA ship_spd_hi,X
        STA t1
        LDA ship_vspd_lo,X  ; and the same in pixels, for up and down
        STA t2
        LDA ship_vspd_hi,X
        STA t3
        LDA joy
        AND #JOY_LEFT
        BEQ us_noleft
        LDA p_xf
        SEC
        SBC t0
        STA p_xf
        LDA p_x
        SBC t1
        CMP #32
        BCS us_l
        LDA #32
        LDX #0
        STX p_xf
us_l:
        STA p_x
us_noleft:
        LDA joy
        AND #JOY_RIGHT
        BEQ us_noright
        LDA p_xf
        CLC
        ADC t0
        STA p_xf
        LDA p_x
        ADC t1
        CMP #176
        BCC us_r
        LDA #176
        LDX #0
        STX p_xf
us_r:
        STA p_x
us_noright:
        LDA joy
        AND #JOY_UP
        BEQ us_noup
        LDA p_yf
        SEC
        SBC t2
        STA p_yf
        LDA p_y
        SBC t3
        CMP #33
        BCS us_u
        LDA #33
        LDX #0
        STX p_yf
us_u:
        STA p_y
us_noup:
        LDA joy
        AND #JOY_DOWN
        BEQ us_moved
        LDA p_yf
        CLC
        ADC t2
        STA p_yf
        LDA p_y
        ADC t3
        CMP #188
        BCC us_d
        LDA #187
        LDX #0
        STX p_yf
us_d:
        STA p_y
us_moved:
        LDA p_invuln
        BEQ us_inv
        DEC p_invuln
us_inv:
        INC p_orbit
        INC p_orbit
        ; holding fire shoots and charges the beam; letting go fires the beam
        LDA joy
        AND #JOY_FIRE
        BEQ us_release
        LDA p_flyin
        BNE us_release
        LDA state
        CMP #ST_CLEAR
        BEQ us_release
        CMP #ST_OVER
        BEQ us_release
        LDA p_cool
        BNE us_cooling
        JSR volley
        LDA #6
        LDX p_weapon
        CPX #4
        BCS us_cool
        LDA #7
us_cool:
        STA p_cool
us_cooling:
        LDA p_held
        CMP #13
        BCS us_charging
        INC p_held
        BNE us_fired
us_charging:
        LDA p_charge
        CMP #70
        BCS us_fired
        INC p_charge
        BNE us_fired
us_release:
        LDA p_charge
        CMP #21             ; 0.3 of a full charge
        BCC us_nobeam
        JSR fire_beam
us_nobeam:
        LDA #0
        STA p_charge
        STA p_held
us_fired:
        LDA p_cool
        BEQ us_c
        DEC p_cool
us_c:
        LDA p_flyin
        BNE us_done
        LDA state
        CMP #ST_CLEAR
        BEQ us_done
        JMP check_terrain
us_done:
        RTS

; The ship's screen position: ship_sx (9 bits: ship_sx, ship_sxh) and
; ship_sy, in pixels.
ship_screen:
        LDA p_x
        ASL
        STA ship_sx
        LDA #0
        ROL
        STA ship_sxh
        LDA p_xf
        ASL
        LDA ship_sx
        ADC #0
        SEC
        SBC #64
        STA ship_sx
        LDA ship_sxh
        SBC #0
        STA ship_sxh
        LDA p_y
        SEC
        SBC #32
        STA ship_sy
        RTS

; Into the terrain: the ship is lost, unless a respawn still shields it, when
; it is nudged back into the open.
check_terrain:
        JSR ship_screen
        LDX #3
ct_point:
        ; the hull point's character on the shown screen (open sky, the
        ; usual, is quick to tell)
        LDA ship_sy
        CLC
        ADC hull_y,X
        CMP #168
        BCS ct_next
        STA t9
        LSR
        LSR
        LSR
        TAY
        LDA scr_lo,Y
        STA ptr
        LDA frow_hi,Y
        STA ptr+1
        LDA ship_sx
        CLC
        ADC hull_x,X
        STA t8
        LDA ship_sxh
        ADC #0
        STA t6
        LDA t8
        SEC
        SBC disp_xscroll
        STA t8
        LDA t6
        SBC #0
        BCC ct_next
        LSR
        LDA t8
        ROR
        LSR
        LSR
        CMP #40
        BCS ct_next
        TAY
        LDA (ptr),Y
        TAY
        LDA air,Y
        BNE ct_next
        ; an already-defeated boss no longer kills the ship
        CPY #C_BOSS_FIRST
        BCC ct_solid
        LDA boss_phase
        CMP #BP_DYING
        BCS ct_next
ct_solid:
        LDA t9              ; something there: solid at this row of it?
        AND #7
        STA t9
        CMP solid_lo,Y
        BCC ct_next
        LDA solid_hi,Y
        CMP t9
        BCS ct_hit
ct_next:
        DEX
        BPL ct_point
        RTS
ct_hit:
        LDA p_invuln
        BEQ ct_die
        ; nudge two pixels towards the middle of the gap
        JSR ship_column
        LDA col_ceil,X
        CLC
        ADC col_floor,X
        ROR
        SEC
        SBC #6
        CMP p_y
        BCC ct_up
        INC p_y
        INC p_y
        RTS
ct_up:
        DEC p_y
        DEC p_y
        RTS
ct_die:
        JMP kill_player

; X = the screen column under the middle of the ship
ship_column:
        LDA ship_sx
        CLC
        ADC #16
        STA t8
        LDA ship_sxh
        ADC #0
        LSR
        LDA t8
        ROR
        LSR
        LSR
        CMP #39
        BCC sc_col
        LDA #39
sc_col:
        TAX
        RTS

kill_player:
        LDA p_alive
        BEQ kp_done
        LDA p_invuln
        BNE kp_done
        LDA #0
        STA p_alive
        STA no_miss
        STA p_charge
        STA p_held
        JSR ship_screen
        LDA p_x
        CLC
        ADC #8
        TAX
        LDA p_y
        CLC
        ADC #7
        TAY
        LDA #2
        JSR explode
        LDA #SFX_DIE
        JSR sfx_play
        LDA #150
        STA respawn_in
        ; losing a ship costs a little of everything, but not all of it
        LDA p_weapon
        CMP #2
        BCC kp_w
        DEC p_weapon
kp_w:
        LDA p_speed
        BEQ kp_s
        DEC p_speed
kp_s:
        LDA p_pods
        BEQ kp_done
        DEC p_pods
kp_done:
        RTS

respawn:
        LDA lives
        BNE rs_go
        JMP game_over
rs_go:
        DEC lives
        LDA #14             ; 36 pixels left of the screen
        STA p_x
        LDA #0
        STA p_xf
        STA p_yf
        ; in the middle of the gap
        LDX #5
        LDA col_ceil,X
        CLC
        ADC col_floor,X
        ROR
        SEC
        SBC #6
        CMP #33
        BCS rs_y
        LDA #33
rs_y:
        CMP #188
        BCC rs_y2
        LDA #187
rs_y2:
        STA p_y
        LDA #1
        STA p_alive
        STA p_flyin
        LDA #150
        STA p_invuln
        JMP clear_bullets

; ---------------------------------------------------------------------------
; Shots
; ---------------------------------------------------------------------------
volley:
        ; always play on the first shot; while holding fire, alternate volleys so
        ; voice 2 stays free for the soundtrack's brass, pads and doubles
        LDA p_held
        BNE vo_held
        LDA #0
        STA shot_sfx
vo_held:
        INC shot_sfx
        LDA shot_sfx
        AND #1
        BEQ vo_nosfx
        LDA #SFX_SHOT
        JSR sfx_play
vo_nosfx:
        LDY p_weapon
        LDA volley_n-1,Y
        STA t6
        LDA volley_first-1,Y
        TAX
vo_shot:
        STX t7
        LDA volley_dx,X
        STA t0
        LDA volley_dy,X
        STA t1
        LDA volley_vx,X
        STA t2
        LDA volley_vxf,X
        STA t3
        LDA volley_vy,X
        STA t4
        LDA volley_vyf,X
        STA t5
        LDA #1
        JSR add_shot
        LDX t7
        INX
        DEC t6
        BNE vo_shot
        ; and one from each pod
        LDA p_pods
        BEQ vo_done
        JSR pod_spots
        LDX #0
vo_pod:
        CPX p_pods
        BCS vo_done
        STX t7
        LDA pod_x,X
        SEC
        SBC p_x
        STA t0              ; from the ship, in units
        LDA pod_y,X
        SEC
        SBC p_y
        STA t1
        LDA #2
        STA t2
        LDA #$80
        STA t3
        LDA #0
        STA t4
        STA t5
        LDA #2
        JSR add_shot_rel
        LDX t7
        INX
        BNE vo_pod
vo_done:
        RTS

; A shot of kind A at the ship's gun plus (t0 pixels, t1 pixels), moving
; (t2.t3 units, t4.t5 pixels) a frame.
add_shot:
        PHA
        LDA t0
        CLC
        ADC #30
        LSR                 ; pixels to units
        CLC
        ADC p_x
        STA t0
        LDA t1
        CLC
        ADC #7
        CLC
        ADC p_y
        STA t1
        PLA
        JMP as_place
; the same, with t0 and t1 already relative to p_x/p_y in units/pixels
add_shot_rel:
        PHA
        LDA t0
        CLC
        ADC p_x
        CLC
        ADC #2
        STA t0
        LDA t1
        CLC
        ADC p_y
        STA t1
        PLA
as_place:
        LDY #0              ; the lowest free place (loops go up to S_TOP)
as_find:
        LDX s_kind,Y
        BEQ as_free
        INY
        CPY #MAX_SHOTS
        BCC as_find
        ; pool full: let a down shot reclaim the furthest-right level shot
        ; so down shots are never dropped
        LDX t4
        BEQ as_drop
        BMI as_drop
        PHA
        LDA #0
        STA t8
        LDA #$FF
        STA t9
        LDY #MAX_SHOTS-1
as_evict:
        LDA s_vy,Y
        BNE as_ev_next
        LDA s_x,Y
        CMP t8
        BCC as_ev_next
        STA t8
        STY t9
as_ev_next:
        DEY
        BPL as_evict
        PLA
        LDY t9
        BPL as_free
as_drop:
        RTS
as_free:
        CPY s_top
        BCC as_in
        INY
        STY s_top
        DEY
as_in:
        STA s_kind,Y
        LDA t0
        STA s_x,Y
        LDA t1
        STA s_y,Y
        LDA #0
        STA s_xf,Y
        STA s_yf,Y
        LDA t2
        STA s_vx,Y
        LDA t3
        STA s_vxf,Y
        LDA t4
        STA s_vy,Y
        LDA t5
        STA s_vyf,Y
        RTS

update_shots:
        LDA #0
        STA t9              ; the new S_TOP: past the highest left
        LDX s_top
        JMP ush_next
ush_loop:
        LDA s_kind,X
        BEQ ush_next
        LDA s_xf,X
        CLC
        ADC s_vxf,X
        STA s_xf,X
        LDA s_x,X
        ADC s_vx,X
        STA s_x,X
        BCS ush_kill
        CMP #196            ; off the right
        BCS ush_kill
        LDA s_vy,X          ; level, the most of them: no more to do
        ORA s_vyf,X
        BEQ ush_live
        LDA s_yf,X
        CLC
        ADC s_vyf,X
        STA s_yf,X
        LDA s_y,X
        ADC s_vy,X
        STA s_y,X
        CMP #24
        BCC ush_kill
        CMP #208
        BCC ush_live        ; (into the terrain: see DRAW_SHOTS)
ush_kill:
        LDA #0
        STA s_kind,X
        BEQ ush_next
ush_live:
        LDA t9
        BNE ush_next
        INX
        STX t9
        DEX
ush_next:
        DEX
        BPL ush_loop
        LDA t9
        STA s_top
        RTS

; ---------------------------------------------------------------------------
; The beam
; ---------------------------------------------------------------------------
fire_beam:
        LDX #0
        LDA bm_on
        BEQ fb_slot
        INX
        LDA bm_on+1
        BEQ fb_slot
        RTS
fb_slot:
        LDA #1
        STA bm_on,X
        LDA p_x
        CLC
        ADC #14             ; nose: +28 pixels
        STA bm_x,X
        LDA #0
        STA bm_xf,X
        STA bm_len,X
        LDA p_y
        CLC
        ADC #7
        STA bm_y,X
        ; height 4..16 and damage 3..17 grow with the charge
        LDY p_charge
        LDA beam_h_of,Y
        STA bm_h,X
        LDA beam_dmg_of,Y
        STA bm_dmg,X
        ; no enemy has been hit by this beam yet
        LDA not_bit,X
        STA t0
        LDY #MAX_ENEMIES-1
fb_clear:
        LDA e_beam,Y
        AND t0
        STA e_beam,Y
        DEY
        BPL fb_clear
        LDA #0
        STA boss_beam,X
        LDA #SFX_BEAM
        JMP sfx_play

update_beams:
        LDX #1
ub_loop:
        LDA bm_on,X
        BEQ ub_next
        LDA bm_xf,X
        CLC
        ADC #$80            ; 7 pixels a frame
        STA bm_xf,X
        LDA bm_x,X
        ADC #3
        STA bm_x,X
        BCS ub_off
        LDA bm_len,X
        CLC
        ADC #7
        CMP #52
        BCC ub_len
        LDA #52
ub_len:
        STA bm_len,X
        ; off the right when its tail is
        LSR
        STA t0
        LDA bm_x,X
        SEC
        SBC t0
        CMP #195
        BCC ub_draw
ub_off:
        LDA #0
        STA bm_on,X
        BEQ ub_next
ub_draw:
        ; one stretched sprite, its right end at the beam's head
        LDA bm_x,X
        ASL
        STA t0
        LDA #0
        ROL
        STA t1
        LDA t0
        SEC
        SBC #64+48-24       ; 48 pixels wide, sprite x 24 at the left edge
        STA t0
        LDA t1
        SBC #0
        STA spr_xhi
        BMI ub_next
        LDA #LIGHT_BLUE
        STA spr_col
        LDA #F_XE
        STA spr_flags
        LDY bm_h,X
        LDA beam_ptr_of,Y
        STX t7
        PHA
        LDA bm_y,X
        CLC
        ADC #18-10
        TAY
        PLA
        LDX t0
        JSR add_sprite
        LDX t7
ub_next:
        DEX
        BPL ub_loop
        RTS

; ---------------------------------------------------------------------------
; The ship's sprites and its pods
; ---------------------------------------------------------------------------
pod_spots:
        LDX #0
ps_loop:
        CPX p_pods
        BCS ps_done
        LDA p_orbit
        CPX #0
        BEQ ps_a
        EOR #$80            ; the other pod, half way round
ps_a:
        STA t0
        CLC
        ADC #64             ; cos
        TAY
        LDA sin_tab,Y
        LDY #3              ; 6 pixels = 3 units
        JSR smul
        CLC
        ADC p_x
        CLC
        ADC #7              ; +14 pixels
        STA pod_x,X
        LDY t0
        LDA sin_tab,Y
        LDY #17
        JSR smul
        CLC
        ADC p_y
        CLC
        ADC #6
        STA pod_y,X
        INX
        BNE ps_loop
ps_done:
        RTS

ship_sprites:
        LDA p_alive
        BNE ssp_done_j742
        JMP ssp_done
ssp_done_j742:
        ; it blinks while a respawn shields it
        LDA p_invuln
        BEQ ssp_show
        LDA p_flyin
        BNE ssp_show
        LDA p_invuln
        AND #4
        BEQ ssp_done_j750
        JMP ssp_done
ssp_done_j750:
ssp_show:
        LDA p_pods
        BEQ ssp_body
        JSR pod_spots
        LDX #0
ssp_pod:
        CPX p_pods
        BCS ssp_body
        STX t7
        LDA #LIGHT_BLUE
        STA spr_col
        LDA #0
        STA spr_flags
        LDA pod_x,X
        LDY pod_y,X
        JSR centred_xy
        LDA frame
        AND #8
        BEQ ssp_p0
        LDA #P_POD1
        BNE ssp_p
ssp_p0:
        LDA #P_POD0
ssp_p:
        JSR add_sprite
        LDX t7
        INX
        BNE ssp_pod
ssp_body:
        JSR ship_screen
        LDA #LIGHT_GREY
        STA spr_col
        LDA #0
        STA spr_flags
        LDA ship_sx
        CLC
        ADC #24
        TAX
        LDA ship_sxh
        ADC #0
        STA spr_xhi
        LDA ship_sy
        CLC
        ADC #50-4
        TAY
        STY t6
        LDA #P_SHIP_L
        STX t5
        JSR add_sprite
        ; the nose, glowing as the beam charges
        LDA t5
        CLC
        ADC #24
        TAX
        LDA spr_xhi
        ADC #0
        STA spr_xhi
        LDY p_charge
        LDA nose_of,Y       ; the nose glows as the beam charges
        CPY #70
        BCC ssp_n
        LDA frame           ; full: it flashes
        AND #4
        BEQ ssp_n0
        LDA #P_SHIP_C4
        BNE ssp_n
ssp_n0:
        LDA #P_SHIP_C3
ssp_n:
        LDY t6
        JSR add_sprite
ssp_done:
        RTS

; A, Y = x units, y pixels+32 of a centre: X, spr_xhi, Y = the position of a
; 24x21 sprite drawn round it.
centred_xy:
        ASL
        STA t8
        LDA #0
        ROL
        STA spr_xhi
        LDA t8
        SEC
        SBC #64+12-24
        TAX
        LDA spr_xhi
        SBC #0
        STA spr_xhi
        TYA
        CLC
        ADC #18-10
        TAY
        RTS

; ---------------------------------------------------------------------------
; Power-ups
; ---------------------------------------------------------------------------
; Drops one at (X = x units, Y = y pixels+32), chosen from what the ship lacks.
drop_pickup:
        STX t0
        STY t1
        LDY #MAX_PICKUPS-1
dp_find:
        LDA k_type,Y
        BEQ dp_free
        DEY
        BPL dp_find
        RTS
dp_free:
        STY t2
        ; the wants: W twice while the weapon can grow, B, S; otherwise *
        LDX #0
        LDA p_weapon
        CMP #4
        BCS dp_w
        LDA #PK_W
        STA wants,X
        INX
        STA wants,X
        INX
dp_w:
        LDA p_pods
        CMP #2
        BCS dp_b
        LDA #PK_B
        STA wants,X
        INX
dp_b:
        LDA p_speed
        CMP #3
        BCS dp_s
        LDA #PK_S
        STA wants,X
        INX
dp_s:
        LDA #PK_STAR
        CPX #0
        BEQ dp_take
        STX t3
        JSR rnd
dp_mod:
        CMP t3
        BCC dp_pick
        SBC t3
        BCS dp_mod
dp_pick:
        TAX
        LDA wants,X
dp_take:
        LDY t2
        STA k_type,Y
        LDA t0
        STA k_x,Y
        LDA t1
        STA k_y0,Y
        LDA #0
        STA k_xf,Y
        STA k_t,Y
        RTS

update_pickups:
        LDX #MAX_PICKUPS-1
up_loop:
        LDA k_type,X
        BNE up_next_j916
        JMP up_next
up_next_j916:
        INC k_t,X
        LDA k_xf,X
        SEC
        SBC #$4D            ; 0.6 pixels a frame
        STA k_xf,X
        LDA k_x,X
        SBC #0
        STA k_x,X
        CMP #26
        BCC up_kill
        ; bobbing 4 pixels
        LDA k_t,X
        ASL
        ADC k_t,X           ; t * 3.26 ~ t * 3
        TAY
        LDA sin_tab,Y
        LDY #4
        JSR smul            ; 4 pixels up and down
        CLC
        ADC k_y0,X
        STA k_y,X
        ; collected?
        LDA p_alive
        BEQ up_draw
        LDA p_x
        CLC
        ADC #8              ; the ship's middle, +16 pixels
        SEC
        SBC k_x,X
        BCS up_dx
        EOR #$FF
        ADC #1
up_dx:
        CMP #8
        BCS up_draw
        LDA p_y
        CLC
        ADC #7
        SEC
        SBC k_y,X
        BCS up_dy
        EOR #$FF
        ADC #1
up_dy:
        CMP #10
        BCS up_draw
        STX t7
        JSR collect
        LDX t7
up_kill:
        LDA #0
        STA k_type,X
        BEQ up_next
up_draw:
        LDA k_t,X
        AND #31
        CMP #26
        BCS up_next         ; it blinks
        STX t7
        LDY k_type,X
        LDA pickup_col-1,Y
        STA spr_col
        LDA #F_HIRES
        STA spr_flags
        LDA pickup_ptr-1,Y
        PHA
        LDA k_x,X
        LDY k_y,X
        JSR centred_xy
        PLA
        JSR add_sprite
        LDX t7
up_next:
        DEX
        BMI up_loop_j991
        JMP up_loop
up_loop_j991:
        RTS

; The ship picks up power-up X.
collect:
        LDA #SFX_POWER
        JSR sfx_play
        LDA k_x,X
        STA t0
        LDA k_y,X
        STA t1
        LDY k_type,X
        CPY #PK_STAR
        BEQ cl_points
        LDA p_speed-1,Y     ; p_speed, p_weapon, p_pods follow S, W, B
        CMP pickup_max-1,Y
        BCS cl_points
        CLC
        ADC #1
        STA p_speed-1,Y
        LDA pickup_text_lo-1,Y
        LDX pickup_text_hi-1,Y
        JMP popup_text
cl_points:
        LDA #0
        LDX #$05            ; 500, or 1000 for a star
        CPY #PK_STAR
        BNE cl_500
        LDX #$10
cl_500:
        LDY #0
        JMP add_score_pop

; ---------------------------------------------------------------------------
; The score, in BCD: score+0 tens and units ... score+3 millions
; ---------------------------------------------------------------------------
; Adds (Y X A) BCD to the score, and shows it as a popup at (t0 units, t1).
add_score_pop:
        STA t2
        STX t3
        STY t4
        JSR add_score
        JMP popup_score
; Adds BCD (Y X A): A tens/units, X thousands/hundreds, Y 100k/10k.
add_score:
        STA t2
        STX t3
        STY t4
        SED
        CLC
        LDA score
        ADC t2
        STA score
        LDA score+1
        ADC t3
        STA score+1
        LDA score+2
        ADC t4
        STA score+2
        LDA score+3
        ADC #0
        STA score+3
        CLD
        LDA #1
        STA hud_dirty
        ; an extra ship at 20000, then 60000, then every 60000
        LDA score+3
        CMP next_life+2
        BCC asc_done
        BNE asc_life
        LDA score+2
        CMP next_life+1
        BCC asc_done
        BNE asc_life
        LDA score+1
        CMP next_life
        BCC asc_done
asc_life:
        INC lives
        LDY #$06            ; +40000 once (20000->60000), then +60000
        LDA next_life+2
        BNE asc_40
        LDA next_life+1
        CMP #$06
        BCS asc_40
        LDY #$04
asc_40:
        STY t5
        SED
        CLC
        LDA next_life+1
        ADC t5
        STA next_life+1
        LDA next_life+2
        ADC #0
        STA next_life+2
        CLD
        LDA #SFX_ONEUP
        JSR sfx_play
        ; keep t0-t3 intact so add_score_pop can still show its score popup
        LDA t0
        PHA
        LDA t1
        PHA
        LDA t2
        PHA
        LDA t3
        PHA
        LDA p_x
        CLC
        ADC #8
        STA t0
        LDA p_y
        STA t1
        LDA #<txt_1up
        LDX #>txt_1up
        JSR popup_text
        PLA
        STA t3
        PLA
        STA t2
        PLA
        STA t1
        PLA
        STA t0
asc_done:
        RTS

; ---------------------------------------------------------------------------
; The HUD, rows 21-24 of screen A (row 21 kept blank black, no blue divider)
; ---------------------------------------------------------------------------
draw_hud:
        LDX #39
dh_clear:
        LDA #C_SKY
        STA SCREEN_A+21*40,X
        STA SCREEN_B+21*40,X
        STA SCREEN_A+22*40,X
        STA SCREEN_A+23*40,X
        STA SCREEN_A+24*40,X
        STA SCREEN_B+22*40,X
        STA SCREEN_B+23*40,X
        STA SCREEN_B+24*40,X
        LDA #BLACK
        STA COLORS+21*40,X
        LDA #WHITE
        STA COLORS+22*40,X
        STA COLORS+23*40,X
        STA COLORS+24*40,X
        DEX
        BPL dh_clear
        LDA #<hud_text
        LDX #>hud_text
        JSR print_list_a
        ; the stage's name, on the right
        LDX stage5
        LDA stage_name_lo,X
        STA src
        LDA stage_name_hi,X
        STA src+1
        JSR strlen
        STA t0
        LDA #39
        SEC
        SBC t0
        TAY
        LDX #0
dh_name:
        STY t1
        LDY #0
        LDA (src),Y
        BEQ dh_named
        AND #$3F
        LDY t1
        STA SCREEN_A+23*40,Y
        LDA #GREY
        STA COLORS+23*40,Y
        INC src
        BNE dh_n
        INC src+1
dh_n:
        INY
        BNE dh_name
dh_named:
        LDA #1
        STA hud_dirty
        LDA #$FF
        STA hud_charge
        RTS

update_hud:
        LDA hud_dirty
        BEQ uh_gauge
        LDA #0
        STA hud_dirty
        ; score
        LDX #5
        LDY #3
        JSR print_score
        ; the high score: the best of this and the table's top
        LDA score+3
        CMP hi_score+3
        BCC uh_hi
        BNE uh_ours
        LDA score+2
        CMP hi_score+2
        BCC uh_hi
        BNE uh_ours
        LDA score+1
        CMP hi_score+1
        BCC uh_hi
        BNE uh_ours
        LDA score
        CMP hi_score
        BCC uh_hi
uh_ours:
        LDX #3
uh_copy:
        LDA score,X
        STA hi_score,X
        DEX
        BPL uh_copy
uh_hi:
        LDX #28
        LDY #3+4
        JSR print_score
        ; ships in reserve
        LDX #0
uh_lives:
        LDA #C_SKY
        CPX lives
        BCS uh_l
        LDA #C_LIFE
uh_l:
        STA SCREEN_A+22*40+13,X
        LDA #LIGHT_GREY
        STA COLORS+22*40+13,X
        INX
        CPX #4
        BNE uh_lives
        ; the stage
        LDA stage5
        CLC
        ADC #'1'
        STA SCREEN_A+22*40+38
uh_gauge:
        LDA p_charge
        CMP #70
        BCC uh_part
        LDA frame           ; full: it flashes, so redrawn as the flash changes
        AND #8
        ORA #$80
        CMP hud_charge
        BEQ uh_done
        STA hud_charge
        AND #8
        BEQ uh_fb
        LDA #WHITE
        BNE uh_fall
uh_fb:
        LDA #LIGHT_BLUE
uh_fall:
        LDX #15
uh_fcell:
        STA COLORS+23*40+6,X
        DEX
        BPL uh_fcell
        RTS
uh_part:
        TAY                 ; redrawn as the lit part changes
        LDA gauge_lit,Y
        CMP hud_charge
        BEQ uh_done
        STA hud_charge
        STA t0
        LDX #0
uh_cell:
        LDA #BLUE
        CPX t0
        BCS uh_set
        LDA gauge_col,X
uh_set:
        STA COLORS+23*40+6,X
        INX
        CPX #16
        BNE uh_cell
uh_done:
        RTS

; Seven digits of the BCD number at score+Y-3..score+Y (Y = 3 the score,
; 7 the high score) at column X of row 22.
print_score:
        STX t0
        LDA score,Y         ; the top byte: only its low digit shows
        AND #$0F
        ORA #'0'
        STA SCREEN_A+22*40,X
        INX
        DEY
        LDA #3
        STA t1
psc_byte:
        LDA score,Y
        LSR
        LSR
        LSR
        LSR
        ORA #'0'
        STA SCREEN_A+22*40,X
        INX
        LDA score,Y
        AND #$0F
        ORA #'0'
        STA SCREEN_A+22*40,X
        INX
        DEY
        DEC t1
        BNE psc_byte
        RTS
mod_8:
; ===========================================================================
; THE ENEMIES
; Each enemy has a kind, a position (x in units of two pixels, y in pixels,
; both plus 32, with fractions), and what its kind needs: a speed, a timer,
; a wave's centre line and phase, a group. Things that stand on the terrain
; (robots, turrets) keep a world x in pixels instead and move with it.
; ===========================================================================

; ---------------------------------------------------------------------------
; Waves: the stage's list of when, what, where and how many
; ---------------------------------------------------------------------------
first_wave:
        LDY #0
        LDA (wave_ptr),Y
        STA wave_at
        INY
        LDA (wave_ptr),Y
        STA wave_at+1
        RTS

spawn_waves:
        LDA wave_at+1
        CMP #$FF
        BEQ sw_none
        CMP scroll_x+1
        BCC sw_now
        BNE sw_none
        LDA scroll_x
        CMP wave_at
        BCC sw_none
sw_now:
        LDY #2
        LDA (wave_ptr),Y
        STA w_kind
        INY
        LDA (wave_ptr),Y
        CLC
        ADC #32
        STA w_y
        INY
        LDA (wave_ptr),Y
        STA w_count
        INY
        LDA (wave_ptr),Y
        STA w_aux
        LDA wave_ptr
        CLC
        ADC #6
        STA wave_ptr
        BCC sw_p
        INC wave_ptr+1
sw_p:
        JSR first_wave
        JSR spawn_wave
        JMP spawn_waves
sw_none:
        RTS

spawn_wave:
        LDX w_kind
        LDA wave_lo,X
        STA t0
        LDA wave_hi,X
        STA t1
        JMP (t0)

wave_lo:
        BYTE <wv_swarm,<wv_darters,<wv_spores,<wv_snake,<wv_robots
        BYTE <wv_turrets,<wv_cruiser,<wv_carrier,<wv_rear
wave_hi:
        BYTE >wv_swarm,>wv_darters,>wv_spores,>wv_snake,>wv_robots
        BYTE >wv_turrets,>wv_cruiser,>wv_carrier,>wv_rear

; X = a free enemy slot for kind A, set up with its toughness; carry set if
; there was none.
new_enemy:
        STA t9
        LDX #0              ; the lowest free place (loops go up to E_TOP)
ne_find:
        LDA e_kind,X
        BEQ ne_free
        INX
        CPX #MAX_ENEMIES
        BCC ne_find
        SEC
        RTS
ne_free:
        CPX e_top
        BCC ne_in
        INX
        STX e_top
        DEX
ne_in:
        LDA t9
        STA e_kind,X
        TAY
        LDA kind_hp-1,Y
        CMP #2
        BCC ne_hp
        ; tougher as the stages go by: big ones eight times as much
        LDA kind_big-1,Y
        BEQ ne_small
        LDA toughness
        ASL
        ASL
        ASL
        CLC
        ADC kind_hp-1,Y
        BNE ne_hp
ne_small:
        LDA kind_hp-1,Y
        CLC
        ADC toughness
ne_hp:
        STA e_hp,X
        LDA #0
        STA e_xf,X
        STA e_yf,X
        STA e_vx,X
        STA e_vxf,X
        STA e_vy,X
        STA e_vyf,X
        STA e_t,X
        STA e_st,X
        STA e_tm,X
        STA e_flash,X
        STA e_beam,X
        STA e_ang,X
        STA e_angf,X
        STA e_dying,X
        STA e_aux,X
        STA e_wxh,X
        LDA #$FF
        STA e_grp,X
        CLC
        RTS

wv_swarm:
        ; a group, for the bonus
        LDX #MAX_GROUPS-1
wsw_grp:
        LDA grp_size,X
        BEQ wsw_g
        DEX
        BPL wsw_grp
        LDX #0
wsw_g:
        LDA w_count
        STA grp_size,X
        LDA #0
        STA grp_killed,X
        STX t5
        JSR rnd
        AND #15
        ADC #14
        STA t6              ; amplitude 14-30
        LDA #0
        STA t7
wsw_one:
        LDA #K_DRIFTER
        JSR new_enemy
        BCS wsw_done
        LDA t7
        ASL
        ASL
        ASL
        ADC #192+7          ; 14 pixels off the right, then 16 apart
        STA e_x,X
        LDA w_y
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -1.15 pixels a frame
        STA e_vx,X
        LDA #$6D
        STA e_vxf,X
        LDA t6
        STA e_amp,X
        LDA t7
        ASL
        ASL
        ASL
        ASL
        ASL
        SEC
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7              ; i * 22: a phase of 0.55 each
        STA e_ang,X
        LDA t5
        STA e_grp,X
        INC t7
        LDA t7
        CMP w_count
        BNE wsw_one
wsw_done:
        RTS

wv_darters:
        LDA #0
        STA t7
        ; centred on the wave's line, 20 pixels apart
        LDA w_count
        SEC
        SBC #1
        STA t0
        ASL
        ASL
        ADC t0
        ASL                 ; (n-1)*10
        STA t6
        LDA w_y
        SEC
        SBC t6
        STA t6              ; the first one's y
wdt_one:
        LDA #K_DARTER
        JSR new_enemy
        BCS wdt_done
        LDA t7
        ASL
        ASL
        ADC t7
        ASL
        ADC t7              ; i * 11 units = 22 pixels
        ADC #192+8
        STA e_x,X
        LDA t6
        JSR clamp_y12
        STA e_y,X
        LDA #$FC            ; -3.4 pixels a frame = -1.7 units
        STA e_vx,X
        LDA #$4D
        STA e_vxf,X
        ; it brakes somewhere between 170 and 250 pixels across
        JSR rnd
        AND #31
        CLC
        ADC #85+32
        ADC #8
        STA e_aux,X         ; where it stops, in units
        LDA t6
        CLC
        ADC #20
        STA t6
        INC t7
        LDA t7
        CMP w_count
        BNE wdt_one
wdt_done:
        RTS

; A = y; back between 12 and 156 pixels (44..188)
clamp_y12:
        CMP #44
        BCS cy_lo
        LDA #44
cy_lo:
        CMP #188
        BCC cy_hi
        LDA #188
cy_hi:
        RTS

wv_spores:
        LDA #0
        STA t7
wsp_one:
        LDA #K_SPORE
        JSR new_enemy
        BCS wsp_done
        LDA t7
        ASL
        ASL
        STA t0
        ASL
        ADC t0
        ADC t7              ; i * 13 units = 26 pixels (34 on the web)
        ADC #192+6
        STA e_x,X
        JSR rnd
        AND #63
        SEC
        SBC #24
        CLC
        ADC w_y
        CMP #46
        BCS wsp_y
        LDA #46
wsp_y:
        CMP #186
        BCC wsp_y2
        LDA #186
wsp_y2:
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -0.55 pixels a frame
        STA e_vx,X
        LDA #$B9
        STA e_vxf,X
        JSR rnd
        STA e_ang,X
        INC t7
        LDA t7
        CMP w_count
        BCC wsp_one
        BEQ wsp_one         ; one more than the count
wsp_done:
        RTS

wv_snake:
        LDA snake_on
        BEQ wsn_go
        JMP wv_darters      ; one snake at a time
wsn_go:
        LDA #K_HEAD
        JSR new_enemy
        BCC wsn_done_j317
        JMP wsn_done
wsn_done_j317:
        STX snake_head
        LDA #1
        STA snake_on
        LDA #192+7
        STA e_x,X
        LDA w_y
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -0.95 pixels a frame
        STA e_vx,X
        LDA #$0D
        STA e_vxf,X
        LDA #70
        STA e_tm,X
        ; the trail, as if it had been swimming in from off the screen
        LDY #0
        STY trail_pos
        LDA #192+7
        STA t0
        LDA #0
        STA t1
wsn_trail:
        TYA                 ; k frames ago is at -k
        EOR #$FF
        CLC
        ADC #1
        AND #127
        TAX
        LDA t0
        STA trail_x,X
        LDA w_y
        STA trail_y,X
        LDA t1
        CLC
        ADC #$7A            ; 0.95 pixels apart = 0.475 units
        STA t1
        BCC wsn_t
        INC t0
wsn_t:
        INY
        BPL wsn_trail
        LDA #0
        STA trail_pos
        ; its body: 8 links, and more on later stages
        LDA stage_index
        CMP #4
        BCC wsn_n
        LDA #4
wsn_n:
        CLC
        ADC #8
        STA t6
        LDA #1
        STA t7
wsn_link:
        LDA #K_SEGMENT
        JSR new_enemy
        BCS wsn_done
        LDA t7
        STA e_aux,X         ; which link
        ASL
        ASL
        ADC #192+7
        STA e_x,X
        LDA w_y
        STA e_y,X
        INC t7
        DEC t6
        BNE wsn_link
wsn_done:
        RTS

; Robots, at the places the stage keeps for them.
wv_robots:
        LDA #0
        STA t7
wrb_one:
        LDA t7
        CMP w_count
        BCS wrb_done
        JSR spot_t7         ; t0/t1 = world x, t2 = floor height
        LDA #K_ROBOT
        JSR new_enemy
        BCS wrb_done
        LDA t0
        STA e_wx,X
        LDA t1
        STA e_wxh,X
        LDA #168+32
        SEC
        SBC t2
        STA e_y0,X          ; the floor under its feet
        LDA #$FF
        STA e_aux,X         ; facing left
        JSR rnd
        AND #31
        ADC #40
        STA e_tm,X          ; its first reload
        JSR ground_x
        INC t7
        BNE wrb_one
wrb_done:
        RTS

wv_turrets:
        LDA #0
        STA t7
wtr_one:
        LDA t7
        CMP w_count
        BCS wtr_done
        JSR spot_t7
        LDA #K_TURRET
        JSR new_enemy
        BCS wtr_done
        LDA t0
        STA e_wx,X
        LDA t1
        STA e_wxh,X
        LDA t2
        CLC
        ADC #32+5           ; hanging just under the ceiling
        STA e_y,X
        LDA #105-8          ; aiming down and back (pi/2 + 0.8)
        STA e_aux,X
        JSR rnd
        AND #63
        ADC #40
        STA e_tm,X
        JSR ground_x
        INC t7
        BNE wtr_one
wtr_done:
        RTS

; t0/t1 = world x, t2 = height of spot w_aux + t7
spot_t7:
        LDA w_aux
        CLC
        ADC t7
        STA t0
        ASL
        ADC t0
        TAY
        LDA (spots_ptr),Y
        STA t0
        INY
        LDA (spots_ptr),Y
        STA t1
        INY
        LDA (spots_ptr),Y
        STA t2
        RTS

wv_cruiser:
        LDA #K_CRUISER
        JSR new_enemy
        BCS wcr_done
        LDA #192+17
        STA e_x,X
        LDA w_y
        CMP #26+32
        BCS wcr_y
        LDA #26+32
wcr_y:
        CMP #168-26+32
        BCC wcr_y2
        LDA #168-26+32
wcr_y2:
        STA e_y,X
        LDA #$FF            ; -0.7 pixels a frame
        STA e_vx,X
        LDA #$A6
        STA e_vxf,X
        LDA #60
        STA e_tm,X
        LDA e_hp,X
        LSR
        STA e_amp,X         ; it smokes below half
wcr_done:
        RTS

wv_carrier:
        LDA #K_CARRIER
        JSR new_enemy
        BCS wca_done
        LDA #192+8
        STA e_x,X
        LDA w_y
        STA e_y,X
        STA e_y0,X
        LDA #$FF
        STA e_vx,X
        LDA #$A6
        STA e_vxf,X
wca_done:
        RTS

wv_rear:
        ; the warning at the left edge
        LDA w_y
        STA warn_y
        LDA #80
        STA warn_t
        LDA #0
        STA t7
wre_one:
        LDA #K_REAR
        JSR new_enemy
        BCS wre_done
        LDA t7
        ASL
        ASL
        ASL                 ; i * 8 units = 16 pixels apart
        STA t0
        LDA #32-10
        SEC
        SBC t0
        STA e_x,X
        LDA t7
        ASL
        ASL
        ASL
        ADC t7
        ASL                 ; i * 18
        CLC
        ADC w_y
        SEC
        SBC #18
        JSR clamp_y12
        STA e_y,X
        LDA #1              ; 2.4 pixels a frame = 1.2 units
        STA e_vx,X
        LDA #$33
        STA e_vxf,X
        LDA #70
        STA e_tm,X          ; waits for the warning
        INC t7
        LDA t7
        CMP #3
        BNE wre_one
wre_done:
        RTS

; ---------------------------------------------------------------------------
; Each frame
; ---------------------------------------------------------------------------
update_enemies:
        LDA warn_t
        BEQ ue_go
        DEC warn_t
ue_go:
        LDA snake_on
        BEQ ue_loop0
        ; the snake's head leaves a trail
        LDX snake_head
        LDA e_kind,X
        CMP #K_HEAD
        BNE ue_nosnake
        INC trail_pos
        LDA trail_pos
        AND #127
        STA trail_pos
        TAY
        LDA e_x,X
        STA trail_x,Y
        LDA e_y,X
        STA trail_y,Y
        JMP ue_loop0
ue_nosnake:
        LDA #0
        STA snake_on
ue_loop0:
        LDX e_top
        JMP ue_next
ue_loop:
        LDA e_kind,X
        BEQ ue_one_j596
        JMP ue_one
ue_one_j596:
ue_next:
        DEX
        BPL ue_loop
        ; the ones there now, for the collisions: where, and how near counts;
        ; and the box the ones shots can hit are in
        LDA #255
        STA box_x
        STA box_y0
        LDA #0
        STA box_x1
        STA box_y1
        LDY #0
        STY t4              ; the new E_TOP: past the highest there
        LDX e_top
        JMP ue_ln
ue_list:
        LDA e_kind,X
        BNE ue_ln_j611
        JMP ue_ln
ue_ln_j611:
        STX t1
        STA t0
        LDA t4
        BNE ue_lt
        INX
        STX t4
        DEX
ue_lt:
        TXA
        STA act_list,Y
        LDA e_x,X
        STA act_x,Y
        LDA e_y,X
        STA act_y,Y
        LDA e_dying,X
        STA t2
        LDA e_tm,X
        STA t3
        LDX t0
        LDA kind_hw3-1,X
        STA act_hw,Y
        LDA kind_hh2-1,X
        STA act_hh,Y
        STA act_rh,Y
        CPX #K_REAR
        BNE ue_lseen
        LDA t3              ; a rear one, still to come: not there at all
        BEQ ue_lseen
        LDA #0
        STA act_rh,Y
        STA act_hh,Y
ue_lseen:
        LDA t2              ; dying: shots go through, but it can still ram
        BEQ ue_lbox
        LDA #0
        STA act_hh,Y
ue_lbox:
        LDA act_hh,Y
        BEQ ue_lok
        LDA act_x,Y
        SEC
        SBC act_hw,Y
        BCS ue_bx
        LDA #0
ue_bx:
        CMP box_x
        BCS ue_bx1
        STA box_x
ue_bx1:
        LDA act_x,Y
        CLC
        ADC act_hw,Y
        BCC ue_bx2
        LDA #255
ue_bx2:
        CMP box_x1
        BCC ue_by0
        STA box_x1
ue_by0:
        LDA act_y,Y
        SEC
        SBC act_hh,Y
        BCS ue_by1
        LDA #0
ue_by1:
        CMP box_y0
        BCS ue_by2
        STA box_y0
ue_by2:
        LDA act_y,Y
        CLC
        ADC act_hh,Y
        BCC ue_by3
        LDA #255
ue_by3:
        CMP box_y1
        BCC ue_lok
        STA box_y1
ue_lok:
        LDX t1
        INY
ue_ln:
        DEX
        BMI ue_list_j679
        JMP ue_list
ue_list_j679:
        STY act_n
        LDA t4
        STA e_top
        RTS
ue_one:
        STX ex
        INC e_t,X
        LDA e_flash,X
        BEQ ue_f
        DEC e_flash,X
ue_f:
        LDA e_dying,X
        BEQ ue_move
        DEC e_dying,X
        BNE ue_move
        JSR kill_enemy
        LDX ex
        JMP ue_next
ue_move:
        LDY e_kind,X
        LDA move_lo-1,Y
        STA t0
        LDA move_hi-1,Y
        STA t1
        JSR ue_call
        LDX ex
        LDA e_kind,X
        BNE ue_next_j667
        JMP ue_next
ue_next_j667:
        ; gone off the screen?
        LDA e_x,X
        CMP #2
        BCC ue_gone
        CMP #252
        BCS ue_gone
        LDA e_y,X
        CMP #8
        BCC ue_gone
        CMP #224
        BCS ue_gone
        JSR enemy_sprite
        LDX ex
        JMP ue_next
ue_gone:
        LDA #0
        STA e_kind,X
        JMP ue_next
ue_call:
        JMP (t0)

move_lo:
        BYTE <mv_sine,<mv_darter,<mv_drift,<mv_snake,<mv_follow
        BYTE <mv_turret,<mv_robot,<mv_cruiser,<mv_drift,<mv_rear
move_hi:
        BYTE >mv_sine,>mv_darter,>mv_drift,>mv_snake,>mv_follow
        BYTE >mv_turret,>mv_robot,>mv_cruiser,>mv_drift,>mv_rear

; x += vx (8.8, units)
move_x:
        LDA e_xf,X
        CLC
        ADC e_vxf,X
        STA e_xf,X
        LDA e_x,X
        ADC e_vx,X
        STA e_x,X
        RTS
move_y:
        LDA e_yf,X
        CLC
        ADC e_vyf,X
        STA e_yf,X
        LDA e_y,X
        ADC e_vy,X
        STA e_y,X
        RTS

; Formation flyers: a sine wave, taking the odd potshot.
mv_sine:
        JSR move_x
        LDA e_angf,X
        CLC
        ADC #$D5            ; 0.045 radians a frame
        STA e_angf,X
        LDA e_ang,X
        ADC #1
        STA e_ang,X
        TAY
        LDA sin_tab,Y
        LDY e_amp,X
        JSR smul
        CLC
        ADC e_y0,X
        STA e_y,X
        JSR rnd
        BNE ms_done
        JSR rnd
        CMP fire_chance
        BCS ms_done
        LDA #0
        STA aim_off
        LDA #8
        JMP aim             ; at 1x speed (8 eighths)
ms_done:
        RTS

; Darts in fast, brakes, takes aim, fires, then peels away.
mv_darter:
        LDA e_st,X
        BEQ md_in
        CMP #1
        BNE md_wait_j705
        JMP md_wait
md_wait_j705:
        ; away: faster and faster
        LDA e_vxf,X
        SEC
        SBC #9              ; -0.07 pixels a frame each frame
        STA e_vxf,X
        LDA e_vx,X
        SBC #0
        STA e_vx,X
        CMP #$FE            ; no faster than -3.2 pixels a frame (-1.6 units = $FE.$66)
        BCC md_cap          ; $FD or lower: clamp both bytes
        BNE md_go           ; $FF: still below cap
        LDA e_vxf,X
        CMP #$66
        BCS md_go
md_cap:
        LDA #$FE
        STA e_vx,X
        LDA #$66
        STA e_vxf,X
md_go:
        JSR move_x
        JMP move_y
md_in:
        JSR move_x
        LDA e_aux,X
        CLC
        ADC #20             ; 40 pixels before its stop
        CMP e_x,X
        BCC md_fast
        ; brake: vx = min(-0.3 pixels, vx * 0.94)
        LDA e_vx,X
        STA t0
        LDA e_vxf,X
        STA t1
        LDY #4
md_sh:
        LDA t0
        CMP #$80
        ROR t0
        ROR t1
        DEY
        BNE md_sh
        LDA e_vxf,X
        SEC
        SBC t1
        STA e_vxf,X
        LDA e_vx,X
        SBC t0
        STA e_vx,X
        CMP #$FF
        BNE md_fast
        LDA e_vxf,X
        CMP #$D9            ; -0.15 units
        BCC md_fast
        LDA #$D9
        STA e_vxf,X
md_fast:
        LDA e_x,X
        CMP e_aux,X
        BCS md_done
        LDA #1
        STA e_st,X
        LDA #50
        STA e_tm,X
md_done:
        RTS
md_wait:
        LDA e_xf,X          ; drifting back at 0.3 pixels a frame
        SEC
        SBC #$26
        STA e_xf,X
        BCS md_w
        DEC e_x,X
md_w:
        DEC e_tm,X
        LDA e_tm,X
        CMP #25
        BNE md_w2
        LDA #0
        STA aim_off
        LDA #9              ; 1.15 x speed
        JSR aim
        LDX ex
md_w2:
        LDA e_tm,X
        BNE md_done
        LDA #2
        STA e_st,X
        LDA #$FF            ; -0.5 pixels a frame
        STA e_vx,X
        LDA #$80
        STA e_vxf,X
        LDA e_y,X
        CMP #84+32
        LDA #1              ; 1.1 pixels a frame, towards the middle and on
        LDY #$1A
        BCC md_down
        LDA #$FE
        LDY #$E6
md_down:
        STA e_vy,X
        TYA
        STA e_vyf,X
        RTS

; Spores and carriers: a slow bob across the screen.
mv_drift:
        JSR move_x
        LDA e_angf,X
        CLC
        ADC #$0A            ; 0.05 radians a frame
        STA e_angf,X
        LDA e_ang,X
        ADC #2
        STA e_ang,X
        TAY
        LDA sin_tab,Y
        LDY #6
        JSR smul
        CLC
        ADC e_y0,X
        STA e_y,X
        RTS

; A snake's head weaves; its body follows the trail.
mv_snake:
        JSR move_x
        LDA e_angf,X
        CLC
        ADC #$6E            ; 0.035 radians a frame
        STA e_angf,X
        LDA e_ang,X
        ADC #1
        STA e_ang,X
        TAY
        LDA sin_tab,Y
        LDY #28
        JSR smul
        CLC
        ADC e_y0,X
        STA e_y,X
        DEC e_tm,X
        BNE mn_done
        LDY fire_rate
        LDA reload120,Y     ; 120 frames over the fire rate
        STA e_tm,X
        LDA #0
        STA aim_off
        LDA #8
        JMP aim
mn_done:
        RTS

mv_follow:
        LDA snake_on
        BEQ mf_swim
        LDA e_aux,X
        BMI mf_swim         ; left over from an earlier snake
        ASL
        ASL
        ASL                 ; 8 frames a link behind
        STA t0
        LDA trail_pos
        SEC
        SBC t0
        AND #127
        TAY
        LDA trail_x,Y
        STA e_x,X
        LDA trail_y,Y
        STA e_y,X
        RTS
mf_swim:
        LDA #$80            ; the head has gone: never join another snake,
        STA e_aux,X
        LDA #$FF            ; but swim on after it
        STA e_vx,X
        LDA #$0D
        STA e_vxf,X
        JMP move_x

; Things on the terrain: their screen x from their world x. Far off to the
; right they wait at the edge of the range; off to the left they are gone.
ground_x:
        ; x units = (wx - scroll_x + 7 + 64) / 2
        LDA e_wx,X
        SEC
        SBC scroll_x
        STA t8
        LDA e_wxh,X
        SBC scroll_x+1
        STA t9
        LDA t8
        CLC
        ADC #71
        STA t8
        LDA t9
        ADC #0
        BMI gx_off
        CMP #2
        BCS gx_far
        LSR
        LDA t8
        ROR
        CMP #251
        BCS gx_far
        STA e_x,X
        LDA #0
        ROR
        STA e_xf,X
        RTS
gx_far:
        LDA #251
        STA e_x,X
        RTS
gx_off:
        LDA #0              ; gone off the left
        STA e_x,X
        RTS

; Hangs from the ceiling, turns towards the ship a little at a time, fires.
mv_turret:
        JSR ground_x
        LDX ex
        JSR angle_to_ship
        ; turn 2 units a frame towards it, between 6 and 122
        SEC
        SBC e_aux,X
        BMI mt_left
        CMP #2
        BCC mt_aim
        LDA e_aux,X
        CLC
        ADC #2
        BNE mt_set
mt_left:
        CMP #$FE
        BCS mt_aim
        LDA e_aux,X
        SEC
        SBC #2
mt_set:
        CMP #6
        BCS mt_s1
        LDA #6
mt_s1:
        CMP #123
        BCC mt_s2
        LDA #122
mt_s2:
        STA e_aux,X
mt_aim:
        DEC e_tm,X
        BNE mt_done
        JSR rnd
        AND #31
        ADC #90
        LDY fire_rate
        JSR scale_reload
        STA e_tm,X
        LDA e_x,X
        CMP #36
        BCC mt_done
        CMP #188
        BCS mt_done
        ; from the end of its barrel
        LDA e_aux,X
        STA b_ang
        LDA #8
        STA b_mul
        LDA #0
        STA b_kind
        JSR shoot_from_e
        LDA #SFX_ENEMY
        JMP sfx_play
mt_done:
        RTS

; Marches along the floor towards the ship, turns at walls and drops, and
; halts to fire.
mv_robot:
        LDA e_st,X          ; firing
        BEQ mr_walk
        DEC e_st,X
        LDA e_st,X
        CMP #20
        BEQ mr_place_j978
        JMP mr_place
mr_place_j978:
        ; the shot: plasma, at the ship
        LDA #SFX_ZAP
        JSR sfx_play
        LDX ex
        LDA #0
        STA aim_off
        LDA #BK_PLASMA
        STA b_kind
        LDA #9
        JSR aim_kind
        LDX ex
        JMP mr_place
mr_walk:
        LDA e_tm,X
        BEQ mr_reloaded
        DEC e_tm,X
mr_reloaded:
        ; face the ship while it is on screen
        LDA p_alive
        BEQ mr_step
        LDA e_x,X
        CMP #38
        BCC mr_step
        CMP #186
        BCS mr_step
        LDA p_x
        CLC
        ADC #8
        SEC
        SBC e_x,X
        BEQ mr_step
        LDY #1
        BCS mr_face
        LDY #$FF
mr_face:
        TYA
        CMP e_aux,X
        BEQ mr_fire
        LDA e_angf,X        ; (a turn waits 40 frames)
        BNE mr_fire
        TYA
        STA e_aux,X
        LDA #40
        STA e_angf,X
mr_fire:
        ; in sight in front of it: stop and fire
        LDA e_tm,X
        BNE mr_step
        LDA p_x
        CLC
        ADC #8
        CMP e_x,X
        BEQ mr_step
        BCC mr_fleft
        LDA e_aux,X
        BMI mr_step         ; behind it
        BPL mr_fok
mr_fleft:
        LDA e_aux,X
        BPL mr_step         ; behind it
mr_fok:
        LDA p_y
        CMP e_y,X
        BCS mr_step         ; below its chest
        LDA #40
        STA e_st,X
        JSR rnd
        AND #63
        ADC #150
        LDY fire_rate
        JSR scale_reload
        STA e_tm,X
        JMP mr_place
mr_step:
        ; stay at guard post until scrolled onto screen so off-screen robots
        ; never wander blindly onto a retro computer before col_floor exists!
        LDA e_x,X
        CMP #188
        BCS mr_place
        LDA e_angf,X
        BEQ mr_go
        DEC e_angf,X
mr_go:
        ; walk 0.3 pixels a frame, unless the way is blocked
        JSR robot_blocked
        BCC mr_walking
        LDA e_angf,X
        BNE mr_place
        LDA e_aux,X
        EOR #$FE            ; turn round
        STA e_aux,X
        LDA #40
        STA e_angf,X
        BNE mr_place
mr_walking:
        LDA e_aux,X
        BMI mr_left
        LDA e_vxf,X         ; (walked: in e_vxf, 256ths of a pixel)
        CLC
        ADC #77
        STA e_vxf,X
        LDA e_wx,X
        ADC #0
        STA e_wx,X
        BCC mr_wr
        INC e_wxh,X
mr_wr:
        JMP mr_place
mr_left:
        LDA e_vxf,X
        SEC
        SBC #77
        STA e_vxf,X
        LDA e_wx,X
        SBC #0
        STA e_wx,X
        BCS mr_place
        DEC e_wxh,X
mr_place:
        JSR ground_x
        LDX ex
        ; standing on the floor under it
        JSR e_column
        CMP #40
        BCS mr_keep
        TAY
        LDA col_floor,Y
        STA e_y0,X
mr_keep:
        LDA e_y0,X
        SEC
        SBC #15
        STA e_y,X
        RTS

; X = robot: carry set if it cannot step on: a wall or drop ahead, or
; another robot in the way.
robot_blocked:
        JSR e_column
        CMP #40
        BCS rb_open
        TAY
        LDA e_aux,X
        BMI rb_l
        INY
        CPY #40
        BCS rb_open
        BCC rb_cmp
rb_l:
        DEY
        BMI rb_open
rb_cmp:
        LDA col_floor,Y
        SEC
        SBC e_y0,X
        BCS rb_abs
        EOR #$FF
        ADC #1
rb_abs:
        CMP #7
        BCS rb_blocked
        ; another robot just ahead? (of last frame's list of those there)
        LDA act_n
        STA rb_k
rb_other:
        DEC rb_k
        BMI rb_open
        LDY rb_k
        LDA act_list,Y
        TAY
        CPY ex
        BEQ rb_on
        LDA e_kind,Y
        CMP #K_ROBOT
        BNE rb_on
        LDA e_x,Y
        SEC
        SBC e_x,X
        EOR e_aux,X
        BMI rb_on           ; behind
        EOR e_aux,X
        BPL rb_pos
        EOR #$FF
        ADC #1
rb_pos:
        CMP #8
        BCC rb_blocked
rb_on:
        JMP rb_other
rb_open:
        CLC
        RTS
rb_blocked:
        SEC
        RTS

; A = the screen column under enemy X ($FF if off the screen)
e_column:
        LDA e_x,X
        SEC
        SBC #32
        BCC ec_off
        ASL
        STA t8
        LDA #0
        ROL
        STA t9
        LDA t8
        SEC
        SBC disp_xscroll
        STA t8
        LDA t9
        SBC #0
        BCC ec_off
        LSR
        LDA t8
        ROR
        LSR
        LSR
        RTS
ec_off:
        LDA #$FF
        RTS

; A gunship: comes in, slows to a crawl, fires spreads, smokes once hurt.
mv_cruiser:
        JSR move_x
        LDA e_x,X
        CMP #32+130         ; 60 pixels from the right edge
        BCS mc_on
        LDA #$FF            ; -0.2 pixels a frame
        STA e_vx,X
        LDA #$E6
        STA e_vxf,X
mc_on:
        DEC e_tm,X
        BNE mc_smoke
        LDY fire_rate
        LDA reload80,Y
        STA e_tm,X
        LDA e_x,X
        CMP #187
        BCS mc_smoke
        LDA #$F6            ; three shots, 0.25 radians apart
        STA aim_off
        LDA #8
        JSR aim
        LDX ex
        LDA #0
        STA aim_off
        LDA #8
        JSR aim
        LDX ex
        LDA #10
        STA aim_off
        LDA #8
        JSR aim
        LDX ex
mc_smoke:
        LDA e_hp,X
        CMP e_amp,X
        BCS mc_done
        LDA e_t,X
        AND #7
        BNE mc_done
        JSR rnd
        AND #15
        SEC
        SBC #8
        CLC
        ADC e_x,X
        TAX
        LDY ex
        LDA e_y,Y
        TAY
        LDA #0
        JMP smoke
mc_done:
        RTS

; Comes from behind, after a warning, and fires once it has passed.
mv_rear:
        LDA e_tm,X
        BEQ mre_go
        DEC e_tm,X
        RTS
mre_go:
        JSR move_x
        ; a gentle wave: half a pixel a frame at most
        LDA e_t,X
        ASL
        ASL
        TAY
        LDA sin_tab,Y
        STA t0
        LDA e_yf,X
        CLC
        ADC t0
        STA e_yf,X
        LDA t0
        AND #$80
        BEQ mre_y
        LDA #$FF
mre_y:
        ADC e_y,X
        STA e_y,X
        LDA e_st,X
        BNE mre_done
        LDA e_x,X
        CMP #32+96          ; past 0.6 of the screen
        BCC mre_done
        LDA #1
        STA e_st,X
        LDA #0
        STA aim_off
        LDA #8
        JMP aim
mre_done:
        RTS

; ---------------------------------------------------------------------------
; Enemy sprites
; ---------------------------------------------------------------------------
enemy_sprite:
        LDA e_kind,X
        CMP #K_REAR
        BNE es_shown
        LDA e_tm,X
        BNE es_done         ; still waiting
es_shown:
        LDY e_kind,X
        LDA kind_col-1,Y
        TAY
        LDA col_flesh,Y     ; flesh, armour or metal (col_metal follows)
        STA spr_col
        LDA e_flash,X
        BEQ es_col
        LDA #WHITE
        STA spr_col
es_col:
        LDA #0
        STA spr_flags
        LDY e_kind,X
        CPY #K_ROBOT
        BEQ es_robot
        CPY #K_CRUISER
        BNE es_cruiser_j1309
        JMP es_cruiser
es_cruiser_j1309:
        CPY #K_TURRET
        BEQ es_turret
        ; animated kinds: two pictures
        LDA kind_ptr-1,Y
        STA t3
        LDA kind_anim-1,Y
        BEQ es_still
        AND e_t,X
        BEQ es_still
        INC t3
es_still:
        LDA e_x,X
        LDY e_y,X
        JSR centred_xy
        LDA t3
        JMP add_sprite
es_done:
        RTS
es_turret:
        LDA e_aux,X
        SEC
        SBC #6
        LSR
        LSR
        LSR
        LSR
        LSR                 ; 0-3, of five pictures
        CLC
        ADC #P_TURRET0
        STA t3
        LDA e_aux,X
        CMP #104
        BCC es_still
        LDA #P_TURRET4
        STA t3
        BNE es_still
es_robot:
        LDA #F_HIRES+F_YE
        STA spr_flags
        LDA #LIGHT_GREY
        LDY e_flash,X
        BEQ es_r
        LDA #WHITE
es_r:
        STA spr_col
        ; walking: a picture every 3.3 pixels; firing: standing, aiming up
        LDA e_st,X
        BEQ es_rwalk
        LDA #3
        LDY e_y,X
        CPY p_y
        BCC es_rpose
        LDA #4
        BNE es_rpose
es_rwalk:
        LDA e_wx,X
        LSR
        LSR
        AND #3
        CMP #3
        BNE es_rpose
        LDA #1
es_rpose:
        LDY e_aux,X
        BMI es_rleft
        CLC
        ADC #5
es_rleft:
        CLC
        ADC #P_ROBOTL0
        STA t3
        ; feet on the floor: the picture's bottom 42 lines down
        LDA e_y0,X
        CLC
        ADC #18-42
        PHA
        LDA e_x,X
        LDY #0
        JSR centred_xy
        PLA
        TAY
        LDA t3
        JMP add_sprite
es_cruiser:
        ; three sprites side by side
        LDA e_x,X
        SEC
        SBC #18             ; 36 pixels left of its middle
        STA t4
        LDA #0
        STA t5
es_cr:
        LDA t4
        LDY e_y,X
        JSR centred_xy
        LDA t5
        CLC
        ADC #P_CRUISER0
        JSR add_sprite
        LDX ex
        LDA t4
        CLC
        ADC #12
        STA t4
        INC t5
        LDA t5
        CMP #3
        BNE es_cr
        RTS

; ---------------------------------------------------------------------------
; Shooting at the ship
; ---------------------------------------------------------------------------
; A = the angle (0-255, 0 right, 64 down) from enemy X to the ship's middle;
; t0 = dx in units, t1 = dy in pixels (clipped to bytes), for the range test.
angle_to_ship:
        LDA p_x
        CLC
        ADC #8
        SEC
        SBC e_x,X
        STA atan_dx         ; dx in units: doubled below to pixels
        LDA #0
        SBC #0
        STA atan_dx+1
        ASL atan_dx
        ROL atan_dx+1
        LDA p_y
        CLC
        ADC #7
        SEC
        SBC e_y,X
        STA atan_dy
        LDA #0
        SBC #0
        STA atan_dy+1
        JSR atan2
        PHA
        ; the distance, roughly, for "not point blank"
        LDA atan_dx+1
        ASL
        LDA atan_dx
        ROR                 ; dx/2: units again, clipped
        STA t0
        LDA atan_dy
        STA t1
        PLA
        RTS

; Fires at the ship from enemy X if it is on screen and not point blank, at
; A eighths of the bullet speed, aim_off added to the angle.
aim:
        LDY #BK_ORB
        STY b_kind
aim_kind:
        STA b_mul
        LDA p_alive
        BEQ ai_no
        LDA e_x,X
        CMP #32+3
        BCC ai_no
        CMP #32+157
        BCS ai_no
        JSR angle_to_ship
        CLC
        ADC aim_off
        STA b_ang
        ; not point blank: 40 pixels
        LDA t0
        BPL ai_dx
        EOR #$FF
        ADC #1
ai_dx:
        CMP #20
        BCS ai_far
        LDA t1
        BPL ai_dy
        EOR #$FF
        ADC #1
ai_dy:
        CMP #40
        BCC ai_no
ai_far:
        JSR shoot_from_e
        LDA #SFX_ENEMY
        JSR sfx_play
        LDX ex
        RTS
ai_no:
        RTS

shoot_from_e:
        LDA e_x,X
        STA b_x0
        LDA e_y,X
        STA b_y0
        JMP shoot

; A bullet from (b_x0 units, b_y0) at angle b_ang, b_mul eighths of the
; stage's bullet speed, kind b_kind. Keeps X.
shoot:
        STX sh_x
        LDY bl_n            ; the next one after those there (if room)
        CPY #MAX_BULLETS
        BCC sh_free
        LDX sh_x
        RTS
sh_free:
        INC bl_n
        LDA b_kind
        BNE sh_k
        LDA #BK_ORB
sh_k:
        STA bl_kind,Y
        LDA b_x0
        STA bl_x,Y
        LDA b_y0
        STA bl_y,Y
        LDA #$80
        STA bl_xf,Y
        STA bl_yf,Y
        ; velocity from precomputed 64-angle tables (1.0x, 0.75x, 1.125x):
        ; zero runtime scaling loops and never clobbers caller temporaries (t6/t7)!
        LDA b_ang
        LSR
        LSR
        TAX
        LDA b_mul
        CMP #8
        BNE sh_scaled
        LDA vel_x,X
        STA bl_vxf,Y
        LDA vel_xh,X
        STA bl_vx,Y
        LDA vel_y,X
        STA bl_vyf,Y
        LDA vel_yh,X
        STA bl_vy,Y
        LDX sh_x
        RTS
sh_scaled:
        BCC sh_mul6
        LDA vel9_x,X
        STA bl_vxf,Y
        LDA vel9_xh,X
        STA bl_vx,Y
        LDA vel9_y,X
        STA bl_vyf,Y
        LDA vel9_yh,X
        STA bl_vy,Y
        LDX sh_x
        RTS
sh_mul6:
        LDA vel6_x,X
        STA bl_vxf,Y
        LDA vel6_xh,X
        STA bl_vx,Y
        LDA vel6_y,X
        STA bl_vyf,Y
        LDA vel6_yh,X
        STA bl_vy,Y
        LDX sh_x
        RTS

update_bullets:
        JSR pod_spots
        LDX bl_n
ub_bnext:
        DEX
        BPL ub_move
        RTS
ub_move:
        LDA bl_xf,X
        CLC
        ADC bl_vxf,X
        STA bl_xf,X
        LDA bl_x,X
        ADC bl_vx,X
        STA bl_x,X
        CMP #28
        BCS ub_kill_j1665
        JMP ub_kill
ub_kill_j1665:
        CMP #196
        BCC ub_kill_j1667
        JMP ub_kill
ub_kill_j1667:
        LDA bl_yf,X
        CLC
        ADC bl_vyf,X
        STA bl_yf,X
        LDA bl_y,X
        ADC bl_vy,X
        STA bl_y,X
        CMP #24
        BCC ub_kill
        CMP #208
        BCS ub_kill
        ; the pods soak bullets up
        LDY p_pods
        BEQ ub_terrain
        LDA p_alive
        BEQ ub_terrain
ub_pod:
        DEY
        BMI ub_terrain
        LDA pod_x,Y
        SEC
        SBC bl_x,X
        BCS ub_p1
        EOR #$FF
        ADC #1
ub_p1:
        CMP #3
        BCS ub_pod
        LDA pod_y,Y
        SEC
        SBC bl_y,X
        BCS ub_p2
        EOR #$FF
        ADC #1
ub_p2:
        CMP #6
        BCS ub_pod
        BCC ub_kill
ub_terrain:
        ; (into the terrain: see DRAW_BULLETS)
        JMP ub_bnext
ub_kill:
        JSR bl_remove
        JMP ub_bnext

; Bullet X goes: the last one takes its place (bullets are kept together at
; the start of the tables, BL_N of them). Keeps X.
bl_remove:
        DEC bl_n
        LDY bl_n
        LDA bl_kind,Y
        STA bl_kind,X
        LDA bl_x,Y
        STA bl_x,X
        LDA bl_xf,Y
        STA bl_xf,X
        LDA bl_y,Y
        STA bl_y,X
        LDA bl_yf,Y
        STA bl_yf,X
        LDA bl_vx,Y
        STA bl_vx,X
        LDA bl_vxf,Y
        STA bl_vxf,X
        LDA bl_vy,Y
        STA bl_vy,X
        LDA bl_vyf,Y
        STA bl_vyf,X
        LDA #0
        STA bl_kind,Y
        RTS

clear_bullets:
        LDA #0
        STA bl_n
        LDX #MAX_BULLETS-1
cb_loop:
        STA bl_kind,X
        DEX
        BPL cb_loop
        RTS

; ---------------------------------------------------------------------------
; Hits
; ---------------------------------------------------------------------------
; Enemy X takes A damage.
damage_enemy:
        STA t9
        LDA e_dying,X
        BNE de_done
        LDA #3
        STA e_flash,X
        LDA e_hp,X
        SEC
        SBC t9
        STA e_hp,X
        BEQ de_kill
        BCC de_kill
        LDA #SFX_HIT
        JMP sfx_play
de_kill:
        JMP kill_enemy
de_done:
        RTS

kill_enemy:
        STX ex
        LDY e_kind,X
        BNE ke_go
        RTS
ke_go:
        ; points, shown when worth 300 or more
        LDA e_x,X
        STA t0
        LDA e_y,X
        STA t1
        LDA kind_score0-1,Y
        LDX kind_score1-1,Y
        CPY #K_CRUISER
        BEQ ke_show
        CPY #K_TURRET
        BEQ ke_show
        CPY #K_ROBOT
        BEQ ke_show
        CPY #K_HEAD
        BEQ ke_show
        CPY #K_CARRIER
        BEQ ke_show
        LDY #0
        JSR add_score
        JMP ke_boom
ke_show:
        LDY #0
        JSR add_score_pop
ke_boom:
        LDX ex
        LDY e_kind,X
        LDA kind_big-1,Y
        BEQ ke_small
        LDA #SFX_BOOM
        JSR sfx_play
        LDX ex
        LDA #2
        BNE ke_ex
ke_small:
        LDA #SFX_POP
        JSR sfx_play
        LDX ex
        LDA #0
ke_ex:
        PHA
        LDA e_y,X
        TAY
        LDA e_x,X
        TAX
        PLA
        JSR explode
        LDX ex
        ; what else happens, by kind
        LDA e_kind,X
        CMP #K_SPORE
        BNE ke_nospore
        JSR burst
        LDX ex
ke_nospore:
        LDA e_kind,X
        CMP #K_HEAD
        BNE ke_nohead
        ; its body dies a link at a time
        LDY #MAX_ENEMIES-1
ke_links:
        LDA e_kind,Y
        CMP #K_SEGMENT
        BNE ke_l
        LDA e_aux,Y
        BMI ke_l            ; an earlier snake's
        ASL
        ASL
        ADC e_aux,Y
        ADC #6
        STA e_dying,Y
ke_l:
        DEY
        BPL ke_links
        LDA #0
        STA snake_on
ke_nohead:
        LDA e_kind,X
        CMP #K_ROBOT
        BNE ke_norobot
        JSR wreck
        LDX ex
ke_norobot:
        LDA e_kind,X
        CMP #K_CARRIER
        BEQ ke_drop
        CMP #K_CRUISER
        BNE ke_nodrop
ke_drop:
        LDY e_y,X
        LDA e_x,X
        TAX
        JSR drop_pickup
        LDX ex
ke_nodrop:
        ; the whole group: a power-up or 1000
        LDY e_grp,X
        BMI ke_done
        LDA grp_killed,Y
        CLC
        ADC #1
        STA grp_killed,Y
        CMP grp_size,Y
        BNE ke_done
        LDA #0
        STA grp_size,Y
        JSR rnd
        BMI ke_bonus
        LDY e_y,X
        LDA e_x,X
        TAX
        JSR drop_pickup
        LDX ex
        JMP ke_done
ke_bonus:
        LDA e_x,X
        STA t0
        LDA e_y,X
        SEC
        SBC #8
        STA t1
        LDA #0
        LDX #$10
        LDY #0
        JSR add_score_pop
        LDX ex
ke_done:
        LDA #0
        STA e_kind,X
        RTS

; A spore bursts into a ring of bullets.
burst:
        LDA stage_index
        CMP #4
        BCC bu_n
        LDA #4
bu_n:
        CLC
        ADC #6
        STA t6              ; 6-10 bullets
        LDA e_x,X
        STA b_x0
        LDA e_y,X
        STA b_y0
        LDA e_t,X
        ASL
        ASL
        STA b_ang           ; turned by its age
        LDA #BK_ORB
        STA b_kind
        LDA #6              ; 0.7 of the bullet speed
        STA b_mul
        LDY t6
        LDA ring_step,Y
        STA t8
bu_one:
        JSR shoot
        LDA b_ang
        CLC
        ADC t8
        STA b_ang
        DEC t6
        BNE bu_one
        RTS

; A robot comes apart: a second blast, and its skull thrown clear.
wreck:
        LDY #MAX_SKULLS-1
wk_find:
        LDA sk_t,Y
        BEQ wk_free
        DEY
        BPL wk_find
        RTS
wk_free:
        LDA #170
        STA sk_t,Y
        LDA e_x,X
        STA sk_x,Y
        LDA e_y,X
        SEC
        SBC #11
        STA sk_y,Y
        LDA #0
        STA sk_xf,Y
        STA sk_yf,Y
        STA sk_still,Y
        LDA #$FD            ; up at 2.2 pixels a frame
        STA sk_vy,Y
        LDA #$CD
        STA sk_vyf,Y
        LDA e_aux,X         ; thrown back, away from the way it faced:
        ASL                 ; +0.5 or -0.5 units a frame
        LDA #0
        BCS wk_vx
        LDA #$FF
wk_vx:
        STA sk_vx,Y
        LDA #$80
        STA sk_vxf,Y
        RTS

kill_all_enemies:
        LDX #MAX_ENEMIES-1
ka_loop:
        LDA e_kind,X
        BEQ ka_next
        STX ex
        LDA e_y,X
        TAY
        LDA e_x,X
        TAX
        LDA #0
        JSR explode
        LDX ex
        LDA #0
        STA e_kind,X
ka_next:
        DEX
        BPL ka_loop
        LDA #0
        STA snake_on
        JMP clear_bullets

clear_objects:
        LDA #0
        STA e_top
        STA s_top
        LDX #MAX_ENEMIES-1
co_e:
        STA e_kind,X
        DEX
        BPL co_e
        LDX #MAX_SHOTS-1
co_s:
        STA s_kind,X
        DEX
        BPL co_s
        LDX #MAX_PICKUPS-1
co_k:
        STA k_type,X
        DEX
        BPL co_k
        LDX #MAX_BOOMS-1
co_x:
        STA x_t,X
        DEX
        BPL co_x
        LDX #MAX_POPUPS-1
co_u:
        STA u_t,X
        DEX
        BPL co_u
        LDX #MAX_SKULLS-1
co_sk:
        STA sk_t,X
        DEX
        BPL co_sk
        LDX #MAX_GROUPS-1
co_g:
        STA grp_size,X
        DEX
        BPL co_g
        STA bm_on
        STA bm_on+1
        STA snake_on
        STA warn_t
        STA boss_phase
        STA boss_step_dx
        STA boss_step_dy
        STA obj_n
        STA card_n
        STA card_on
        JMP clear_bullets

; ---------------------------------------------------------------------------
; Everything that can hit everything else
; ---------------------------------------------------------------------------
collide:
        LDA boss_phase      ; the boss's eye, for BOSS_SHOT
        BEQ cl_go
        JSR boss_core
        LDA b_x0
        STA eye_x
        LDA b_y0
        STA eye_y
cl_go:
        ; fast skip: if no shots, or neither enemies nor boss exist, skip shot loop
        LDA s_top
        BEQ cl_skip_shots
        LDA act_n
        ORA boss_phase
        BNE cl_has_shots
cl_skip_shots:
        JMP cl_shots_done
cl_has_shots:
        ; shots against enemies: those in the list UPDATE_ENEMIES made
        LDX s_top
cl_to_snext:
        JMP cl_snext
cl_to_boss:
        JMP cl_boss
cl_shot:
        LDA s_kind,X
        BEQ cl_to_snext
        STX cl_s
        LDA act_n
        BEQ cl_to_boss
        LDA s_x,X           ; outside the box they are all in: none hit
        CMP box_x
        BCC cl_to_boss
        BEQ cl_to_boss
        CMP box_x1
        BCS cl_to_boss
        STA t7
        LDA s_y,X
        CMP box_y0
        BCC cl_boss
        BEQ cl_boss
        CMP box_y1
        BCS cl_boss
        STA t6
        ; check horizontal distance FIRST (rejects ~90% of pairs immediately in a horizontal shooter!)
        LDY act_n
cl_en:
        DEY
        BMI cl_boss
        LDA t7
        SEC
        SBC act_x,Y
        BCS cl_dx
        EOR #$FF
        ADC #1
cl_dx:
        CMP act_hw,Y        ; (half width + 3) in units
        BCS cl_en
        LDA t6
        SEC
        SBC act_y,Y
        BCS cl_dy
        EOR #$FF
        ADC #1
cl_dy:
        CMP act_hh,Y        ; half height + 2 (0: can't be hit)
        BCS cl_en
        ; a hit, if this frame's other shots have left it there
        LDA act_list,Y
        TAX
        LDA e_kind,X
        BEQ cl_gone
        LDA e_dying,X
        BNE cl_gone
        LDY cl_s
        LDA #0
        STA s_kind,Y
        LDA #1
        JSR damage_enemy
        LDX cl_s
        JMP cl_snext
cl_gone:
        LDA #0
        STA act_hh,Y
        LDX cl_s
        JMP cl_en
cl_boss:
        LDA boss_phase
        BEQ cl_snext
        JSR boss_shot
        LDX cl_s
cl_snext:
        DEX
        BMI cl_shots_done
        JMP cl_shot
cl_shots_done:
        ; beams against enemies, once each
        LDX #1
cl_beam:
        LDA bm_on,X
        BNE cl_b1
        JMP cl_bnext
cl_b1:
        STX cl_s
        LDA bm_len,X
        LSR
        STA cl_tail
        LDA bm_x,X
        SEC
        SBC cl_tail
        STA cl_tail         ; its tail, in units
        LDA bm_h,X
        LSR
        ADC #2
        STA cl_half         ; half its height, plus 2
        LDY act_n
cl_ben:
        DEY
        BMI cl_bboss
        LDA act_hh,Y        ; dying or not there yet: missed
        BEQ cl_ben
        ; x: the enemy's span against [tail, head]
        LDA act_x,Y
        CLC
        ADC act_hw,Y
        CMP cl_tail
        BCC cl_ben
        LDA act_x,Y
        SEC
        SBC act_hw,Y
        CMP bm_x,X
        BCS cl_ben
        LDA act_y,Y
        SEC
        SBC bm_y,X
        BCS cl_by
        EOR #$FF
        ADC #1
cl_by:
        STA t3
        LDA act_hh,Y
        CLC
        ADC cl_half
        CMP t3
        BCC cl_ben
        BEQ cl_ben
        STY cl_k
        LDA act_list,Y
        TAY
        LDA e_kind,Y
        BEQ cl_bskip
        LDA e_beam,Y
        AND sprite_bit,X
        BNE cl_bskip
        LDA e_beam,Y
        ORA sprite_bit,X
        STA e_beam,Y
        LDA bm_dmg,X
        PHA
        TYA
        TAX
        PLA
        JSR damage_enemy
        LDX cl_s
cl_bskip:
        LDY cl_k
        JMP cl_ben
cl_bboss:
        LDA boss_phase
        BEQ cl_bnext
        JSR boss_beam_hit
        LDX cl_s
cl_bnext:
        DEX
        BMI cl_ship
        JMP cl_beam
cl_ship:
        LDA p_alive
        BEQ cl_out
        LDA p_invuln
        BNE cl_out
        LDA state
        CMP #ST_CLEAR
        BNE cl_rams
cl_out:
        RTS
cl_rams:
        ; rammed (the dying too, but not those still to come)
        LDA p_x
        CLC
        ADC #8
        STA t7
        LDA p_y
        CLC
        ADC #7
        STA t6
        LDY act_n
cl_ram:
        DEY
        BMI cl_shots
        LDA act_rh,Y
        BEQ cl_ram
        LDA t7
        SEC
        SBC act_x,Y
        BCS cl_rx
        EOR #$FF
        ADC #1
cl_rx:
        STA t0
        LDA act_hw,Y
        CLC
        ADC #3              ; + 10 pixels - 3 already in
        CMP t0
        BCC cl_ram
        BEQ cl_ram
        LDA t6
        SEC
        SBC act_y,Y
        BCS cl_ry
        EOR #$FF
        ADC #1
cl_ry:
        STA t0
        LDA act_rh,Y
        CLC
        ADC #1
        CMP t0
        BCC cl_ram
        BEQ cl_ram
        LDA act_list,Y
        TAX
        LDA e_kind,X
        BEQ cl_ram
        JMP kill_player
cl_shots:
        ; shot (t7/t6: the ship's middle, from the rams above)
        LDX bl_n
        JMP cl_bunext
cl_bul:
        LDA t7
        SEC
        SBC bl_x,X
        BCS cl_bx
        EOR #$FF
        ADC #1
cl_bx:
        CMP #3
        BCS cl_bunext
        LDA t6
        SEC
        SBC bl_y,X
        BCS cl_bby
        EOR #$FF
        ADC #1
cl_bby:
        CMP #4
        BCS cl_bunext
        JMP kill_player
cl_bunext:
        DEX
        BPL cl_bul
cl_done:
        RTS

; ---------------------------------------------------------------------------
; Explosions, smoke, skulls and popups
; ---------------------------------------------------------------------------
; A = size (0 small, 2 big), X = x units, Y = y.
explode:
        STA t9
        STX t8
        LDX #MAX_BOOMS-1
ex_find:
        LDA x_t,X
        BEQ ex_free
        DEX
        BPL ex_find
        RTS
ex_free:
        LDA #20
        STA x_t,X
        LDA t8
        STA x_x,X
        TYA
        STA x_y,X
        LDA t9
        STA x_size,X
        LDA #YELLOW
        STA x_col,X
        RTS

; Smoke: the end of an explosion, in grey.
smoke:
        STX t8
        LDX #MAX_BOOMS-1
sm_find:
        LDA x_t,X
        BEQ sm_free
        DEX
        BPL sm_find
        RTS
sm_free:
        LDA #8
        STA x_t,X
        LDA t8
        STA x_x,X
        TYA
        STA x_y,X
        LDA #0
        STA x_size,X
        LDA #GREY
        STA x_col,X
        RTS

update_effects:
        LDX #MAX_BOOMS-1
uf_boom:
        LDA x_t,X
        BEQ uf_bnext
        DEC x_t,X
        BEQ uf_bnext
        STX t7
        LDA x_col,X
        STA spr_col
        LDA x_t,X
        LSR
        LSR                 ; 4 frames a picture, backwards
        EOR #$FF
        CLC
        ADC #P_BOOM4+1
        CMP #P_BOOM0
        BCS uf_p
        LDA #P_BOOM0
uf_p:
        STA t3
        LDA x_size,X
        BEQ uf_small
        LDA #F_XE+F_YE
        STA spr_flags
        LDA x_x,X
        SEC
        SBC #6
        LDY x_y,X
        JSR centred_xy
        TYA
        SEC
        SBC #10
        TAY
        LDA t3
        JSR add_sprite
        JMP uf_b
uf_small:
        LDA #0
        STA spr_flags
        LDA x_x,X
        LDY x_y,X
        JSR centred_xy
        LDA t3
        JSR add_sprite
uf_b:
        LDX t7
uf_bnext:
        DEX
        BPL uf_boom
        ; skulls: fall, bounce off the floor with a tink, lie still
        LDX #MAX_SKULLS-1
uf_skull:
        LDA sk_t,X
        BNE uf_sk
        JMP uf_sknext
uf_sk:
        DEC sk_t,X
        STX t7
        ; moving with the world
        LDA scrolling
        BEQ uf_skw
        LDA scroll_sub
        BNE uf_skw
        LDA sk_xf,X
        SEC
        SBC #$80
        STA sk_xf,X
        BCS uf_skw
        DEC sk_x,X
uf_skw:
        LDA sk_still,X
        BEQ uf_skdraw_j2369
        JMP uf_skdraw
uf_skdraw_j2369:
        LDA sk_xf,X
        CLC
        ADC sk_vxf,X
        STA sk_xf,X
        LDA sk_x,X
        ADC sk_vx,X
        STA sk_x,X
        CMP #240            ; off either side: gone, before x wraps round
        BCC uf_skin
        LDA #0
        STA sk_t,X
uf_skin:
        LDA sk_vyf,X        ; gravity 0.15
        CLC
        ADC #$26
        STA sk_vyf,X
        BCC uf_g
        INC sk_vy,X
uf_g:
        LDA sk_yf,X
        CLC
        ADC sk_vyf,X
        STA sk_yf,X
        LDA sk_y,X
        ADC sk_vy,X
        STA sk_y,X
        ; the floor under it (keep bit 8 for pixel X >= 256, columns 32-39)
        LDA sk_x,X
        SEC
        SBC #32
        BCC uf_skdraw
        ASL
        STA t8
        LDA #0
        ROL                 ; bit 8 of pixel X
        STA t9
        LDA t8
        SEC
        SBC disp_xscroll
        STA t8
        LDA t9
        SBC #0
        BCC uf_skdraw
        LSR
        LDA t8
        ROR
        LSR
        LSR
        CMP #40
        BCS uf_skdraw
        TAY
        LDA col_floor,Y
        SEC
        SBC #4
        CMP sk_y,X
        BCS uf_skdraw
        ; landed: bounce straight up, 0.75 pixels a frame
        STA sk_y,X
        LDA sk_vy,X
        BMI uf_skdraw
        CMP #1
        BCS uf_bounce
        LDA sk_vyf,X
        CMP #$C0
        BCS uf_bounce
        LDA #1
        STA sk_still,X
        BNE uf_skdraw
uf_bounce:
        LDA #$FF
        STA sk_vy,X
        LDA #$40
        STA sk_vyf,X
        LDA #0
        STA sk_vx,X
        STA sk_vxf,X
        LDA #SFX_TINK
        JSR sfx_play
        LDX t7
uf_skdraw:
        LDA sk_t,X
        CMP #24
        BCS uf_skshow
        AND #2
        BEQ uf_sknext0
uf_skshow:
        LDA #LIGHT_GREY
        STA spr_col
        LDA #F_HIRES
        STA spr_flags
        LDA sk_x,X
        LDY sk_y,X
        JSR centred_xy
        LDA #P_SKULL
        JSR add_sprite
uf_sknext0:
        LDX t7
uf_sknext:
        DEX
        BMI uf_pops
        JMP uf_skull
uf_pops:
        ; popups rise and blink out
        LDX #MAX_POPUPS-1
uf_pop:
        LDA u_t,X
        BEQ uf_pnext
        DEC u_t,X
        LDA u_t,X
        AND #15
        BNE uf_pnext
        LDA u_row,X
        BEQ uf_pnext        ; stay at row 0 instead of underflowing to 255
        DEC u_row,X         ; up a row now and then
uf_pnext:
        DEX
        BPL uf_pop
        RTS

; A popup of text A/X (low/high) at (t0 units, t1 pixels+32).
popup_text:
        STA t2
        STX t3
        LDX #MAX_POPUPS-1
pt_find:
        LDA u_t,X
        BEQ pt_free
        DEX
        BPL pt_find
        LDX #0
pt_free:
        LDA #50
        STA u_t,X
        LDA t2
        STA u_lo,X
        LDA t3
        STA u_hi,X
        ; its row and column (centred)
        LDA t1
        SEC
        SBC #32+3
        BCS pt_r
        LDA #0
pt_r:
        LSR
        LSR
        LSR
        CMP #20
        BCC pt_r2
        LDA #20
pt_r2:
        STA u_row,X
        LDA t0
        SEC
        SBC #32
        BCS pt_c
        LDA #0
pt_c:
        LSR
        LSR                 ; units of 2 pixels to columns
        STA u_col,X
        RTS

; A popup of the points in t2-t4 (BCD), at (t0, t1).
popup_score:
        ; the digits, without leading zeros, into the popup's own buffer
        LDX #MAX_POPUPS-1
ps2_find:
        LDA u_t,X
        BEQ ps2_free
        DEX
        BPL ps2_find
        LDX #0
ps2_free:
        STX t5
        TXA
        ASL
        ASL
        ASL
        TAY                 ; 8 bytes of text each
        LDA #0
        STA t6              ; a digit has been written
        LDA t4
        JSR ps2_byte
        LDA t3
        JSR ps2_byte
        LDA t2
        JSR ps2_byte
        LDA #0
        STA pop_text,Y
        LDX t5
        TXA
        ASL
        ASL
        ASL
        CLC
        ADC #<pop_text
        STA t2
        LDA #>pop_text
        ADC #0
        TAX
        LDA t2
        JMP popup_text
ps2_byte:
        PHA
        LSR
        LSR
        LSR
        LSR
        JSR ps2_digit
        PLA
        AND #$0F
ps2_digit:
        BNE ps2_put
        LDX t6
        BEQ ps2_skip
ps2_put:
        ORA #'0'
        STA pop_text,Y
        INY
        LDA #1
        STA t6
ps2_skip:
        RTS
mod_9:
; == Character-mapped shots and bullets ==
; Shots, bullets and popups are characters, put into the shown screen after
; the last frame's have been taken out (see PUT_CELL). The card (the text of
; GET READY, WARNING and so on) is drawn the same way, under them, but only
; when it changes; its blinking line blinks by changing its colour.
draw_objects:
        LDA erase_req
        BEQ do_go
        LDA #0
        STA erase_req
        JSR erase_card
        JSR erase_boss
do_go:
        LDA card_on
        BNE do_frame
        LDA #1
        STA card_on
        LDA #$FF
        STA blink_from
        STA bar_obj
        LDX state
        LDA card_lo,X
        STA t0
        LDA card_hi,X
        STA t1
        JSR do_card
        LDA obj_n
        STA card_n
        LDA #$FF
        STA bar_last        ; its bar, if it has one, wants drawing
do_frame:
        JSR card_blink
        JSR bar_update
        JSR draw_stars
        JSR draw_shots
        JSR draw_bullets
        JSR draw_popups
        JMP draw_warnings
do_card:
        JMP (t0)

; Takes the card out if it must be drawn again: it has changed, or the
; screens are being copied or swapped under it.
erase_card_maybe:
        LDA card_on
        BEQ ec_done
        LDA card_dirty
        BNE ec_erase
        LDA copy_row
        CMP #22
        BCC ec_erase
        LDA flip_now
        BEQ ec_done
ec_erase:
        JMP erase_card
ec_done:
        RTS

; With the frame's objects gone, the card's come out too.
erase_card:
        LDA #0
        STA card_n
        STA card_on
        STA card_dirty
        JMP erase_objects

; A blinking line: what the card draws between BLINK_START (A = which bit of
; the frame count shows it) and BLINK_END.
blink_start:
        STA blink_mask
        LDA obj_n
        STA blink_from
        LDA obj_colour
        STA blink_col
        RTS
blink_end:
        LDA obj_n
        STA blink_to
        RTS

card_blink:
        LDX blink_from
        CPX #$FF
        BEQ cbl_done
        LDA frame
        AND blink_mask
        BEQ cbl_off
        LDA blink_col
        BNE cbl_set
cbl_off:
        LDA top_d021        ; the sky's colour: out of sight
cbl_set:
        STA t0
cbl_loop:
        CPX blink_to
        BCS cbl_done
        LDA obj_lo,X
        STA cptr
        LDA obj_hi,X
        SEC
        SBC front
        ORA #>COLORS
        STA cptr+1
        LDY #0
        LDA t0
        STA (cptr),Y
        INX
        BNE cbl_loop
cbl_done:
        RTS

card_lo:
        BYTE <card_title,<card_ready,<no_card,<card_warning,<card_boss
        BYTE <card_clear,<card_over,<card_initials,<card_scores
card_hi:
        BYTE >card_title,>card_ready,>no_card,>card_warning,>card_boss
        BYTE >card_clear,>card_over,>card_initials,>card_scores

no_card:
        RTS

draw_stars:
        LDX obj_n
        CPX #MAX_OBJ-MAX_STARS+1
        BCC dst_ok
        RTS                 ; avoid per-star MAX_OBJ check in the hot loop
dst_ok:
        LDA disp_xscroll
        CMP star_last_xs
        BEQ dst_cached      ; 50% of play frames & 100% of boss/ready frames reuse cached cols!
        STA star_last_xs
        LDA #7
        SEC
        SBC disp_xscroll
        STA t0              ; cancel the foreground's hardware fine scroll
        LDY #MAX_STARS-1
dst_recalc:
        LDA star_x,Y
        CLC
        ADC t0
        STA t1
        LDA star_xh,Y
        ADC #0
        BNE dst_rhi_chk
        LDA t1
        LSR
        LSR
        LSR
        BPL dst_rstore
dst_rhi_chk:
        CMP #2
        BCS dst_roff
        LDA t1
        CMP #64
        BCS dst_roff
        LSR
        LSR
        LSR
        ORA #32
dst_rstore:
        STA star_col_c,Y
        LDA t1
        AND #7
        ORA star_base,Y
        STA star_ch_c,Y
        DEY
        BPL dst_recalc
        BMI dst_cached
dst_roff:
        LDA #$FF
        STA star_col_c,Y
        DEY
        BPL dst_recalc
dst_cached:
        LDA #MAX_STARS-1
        STA t7
dst_loop:
        LDY t7
        LDA star_col_c,Y
        BMI dst_next
        STA t2
        LDA star_rlo,Y
        STA ptr
        STA cptr
dst_rhi:
        LDA star_rhi_a,Y    ; patched by FRONT_TABLES between star_rhi_a / star_rhi_b
        STA ptr+1
        LDA star_chi,Y
        STA cptr+1
        LDA star_ch_c,Y
        STA pc_char
        LDY t2
        ; stars only draw over pure open sky ($20): terrain, props, cards & cables occlude them
        LDA (ptr),Y
        CMP #C_SKY
        BNE dst_next
        STA obj_ch,X        ; A already holds C_SKY!
        LDA (cptr),Y
        STA obj_co,X
        TYA
        CLC
        ADC ptr
        STA obj_lo,X
        LDA ptr+1
        ADC #0
        STA obj_hi,X
        LDA pc_char
        STA (ptr),Y
        LDA #BLUE           ; dim single-pixel stars, never the bullets' white/cyan
        STA (cptr),Y
        INX
dst_next:
        DEC t7
        BPL dst_loop
        STX obj_n
dst_exit:
        RTS

draw_shots:
        LDX s_top
        JMP ds_next
ds_loop:
        LDA s_kind,X
        BNE ds_one
ds_next:
        DEX
        BPL ds_loop
        RTS
ds_one:
        LDY #WHITE
        CMP #2
        BNE ds_c
        LDY #CYAN
ds_c:
        STY obj_colour
        ; row & sub-row shot picture via y_row table (no SBC/LSR/LSR/LSR)
        LDY s_y,X
        LDA y_row,Y
        BMI ds_next
        STY t8
        TAY
        LDA scr_lo,Y
        STA ptr
        STA cptr
        LDA frow_hi,Y
        STA ptr+1
        LDA crow_hi,Y
        STA cptr+1
        ; column via x_div4 table
        LDA s_x,X
        SEC
        SBC xs_base
        BCC ds_next
        CMP #160
        BCS ds_next
        TAY
        LDA x_div4,Y
        TAY
        LDA t8
        LSR
        AND #3
        ORA #C_SHOT0
        STA pc_char
        STX t7
        ; inline PUT_HERE: reuses the character already read in A/X (no 2nd read!)
        LDA (ptr),Y
        TAX
        LDA air,X
        BEQ ds_solid
ds_put:
        TXA
        LDX obj_n
        CPX #MAX_OBJ
        BCS ds_restore
        STA obj_ch,X
        LDA (cptr),Y
        STA obj_co,X
        TYA
        CLC
        ADC ptr
        STA obj_lo,X
        LDA ptr+1
        ADC #0
        STA obj_hi,X
        INC obj_n
        LDA pc_char
        STA (ptr),Y
        LDA obj_colour
        STA (cptr),Y
ds_restore:
        LDX t7
        JMP ds_next
ds_solid:
        ; backdrop text (dim blue boss asm, cyan/yellow stage intro) lets shots draw over it
        LDA (cptr),Y
        AND #$0F
        CMP #BLUE
        BEQ ds_put
        CMP #CYAN
        BEQ ds_put
        CMP #YELLOW
        BEQ ds_put
        ; something there (X = character code): into the terrain, if solid at shot's row
        TXA
        TAY
        LDX t7
        LDA s_y,X
        AND #7              ; (32 is a multiple of 8)
        STA t9
        CMP solid_lo,Y
        BCC ds_next_j
        LDA solid_hi,Y
        CMP t9
        BCC ds_next_j
        CPY #C_BOSS_FIRST   ; off the boss's armour, unless lined up with its surface eye
        BCC ds_kill
        LDA boss_phase
        CMP #BP_FIGHT
        BNE ds_kill_boss
        LDA eye_x
        CLC
        ADC #4
        CMP s_x,X
        BCC ds_kill_boss
        LDA s_y,X
        SEC
        SBC eye_y
        BCS ds_dy
        EOR #$FF
        ADC #1
ds_dy:
        CMP #9
        BCC ds_next_j
ds_kill_boss:
        LDA #0
        STA s_kind,X
        LDA boss_phase
        BEQ ds_next_j
        JSR boss_glance
        JMP ds_next
ds_kill:
        LDA #0
        STA s_kind,X
ds_next_j:
        JMP ds_next

draw_bullets:
        ; this frame's colours: red orbs, cyan plasma, flickering white
        LDA frame
        AND #4
        BEQ db_c0
        LDA #WHITE
        STA db_c1
        STA db_c2
        BNE db_go
db_c0:
        LDA #RED
        STA db_c1
        LDA #CYAN
        STA db_c2
db_go:
        LDX bl_n
db_next:
        DEX
        BPL db_one
        RTS
db_one:
        ; row via y_row table, sub-row step via y_c5[y & 7]
        LDY bl_y,X
        LDA y_row,Y
        BMI db_next
        PHA
        TYA
        AND #7
        TAY
        LDA y_c5,Y
        STA t8
        PLA
        TAY
        LDA scr_lo,Y
        STA ptr
        STA cptr
        LDA frow_hi,Y
        STA ptr+1
        LDA crow_hi,Y
        STA cptr+1
        ; column via x_div4 table, and step across
        LDA bl_x,X
        SEC
        SBC xs_base
        BCC db_next
        CMP #160
        BCS db_next
        TAY
        AND #3
        STA t5
        LDA x_div4,Y
        TAY
        STX t7
        LDA bl_kind,X
        CMP #BK_PLASMA
        BCC db_orb
        BNE db_letter
        LDA db_c2
        BNE db_col
db_orb:
        LDA db_c1
db_col:
        STA obj_colour
        ; the orb's picture: 5 a step down, then the step across
        LDA t5
        CMP #3
        BEQ db_split
        ADC t8              ; (carry is clear)
        ADC #C_BULLET0
        JSR put_here
        JMP db_hit
db_letter:
        ; a letter: the C64's bullets
        LDA db_c1
        STA obj_colour
        LDA bl_kind,X
        AND #$7F
        JSR put_here
        JMP db_hit
db_split:
        ; across two cells (fall through to db_hit so the right cell checks terrain too)
        LDA t8
        CLC
        ADC #C_BULLET0+3
        JSR put_here
        BCS db_hit
        INY
        CPY #40
        BCS db_n
        LDA t8
        CLC
        ADC #C_BULLET0+4
        JSR put_here
db_hit:
        BCC db_n
        ; something there: into the terrain, if solid at the bullet's row
        TAY
        LDX t7
        LDA bl_y,X
        AND #7
        STA t9
        CMP solid_lo,Y
        BCC db_n
        LDA solid_hi,Y
        CMP t9
        BCC db_n
        CPY #C_BOSS_FIRST   ; the boss's body lets them through
        BCC db_kill
        LDA boss_phase
        BNE db_n
db_kill:
        JSR bl_remove
db_n:
        LDX t7
        JMP db_next

; Character A at column Y of the row at ptr (the shown screen; its colours at
; cptr), in obj_colour, if that is open sky; what was there is kept for
; ERASE_OBJECTS. Carry set if not, with A = the character there. Keeps Y.
put_here:
        STA pc_char
        LDA (ptr),Y
        TAX
        LDA air,X
        BNE ph_put
        ; backdrop text (dim blue boss asm, cyan/yellow stage intro) lets bullets draw over it
        LDA (cptr),Y
        AND #$0F
        CMP #BLUE
        BEQ ph_put
        CMP #CYAN
        BEQ ph_put
        CMP #YELLOW
        BEQ ph_put
        BNE ph_no
ph_put:
        TXA
        LDX obj_n
        CPX #MAX_OBJ
        BCS ph_full
        STA obj_ch,X
        LDA (cptr),Y
        STA obj_co,X
        TYA
        CLC
        ADC ptr
        STA obj_lo,X
        LDA ptr+1
        ADC #0
        STA obj_hi,X
        INC obj_n
        LDA pc_char
        STA (ptr),Y
        LDA obj_colour
        STA (cptr),Y
ph_full:
        CLC
        RTS
ph_no:
        TXA
        SEC
        RTS

draw_popups:
        LDA #0
        STA obj_air
        LDX #MAX_POPUPS-1
dp_loop:
        LDA u_t,X
        BEQ dp_next
        CMP #20
        BCS dp_show
        AND #2
        BEQ dp_next         ; blinking out
dp_show:
        STX t7
        LDA u_t,X
        AND #4
        BEQ dp_white
        LDA #YELLOW
        BNE dp_c
dp_white:
        LDA #WHITE
dp_c:
        STA obj_colour
        LDA u_lo,X
        STA src
        LDA u_hi,X
        STA src+1
        JSR strlen
        LSR
        STA t0
        LDX t7
        LDA u_col,X
        SEC
        SBC t0
        BCS dp_col
        LDA #0
dp_col:
        TAY
        LDA u_row,X
        TAX
        JSR print_here
        LDX t7
dp_next:
        DEX
        BPL dp_loop
        RTS

; "<!": the warning of enemies coming from behind
draw_warnings:
        LDA warn_t
        CMP #10
        BCC dw_done
        LDA frame
        AND #15
        CMP #10
        BCS dw_done
        LDA #0
        STA obj_air
        LDA #RED
        STA obj_colour
        LDA warn_y
        SEC
        SBC #32+3
        LSR
        LSR
        LSR
        TAX
        LDY #1
        LDA #<txt_warn
        STA src
        LDA #>txt_warn
        STA src+1
        JMP print_here
dw_done:
        RTS

; ---------------------------------------------------------------------------
; Printing into the shown screen
; ---------------------------------------------------------------------------
; Text at src (PETSCII, zero at the end) at row X, column Y.
print_here:
        STX pr_row
        STY pr_col
        LDA #0
        STA pr_i
ph_loop:
        LDY pr_i
        LDA (src),Y
        BEQ ph_done
        AND #$3F
        LDX pr_row
        LDY pr_col
        JSR put_cell
        INC pr_col
        INC pr_i
        BNE ph_loop
ph_done:
        RTS

; Text A/X (low/high) centred on row Y, in colour obj_colour.
print_centre:
        STA src
        STX src+1
        STY pr_row
        JSR strlen
        STA t0
        LDA #40
        SEC
        SBC t0
        LSR
        TAY
        LDX pr_row
        LDA #0
        STA obj_air
        JMP print_here

; A = the length of the text at src
strlen:
        LDY #0
sl_loop:
        LDA (src),Y
        BEQ sl_done
        INY
        BNE sl_loop
sl_done:
        TYA
        RTS

; Big text A/X centred with its top on row Y: each letter 3x4 cells of
; quarter blocks, from the 5x7 font (made into cells by INIT_BIG).
print_big:
        STA src
        STX src+1
        STY big_row
        JSR strlen
        STA t0
        ASL
        ADC t0              ; 3 columns a letter
        STA t0
        LDA #40
        SEC
        SBC t0
        LSR
        STA big_col
        LDA #0
        STA obj_air
        STA big_i
pb_letter:
        LDY big_i
        LDA (src),Y
        BNE pb_go
        RTS
pb_go:
        AND #$3F
        STA big_glyph
        LDX #0
pb_cell:
        STX big_cx          ; cell 0-11: across 3, down 4
        LDA qb_lo,X
        STA bfp
        LDA qb_hi,X
        STA bfp+1
        LDY big_glyph
        LDA (bfp),Y
        BEQ pb_skip
        PHA
        LDA qb_down,X
        CLC
        ADC big_row
        TAY
        LDA qb_across,X
        CLC
        ADC big_col
        STA t4
        TYA
        TAX
        LDY t4
        PLA
        JSR put_cell
pb_skip:
        LDX big_cx
        INX
        CPX #12
        BNE pb_cell
        LDA big_col
        CLC
        ADC #3
        STA big_col
        INC big_i
        JMP pb_letter

; At the start: every letter of the font as 3x4 quarter-block cells, into
; twelve tables (QB_LO/QB_HI), one for each cell, by screen code.
init_big:
        LDA #63
        STA big_glyph
ib_glyph:
        LDX #11
ib_cell:
        STX big_cx
        LDA qb_lo,X
        STA ptr2
        LDA qb_hi,X
        STA ptr2+1
        LDA #0
        STA t3
        LDA qb_down,X
        ASL
        STA t1
        LDA qb_across,X
        ASL
        TAY
        LDX t1
        JSR big_pixel
        ROR t3
        INY
        JSR big_pixel
        ROR t3
        INX
        DEY
        JSR big_pixel
        ROR t3
        INY
        JSR big_pixel
        ROR t3
        LDA t3
        LSR
        LSR
        LSR
        LSR
        BEQ ib_none
        ORA #C_QUARTER
ib_none:
        LDY big_glyph
        STA (ptr2),Y
        LDX big_cx
        DEX
        BPL ib_cell
        DEC big_glyph
        BPL ib_glyph
        RTS

; Carry = pixel (Y across, X down) of the 5x7 letter big_glyph (a screen
; code). Keeps X and Y.
big_pixel:
        CPX #7
        BCS bp_off
        CPY #5
        BCS bp_off
        STY t5
        LDA big_rows_lo,X
        STA bfp
        LDA big_rows_hi,X
        STA bfp+1
        LDY big_glyph
        LDA (bfp),Y
        LDY t5
        BEQ bp_bit
bp_shift:
        ASL
        DEY
        BNE bp_shift
bp_bit:
        LDY t5
        ASL                 ; bit 4 is the left: into the carry
        ASL
        ASL
        ASL
        RTS
bp_off:
        CLC
        RTS

; ---------------------------------------------------------------------------
; The cards
; ---------------------------------------------------------------------------
card_title:
        ; RAT72 in big bevelled blocks: a block for each pixel of the font
        LDA #MULTI+YELLOW
        STA obj_colour
        LDA #0
        STA obj_air
        STA big_i
        LDA #5              ; the blocks of RAT72 fill columns 5-33, the middle
        STA big_col         ; of the 38 the title shows (0-37, at xscroll 7)
ct_letter:
        LDY big_i
        LDA logo_text,Y
        BEQ ct_logo_done
        AND #$3F
        STA big_glyph
        LDA #0
        STA big_cy
ct_row:
        LDX big_cy
        LDA big_rows_lo,X
        STA bfp
        LDA big_rows_hi,X
        STA bfp+1
        LDY big_glyph
        LDA (bfp),Y
        ASL
        ASL
        ASL
        STA t6              ; the row's 5 pixels, left one in bit 7
        LDA big_col
        STA t7
ct_cell:
        ASL t6
        BCC ct_no
        LDX big_cy
        INX
        LDY t7
        LDA #C_LOGO
        JSR put_cell
ct_no:
        INC t7
        LDA t6
        BNE ct_cell
        INC big_cy
        LDA big_cy
        CMP #7
        BNE ct_row
        LDA big_col
        CLC
        ADC #6
        STA big_col
        INC big_i
        BNE ct_letter
ct_logo_done:
        LDA #WHITE
        STA obj_colour
        LDA #11
        JSR pilots_table
        LDA #YELLOW
        STA obj_colour
        LDA #32
        JSR blink_start
        LDA #<txt_press
        LDX #>txt_press
        LDY #17
        JSR print_centre
        JMP blink_end

card_ready:
        LDA #WHITE
        STA obj_colour
        ; STAGE n at rows 1-4 so rows 7-14 stay completely open for the scrolling CPU + blurb
        LDA stage5
        CLC
        ADC #'1'
        STA txt_stage_n+6
        LDA #<txt_stage_n
        LDX #>txt_stage_n
        LDY #1
        JSR print_big
        LDA loop
        BEQ cr_noloop
        CMP #9              ; one digit: it stays at 9
        BCC cr_digit
        LDA #8
cr_digit:
        CLC
        ADC #'1'
        STA txt_loop+5
        LDA #RED
        STA obj_colour
        LDA #<txt_loop
        LDX #>txt_loop
        LDY #5
        JSR print_centre
        LDY #6
        BNE cr_ready_row
cr_noloop:
        LDY #5
cr_ready_row:
        STY t8
        LDA #CYAN
        STA obj_colour
        LDA #16
        JSR blink_start
        LDA #<txt_ready
        LDX #>txt_ready
        LDY t8
        JSR print_centre
        JSR blink_end
        LDA stage_index
        BNE cr_done
        LDA #WHITE
        STA obj_colour
        LDA #<txt_help1
        LDX #>txt_help1
        LDY #16
        JSR print_centre
        LDA #<txt_help2
        LDX #>txt_help2
        LDY #17
        JMP print_centre
cr_done:
        RTS

card_warning:
        ; hazard stripes along the arena's ceiling and floor
        LDA #0
        STA obj_air
        LDA #RED
        STA obj_colour
        LDY #39
cw_stripes:
        STY t7
        TYA
        AND #1
        CLC
        ADC #C_STRIPE0
        PHA
        LDX #0
        JSR put_cell
        PLA
        LDX #20
        LDY t7
        JSR put_cell
        LDY t7
        DEY
        BPL cw_stripes
        LDA #16
        JSR blink_start
        LDA #<txt_warning
        LDX #>txt_warning
        LDY #4
        JSR print_big
        JSR blink_end
        LDA #WHITE
        STA obj_colour
        LDA #<txt_huge
        LDX #>txt_huge
        LDY #10
        JSR print_centre
        LDA #YELLOW
        STA obj_colour
        LDX stage5
        LDA boss_name_lo,X
        PHA
        LDA boss_name_hi,X
        TAX
        PLA
        LDY #12
        JSR print_centre
        LDA #CYAN
        STA obj_colour
        LDX stage5
        LDA boss_note_lo,X
        PHA
        LDA boss_note_hi,X
        TAX
        PLA
        LDY #14
        JMP print_centre

; The stripes slide along: their two characters turn a pixel a frame.
slide_stripes:
        LDX #7
sst_row:
        LDA CHARSET+C_STRIPE1*8,X
        LSR
        LDA CHARSET+C_STRIPE0*8,X
        ROR
        STA CHARSET+C_STRIPE0*8,X
        LDA CHARSET+C_STRIPE1*8,X
        ROR
        STA CHARSET+C_STRIPE1*8,X
        DEX
        BPL sst_row
        RTS

; The boss's name and what is left of it, just below the arena's ceiling,
; once it is in place.
card_boss:
        LDA boss_phase
        CMP #BP_FIGHT
        BEQ cb_on
        CMP #BP_DYING
        BEQ cb_on
        RTS
cb_on:
        LDA #0
        STA obj_air
        LDA #WHITE
        STA obj_colour
        LDX stage5
        LDA boss_name_lo,X
        STA src
        LDA boss_name_hi,X
        STA src+1
        LDX #1
        LDY #1
        JSR print_here
        ; the bar: 20 cells from column 19; BAR_UPDATE fills them
        LDA obj_n
        STA bar_obj
        LDY #19
cb_cell:
        STY t7
        LDA #C_BAR0
        LDX #1
        JSR put_cell
        LDY t7
        INY
        CPY #39
        BNE cb_cell
        ; dim blue architecture assembly fragments around the boss in open sky
draw_boss_asm:
        LDA #1
        STA obj_air
        LDA #BLUE
        STA obj_colour
        LDX stage5
        LDA boss_asm_lo,X
        STA src
        LDA boss_asm_hi,X
        STA src+1
dba_item:
        LDY #0
        LDA (src),Y
        BMI dba_done
        STA t6
        INY
        LDA (src),Y
        STA t7
        LDA src
        CLC
        ADC #2
        STA src
        BCC dba_ch
        INC src+1
dba_ch:
        LDY #0
        LDA (src),Y
        BEQ dba_next
        CMP #C_SKY
        BEQ dba_skip
        LDX t6
        LDY t7
        JSR put_cell
dba_skip:
        INC t7
        INC src
        BNE dba_ch
        INC src+1
        BNE dba_ch
dba_next:
        INC src
        BNE dba_item
        INC src+1
        BNE dba_item
dba_done:
        RTS

; The bar's cells, filled to BAR_FILL (40 steps of 4 pixels), in yellow,
; red when low, white when hit.
bar_update:
        LDX bar_obj
        CPX #$FF
        BEQ bu_done
        LDA #YELLOW
        LDY boss_flash
        BEQ bu_c
        LDA #WHITE
        BNE bu_col
bu_c:
        LDY bar_fill
        CPY #10
        BCS bu_col
        LDA #RED
bu_col:
        STA t5
        CMP bar_last+1      ; drawn like that already?
        BNE bu_draw
        LDA bar_fill
        CMP bar_last
        BEQ bu_done
bu_draw:
        LDA t5
        STA bar_last+1
        LDA bar_fill
        STA bar_last
        ASL
        ASL
        STA t6              ; pixels lit, of 160
        LDA #20
        STA t7
bu_cell:
        LDA obj_lo,X
        STA ptr
        STA cptr
        LDA obj_hi,X
        STA ptr+1
        SEC
        SBC front
        ORA #>COLORS
        STA cptr+1
        LDA t6
        CMP #8
        BCC bu_part
        SBC #8
        STA t6
        LDA #8
        BNE bu_put
bu_part:
        LDY #0
        STY t6
bu_put:
        CLC
        ADC #C_BAR0
        LDY #0
        STA (ptr),Y
        LDA t5
        STA (cptr),Y
        INX
        DEC t7
        BNE bu_cell
bu_done:
        RTS

card_clear:
        LDA #0
        STA obj_air
        LDA #WHITE
        STA obj_colour
        LDA #<txt_clear
        LDX #>txt_clear
        LDY #3
        JSR print_big
        LDA state_t+1
        BNE cc_fixed
        LDA state_t
        CMP #40
        BCS cc_done_j859
        JMP cc_done
cc_done_j859:
cc_fixed:
        LDA #YELLOW
        STA obj_colour
        ; "<BOSS> DEFEATED"
        LDX stage5
        LDA boss_name_lo,X
        STA src
        LDA boss_name_hi,X
        STA src+1
        JSR strlen
        CLC
        ADC #9
        STA t0
        LDA #40
        SEC
        SBC t0
        LSR
        STA t1
        TAY
        LDX #8
        JSR print_here
        LDA #<txt_defeated
        STA src
        LDA #>txt_defeated
        STA src+1
        LDA t1
        CLC
        ADC t0
        SEC
        SBC #9
        TAY
        LDX #8
        JSR print_here
        LDA bonus
        BEQ cc_last
        LDA state_t+1
        BNE cc_bonus
        LDA state_t
        CMP #80
        BCC cc_done
cc_bonus:
        LDA #GREEN
        STA obj_colour
        LDA #<txt_bonus
        LDX #>txt_bonus
        LDY #10
        JSR print_centre
cc_last:
        LDA stage5
        CMP #4
        BNE cc_done
        LDA state_t+1
        BNE cc_began
        LDA state_t
        CMP #130
        BCC cc_done
cc_began:
        LDA #CYAN
        STA obj_colour
        LDA #<txt_began
        LDX #>txt_began
        LDY #13
        JSR print_centre
        LDA #<txt_readyc
        STA src
        LDA #>txt_readyc
        STA src+1
        LDX #15
        LDY #17
        JSR print_here
        LDA #32
        JSR blink_start
        LDX #16
        LDY #17
        LDA #C_QUARTER+15
        JSR put_cell
        JMP blink_end
cc_done:
        RTS

card_over:
        LDA #0
        STA obj_air
        LDA #RED
        STA obj_colour
        LDA #<txt_over
        LDX #>txt_over
        LDY #5
        JSR print_big
        LDA #WHITE
        STA obj_colour
        ; SCORE 0001234
        LDY #3
        LDX #0
        JSR score_digits
        LDA #<txt_score
        LDX #>txt_score
        LDY #11
        JMP print_centre
; The seven digits of the BCD number at score+Y-3..score+Y into txt_score+6+X
score_digits:
        LDA score,Y
        AND #$0F
        ORA #'0'
        STA txt_score+6,X
        INX
        DEY
        LDA #3
        STA t1
sd_byte:
        LDA score,Y
        LSR
        LSR
        LSR
        LSR
        ORA #'0'
        STA txt_score+6,X
        INX
        LDA score,Y
        AND #$0F
        ORA #'0'
        STA txt_score+6,X
        INX
        DEY
        DEC t1
        BNE sd_byte
        RTS

; ---------------------------------------------------------------------------
; After a game: initials for a high score, then the best pilots
; ---------------------------------------------------------------------------
after_game:
        ; better than the fifth?
        LDA score
        ORA score+1
        ORA score+2
        ORA score+3
        BEQ ag_scores
        LDX #4
        JSR beats_x
        BCC ag_scores
        LDA #1
        STA ini_letters
        STA ini_letters+1
        STA ini_letters+2
        LDA #0
        STA ini_pos
        LDA #ST_INITIALS
        JMP enter_state
ag_scores:
        LDA #$FF
        STA new_entry
        LDA #ST_SCORES
        JMP enter_state

; Carry set if the score beats table entry X.
beats_x:
        LDA hs_score3,X
        CMP score+3
        BCC bx_yes
        BNE bx_no
        LDA hs_score2,X
        CMP score+2
        BCC bx_yes
        BNE bx_no
        LDA hs_score1,X
        CMP score+1
        BCC bx_yes
        BNE bx_no
        LDA hs_score0,X
        CMP score
        BCC bx_yes
bx_no:
        CLC
        RTS
bx_yes:
        SEC
        RTS

do_initials:
        LDA joy_new
        BEQ si_up
        LDA #1              ; any move changes the card
        STA card_dirty
si_up:
        LDA joy_new
        AND #JOY_UP
        BEQ si_down
        LDX ini_pos
        LDY ini_letters,X
        LDA alpha_next,Y
        STA ini_letters,X
        LDA #SFX_SELECT
        JSR sfx_play
si_down:
        LDA joy_new
        AND #JOY_DOWN
        BEQ si_left
        LDX ini_pos
        LDY ini_letters,X
        LDA alpha_prev,Y
        STA ini_letters,X
        LDA #SFX_SELECT
        JSR sfx_play
si_left:
        LDA joy_new
        AND #JOY_LEFT
        BEQ si_next
        LDA ini_pos
        BEQ si_next
        DEC ini_pos
si_next:
        LDA joy_new
        AND #JOY_FIRE+JOY_RIGHT
        BEQ si_done
        LDA #SFX_SELECT
        JSR sfx_play
        INC ini_pos
        LDA ini_pos
        CMP #3
        BCC si_done
        JMP record_score
si_done:
        RTS

; Puts the score into the table, in its place.
record_score:
        LDX #0
rs_find:
        JSR beats_x
        BCS rs_here
        INX
        CPX #5
        BNE rs_find
rs_here:
        STX new_entry
        ; move the ones below down
        LDY #4
rs_move:
        CPY new_entry
        BEQ rs_put
        BCC rs_put
        LDA hs_name0-1,Y
        STA hs_name0,Y
        LDA hs_name1-1,Y
        STA hs_name1,Y
        LDA hs_name2-1,Y
        STA hs_name2,Y
        LDA hs_score0-1,Y
        STA hs_score0,Y
        LDA hs_score1-1,Y
        STA hs_score1,Y
        LDA hs_score2-1,Y
        STA hs_score2,Y
        LDA hs_score3-1,Y
        STA hs_score3,Y
        LDA hs_stage-1,Y
        STA hs_stage,Y
        DEY
        BNE rs_move
rs_put:
        LDA ini_letters
        STA hs_name0,X
        LDA ini_letters+1
        STA hs_name1,X
        LDA ini_letters+2
        STA hs_name2,X
        LDA score
        STA hs_score0,X
        LDA score+1
        STA hs_score1,X
        LDA score+2
        STA hs_score2,X
        LDA score+3
        STA hs_score3,X
        LDA stage_index
        CLC
        ADC #1
        STA hs_stage,X
        LDA #ST_SCORES
        JMP enter_state

do_scores:
        LDA state_t+1
        CMP #3
        BCC ssc_wait
        JMP title_start
ssc_wait:
        LDA state_t+1
        BNE ssc_fire
        LDA state_t
        CMP #30
        BCC ssc_done
ssc_fire:
        LDA joy_new
        AND #JOY_FIRE
        BEQ ssc_done
        JMP new_game
ssc_done:
        RTS

card_initials:
        LDA #0
        STA obj_air
        LDA #YELLOW
        STA obj_colour
        LDA #<txt_newhigh
        LDX #>txt_newhigh
        LDY #3
        JSR print_centre
        LDA #WHITE
        STA obj_colour
        LDA #<txt_enter
        LDX #>txt_enter
        LDY #5
        JSR print_centre
        ; the three letters, big, at columns 13, 17 and 21
        LDX #0
ci_letter:
        STX t7
        LDA ini_letters,X
        STA ini_one
        LDA #0
        STA ini_one+1
        LDA #YELLOW
        CPX ini_pos
        BEQ ci_c
        LDA #WHITE
ci_c:
        STA obj_colour
        TXA
        ASL
        ASL
        ADC #13
        STA big_col_fixed
        LDX t7
        CPX ini_pos
        BNE ci_plain
        ; the current one blinks, with an underline
        LDA #16
        JSR blink_start
        JSR ci_big
        JSR blink_end
        LDY big_col_fixed
        LDX #12
        LDA #C_BAR0+8
        JSR put_cell
        LDY big_col_fixed
        INY
        LDX #12
        LDA #C_BAR0+8
        JSR put_cell
        JMP ci_next
ci_plain:
        JSR ci_big
ci_next:
        LDX t7
        INX
        CPX #3
        BNE ci_letter
        LDA #WHITE
        STA obj_colour
        LDA #<txt_updown
        LDX #>txt_updown
        LDY #15
        JMP print_centre
ci_big:
        LDA #<ini_one
        LDX #>ini_one
        LDY #8
        JMP print_big_at
; print_big, but at column big_col_fixed
print_big_at:
        STA src
        STX src+1
        STY big_row
        LDA big_col_fixed
        STA big_col
        LDA #0
        STA obj_air
        STA big_i
        JMP pb_letter

card_scores:
        LDA #0
        STA obj_air
        LDA #CYAN
        STA obj_colour
        LDA #<txt_pilots
        LDX #>txt_pilots
        LDY #1
        JSR print_big
        LDA #7
        JSR pilots_table
        LDA #YELLOW
        STA obj_colour
        LDA #32
        JSR blink_start
        LDA #<txt_again
        LDX #>txt_again
        LDY #15
        JSR print_centre
        JMP blink_end
; The table of the best five, from row A: "1. ZAC 0050000 STAGE 5"
pilots_table:
        STA t6
        LDX #0
pt_line:
        STX t7
        ; the line's text, into txt_line
        TXA
        CLC
        ADC #'1'
        STA txt_line
        LDA hs_name0,X
        STA txt_line+3
        LDA hs_name1,X
        STA txt_line+4
        LDA hs_name2,X
        STA txt_line+5
        ; the score's digits
        LDA hs_score3,X
        AND #$0F
        ORA #'0'
        STA txt_line+7
        LDA hs_score2,X
        JSR two_digits
        STA txt_line+9
        STY txt_line+8
        LDX t7
        LDA hs_score1,X
        JSR two_digits
        STA txt_line+11
        STY txt_line+10
        LDX t7
        LDA hs_score0,X
        JSR two_digits
        STA txt_line+13
        STY txt_line+12
        LDX t7
        LDA hs_stage,X
        LDY #0
pt_ten:
        CMP #10
        BCC pt_st1
        SBC #10
        INY
        BNE pt_ten
pt_st1:
        ORA #'0'
        CPY #0
        BEQ pt_one
        STA txt_line+22
        TYA
        ORA #'0'
        STA txt_line+21
        LDA #0
        STA txt_line+23
        BEQ pt_st_done
pt_one:
        STA txt_line+21
        LDA #0
        STA txt_line+22
pt_st_done:
        LDA #WHITE
        CPX new_entry
        BNE ptl_c
        LDA #YELLOW
ptl_c:
        STA obj_colour
        LDA #<txt_line
        STA src
        LDA #>txt_line
        STA src+1
        LDA t6
        CLC
        ADC t7
        TAX
        LDY #9
        JSR print_here
        LDX t7
        INX
        CPX #5
        BEQ pt_done
        JMP pt_line
pt_done:
        RTS
mod_10:
; ===========================================================================
; DATA
; ===========================================================================

; ---- sprites and the multiplexer
on_mask:    BYTE 0,1,3,7,15,31,63,127,255
sprite_bit: BYTE 1,2,4,8,16,32,64,128
not_bit:    BYTE $FE,$FD,$FB,$F7,$EF,$DF,$BF,$7F

; ---- stars: first eight at 0.25x foreground speed, the rest at 0.5x
star_init_lo: BYTE <18,<177,<71,<294,<123,<246,<41,<219
              BYTE <311,<98,<203,<57,<271,<151,<9,<233
star_init_hi: BYTE >18,>177,>71,>294,>123,>246,>41,>219
              BYTE >311,>98,>203,>57,>271,>151,>9,>233
star_rows:    BYTE 1,3,5,7,9,11,13,16,2,4,6,8,10,12,15,18

; ---- the ship: speed (S 0-3) in units of two pixels, and in pixels, 8.8
ship_spd_lo:  BYTE 160,205,250,38
ship_spd_hi:  BYTE 0,0,0,1
ship_vspd_lo: BYTE 64,154,243,77
ship_vspd_hi: BYTE 1,1,1,2
; where it hits the terrain, in pixels from its top left
hull_x:       BYTE 28,10,12,3
hull_y:       BYTE 7,3,10,7
; its weapons: each shot's offset from the gun (pixels) and speed (units
; and pixels, 8.8), for weapons 1-4; ordered with down shots first so they
; are never starved if the shot pool fills up
volley_n:     BYTE 1,2,4,5
volley_first: BYTE 0,1,3,7
volley_dx:    BYTE 0, $FC,0, $FC,0,$FC,0, $FC,0,$FC,0,0
volley_dy:    BYTE 0, 0,0, 0,$FD,0,3, 0,0,0,$FB,5
volley_vx:    BYTE 3, 2,3, 2,3,2,3, 2,3,2,3,3
volley_vxf:   BYTE 0, $CD,0, $CD,0,$CD,0, $E6,$40,$E6,$40,$40
volley_vy:    BYTE 0, 1,0, 1,0,$FE,0, 1,0,$FE,0,0
volley_vyf:   BYTE 0, $9A,0, $9A,0,$66,0, $CD,0,$33,0,0

; ---- the enemies, by kind: drifter, darter, spore, head, segment, turret,
;      robot, cruiser, carrier, rear
kind_hp:      BYTE 1,2,2,8,3,4,6,40,3,2
kind_big:     BYTE 0,0,0,0,0,0,0,1,0,0
kind_score0:  BYTE $00,$00,$50,$00,$00,$00,$00,$00,$00,$00   ; BCD tens
kind_score1:  BYTE $01,$02,$01,$05,$01,$03,$04,$20,$05,$02   ; BCD hundreds
kind_hw3:     BYTE 6,8,5,6,4,5,4,15,8,8     ; half width + 3 pixels, in units
kind_hh2:     BYTE 8,7,9,9,6,7,16,12,9,7    ; half height + 2 pixels
kind_ptr:     BYTE P_DRIFTER0,P_DARTER,P_SPORE0,P_HEAD,P_SEGMENT
              BYTE P_TURRET0,P_ROBOTL0,P_CRUISER0,P_CARRIER0,P_REAR
kind_anim:    BYTE 8,0,16,0,0,0,0,0,8,0     ; which bit of its age turns the picture
kind_col:     BYTE 0,1,0,0,0,1,2,1,2,1      ; flesh, armour or metal

; ---- power-ups: S, W, B, *
pickup_col:     BYTE YELLOW,LIGHT_GREEN,LIGHT_BLUE,LIGHT_RED
pickup_ptr:     BYTE P_CAPS,P_CAPW,P_CAPB,P_CAPX
pickup_max:     BYTE 3,4,2,0
pickup_text_lo: BYTE <txt_speed,<txt_weapon,<txt_pod,<txt_pod
pickup_text_hi: BYTE >txt_speed,>txt_weapon,>txt_pod,>txt_pod

; ---- the HUD's beam gauge: lit cells by charge, and their colours
gauge_col:    BYTE LIGHT_BLUE,LIGHT_BLUE,LIGHT_BLUE,LIGHT_BLUE,LIGHT_BLUE,LIGHT_BLUE
              BYTE CYAN,CYAN,CYAN,CYAN,CYAN,CYAN,WHITE,WHITE,WHITE,WHITE

; ---- the bosses: mos6502, z80, i8088, m68000, i80286 (steadily harder 1 -> 5)
eye_shut:     BYTE 84,96,92,84,74
eye_opening:  BYTE 8,8,8,8,8
eye_open:     BYTE 154,148,140,128,114
eye_cycle:    BYTE 254,4,248,228,204     ; stage 2 is 260 = 256 + 4
eye_cycle_hi: BYTE 0,1,0,0,0
pattern_base: BYTE 0,4,8,12,16
patterns:     BYTE ATK_FAN,ATK_GUNS,ATK_FAN,ATK_RING
              BYTE ATK_GUNS,ATK_FAN,ATK_RING,ATK_FAN
              BYTE ATK_FAN,ATK_RING,ATK_GUNS,ATK_SPIRAL
              BYTE ATK_GUNS,ATK_SPIRAL,ATK_RING,ATK_FAN
              BYTE ATK_RING,ATK_SPAWN,ATK_SPIRAL,ATK_FAN
atk_count:    BYTE 3,2,8,18,4
atk_every:    BYTE 20,28,10,4,18
atk_lo:       BYTE <at_fan,<at_ring,<at_guns,<at_spiral,<at_spawn
atk_hi:       BYTE >at_fan,>at_ring,>at_guns,>at_spiral,>at_spawn
; 12-step closed patrol loop (x_off in [-2,0], y_off in [-1,+1]) so the chip never clips col 39
boss_walk_dx: BYTE $FF,0,$FF,1,0,0,$FF,1,0,1,$FF,1
boss_walk_dy: BYTE 0,$FF,0,0,1,1,0,0,$FF,0,0,0
; ---- the best pilots, to start with
hs_init:
        BYTE 26,19,22,3,16          ; Z S V C P
        BYTE 1,9,9,9,12             ; A I I I L
        BYTE 3,4,3,1,1              ; C D C A A
        BYTE 0,0,0,0,0
        BYTE 0,0,0,0,0
        BYTE $05,$04,$03,$02,$01    ; 50000 ... 10000
        BYTE 0,0,0,0,0
        BYTE 5,4,3,2,1

; ---- texts (PETSCII, zero at the end)
hud_text:
        BYTE 22,1,LIGHT_BLUE
        ASCIIZ "1UP"
        BYTE 22,25,LIGHT_BLUE
        ASCIIZ "HI"
        BYTE 22,36,GREY
        ASCIIZ "ST"
        BYTE 23,1,LIGHT_BLUE
        ASCIIZ "BEAM"
        BYTE $FF

stage_name_lo: BYTE <name_s1,<name_s2,<name_s3,<name_s4,<name_s5
stage_name_hi: BYTE >name_s1,>name_s2,>name_s3,>name_s4,>name_s5
boss_name_lo:  BYTE <name_b1,<name_b2,<name_b3,<name_b4,<name_b5
boss_name_hi:  BYTE >name_b1,>name_b2,>name_b3,>name_b4,>name_b5
boss_note_lo:  BYTE <note_b1,<note_b2,<note_b3,<note_b4,<note_b5
boss_note_hi:  BYTE >note_b1,>note_b2,>note_b3,>note_b4,>note_b5
name_s1:      ASCIIZ "6502"
name_s2:      ASCIIZ "Z80"
name_s3:      ASCIIZ "8088"
name_s4:      ASCIIZ "68000"
name_s5:      ASCIIZ "80286"
name_b1:      ASCIIZ "MCS6502"
name_b2:      ASCIIZ "Z80A CPU"
name_b3:      ASCIIZ "I8088"
name_b4:      ASCIIZ "MC68000P8"
name_b5:      ASCIIZ "80286-10"
note_b1:      ASCIIZ "MOS 6502  DIP-40"
note_b2:      ASCIIZ "ZILOG Z80  DIP-40"
note_b3:      ASCIIZ "INTEL 8088  CERDIP-40"
note_b4:      ASCIIZ "MOTOROLA 68000  DIP-64"
note_b5:      ASCIIZ "INTEL 80286  PGA-68"

logo_text:    ASCIIZ "RAT72"
txt_press:    ASCIIZ "PRESS FIRE TO PLAY"
txt_stage_n:  ASCIIZ "STAGE 1"
txt_loop:     ASCIIZ "LOOP 2"
txt_ready:    ASCIIZ "GET READY"
txt_help1:    ASCIIZ "JOYSTICK TO FLY"
txt_help2:    ASCIIZ "HOLD FIRE TO CHARGE, LET GO TO BLAST"
txt_warning:  ASCIIZ "WARNING"
txt_huge:     ASCIIZ "A HUGE BOSS IS APPROACHING FAST"
txt_clear:    ASCIIZ "STAGE CLEAR"
txt_defeated: ASCIIZ " DEFEATED"
txt_bonus:    ASCIIZ "CLEAN BUILD BONUS 5000"
txt_began:    ASCIIZ "BACK WHERE IT ALL BEGAN"
txt_readyc:   ASCIIZ "READY."
txt_over:     ASCIIZ "GAME OVER"
txt_score:    ASCIIZ "SCORE 0000000"
txt_newhigh:  ASCIIZ "NEW HIGH SCORE"
txt_enter:    ASCIIZ "ENTER YOUR INITIALS"
txt_updown:   ASCIIZ "UP AND DOWN TO CHANGE, FIRE FOR NEXT"
txt_pilots:   ASCIIZ "TOP PILOTS"
txt_again:    ASCIIZ "PRESS FIRE TO PLAY AGAIN"
txt_line:     ASCIIZ "1. ZAC 0050000 STAGE 5 "
txt_1up:      ASCIIZ "1UP"
txt_warn:     ASCIIZ "<!"
txt_speed:    ASCIIZ "OVERCLOCK"
txt_weapon:   ASCIIZ "WEAPON -O3"
txt_pod:      ASCIIZ "COPROC POD"

; ---- big text: the 3x4 cells of a letter, and their tables (INIT_BIG)
qb_lo:      BYTE <(qb_cells),<(qb_cells+64),<(qb_cells+128),<(qb_cells+192)
            BYTE <(qb_cells+256),<(qb_cells+320),<(qb_cells+384),<(qb_cells+448)
            BYTE <(qb_cells+512),<(qb_cells+576),<(qb_cells+640),<(qb_cells+704)
qb_hi:      BYTE >(qb_cells),>(qb_cells+64),>(qb_cells+128),>(qb_cells+192)
            BYTE >(qb_cells+256),>(qb_cells+320),>(qb_cells+384),>(qb_cells+448)
            BYTE >(qb_cells+512),>(qb_cells+576),>(qb_cells+640),>(qb_cells+704)
qb_down:    BYTE 0,0,0,1,1,1,2,2,2,3,3,3
qb_across:  BYTE 0,1,2,0,1,2,0,1,2,0,1,2
mod_11:
; ---- computed tables (build.mjs)
sin_tab:
        BYTE $00,$03,$06,$09,$0C,$10,$13,$16,$19,$1C,$1F,$22,$25,$28,$2B,$2E
        BYTE $31,$33,$36,$39,$3C,$3F,$41,$44,$47,$49,$4C,$4E,$51,$53,$55,$58
        BYTE $5A,$5C,$5E,$60,$62,$64,$66,$68,$6A,$6B,$6D,$6F,$70,$71,$73,$74
        BYTE $75,$76,$78,$79,$7A,$7A,$7B,$7C,$7D,$7D,$7E,$7E,$7E,$7F,$7F,$7F
        BYTE $7F,$7F,$7F,$7F,$7E,$7E,$7E,$7D,$7D,$7C,$7B,$7A,$7A,$79,$78,$76
        BYTE $75,$74,$73,$71,$70,$6F,$6D,$6B,$6A,$68,$66,$64,$62,$60,$5E,$5C
        BYTE $5A,$58,$55,$53,$51,$4E,$4C,$49,$47,$44,$41,$3F,$3C,$39,$36,$33
        BYTE $31,$2E,$2B,$28,$25,$22,$1F,$1C,$19,$16,$13,$10,$0C,$09,$06,$03
        BYTE $00,$FD,$FA,$F7,$F4,$F0,$ED,$EA,$E7,$E4,$E1,$DE,$DB,$D8,$D5,$D2
        BYTE $CF,$CD,$CA,$C7,$C4,$C1,$BF,$BC,$B9,$B7,$B4,$B2,$AF,$AD,$AB,$A8
        BYTE $A6,$A4,$A2,$A0,$9E,$9C,$9A,$98,$96,$95,$93,$91,$90,$8F,$8D,$8C
        BYTE $8B,$8A,$88,$87,$86,$86,$85,$84,$83,$83,$82,$82,$82,$81,$81,$81
        BYTE $81,$81,$81,$81,$82,$82,$82,$83,$83,$84,$85,$86,$86,$87,$88,$8A
        BYTE $8B,$8C,$8D,$8F,$90,$91,$93,$95,$96,$98,$9A,$9C,$9E,$A0,$A2,$A4
        BYTE $A6,$A8,$AB,$AD,$AF,$B2,$B4,$B7,$B9,$BC,$BF,$C1,$C4,$C7,$CA,$CD
        BYTE $CF,$D2,$D5,$D8,$DB,$DE,$E1,$E4,$E7,$EA,$ED,$F0,$F4,$F7,$FA,$FD
atan_tab:
        BYTE $00,$01,$03,$04,$05,$06,$08,$09,$0A,$0B,$0C,$0D,$0F,$10,$11,$12
        BYTE $13,$14,$15,$16,$17,$18,$19,$19,$1A,$1B,$1C,$1D,$1D,$1E,$1F,$1F
        BYTE $20
bspeed_tab:
        BYTE $50,$59,$62,$6B,$74,$7D,$86,$8F,$98,$A1,$AA,$B3,$BC,$C4,$CD,$D6
inv_rate:
        BYTE $FF,$D2,$B2,$9A,$88,$7A,$6E,$65,$5D,$56,$50,$4B,$46,$42,$3F,$3C
reload120:
        BYTE $78,$62,$53,$48,$40,$39,$34,$2F,$2B,$28,$26,$23,$21,$1F,$1D,$1C
reload80:
        BYTE $50,$42,$38,$30,$2B,$26,$22,$1F,$1D,$1B,$19,$17,$16,$15,$14,$13
chance_tab:
        BYTE $90,$B0,$CF,$EF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
boss_hp_lo:
        BYTE $6E,$9B,$C8,$F5,$22,$4F,$7C,$A9,$D6,$03,$30,$5D,$8A,$B7,$E4,$11
boss_hp_hi:
        BYTE $00,$00,$00,$00,$01,$01,$01,$01,$01,$02,$02,$02,$02,$02,$02,$03
ring_step:
        BYTE $00,$00,$80,$55,$40,$33,$2B,$25,$20,$1C,$1A,$17,$15,$14,$12,$11
        BYTE $10
beam_h_of:
        BYTE $04,$04,$04,$05,$05,$05,$05,$05,$05,$06,$06,$06,$06,$06,$06,$07
        BYTE $07,$07,$07,$07,$07,$08,$08,$08,$08,$08,$08,$09,$09,$09,$09,$09
        BYTE $09,$0A,$0A,$0A,$0A,$0A,$0B,$0B,$0B,$0B,$0B,$0B,$0C,$0C,$0C,$0C
        BYTE $0C,$0C,$0D,$0D,$0D,$0D,$0D,$0D,$0E,$0E,$0E,$0E,$0E,$0E,$0F,$0F
        BYTE $0F,$0F,$0F,$0F,$10,$10,$10
beam_dmg_of:
        BYTE $03,$03,$03,$04,$04,$04,$04,$04,$05,$05,$05,$05,$05,$06,$06,$06
        BYTE $06,$06,$07,$07,$07,$07,$07,$08,$08,$08,$08,$08,$09,$09,$09,$09
        BYTE $09,$0A,$0A,$0A,$0A,$0A,$0B,$0B,$0B,$0B,$0B,$0C,$0C,$0C,$0C,$0C
        BYTE $0D,$0D,$0D,$0D,$0D,$0E,$0E,$0E,$0E,$0E,$0F,$0F,$0F,$0F,$0F,$10
        BYTE $10,$10,$10,$10,$11,$11,$11
gauge_lit:
        BYTE $00,$00,$00,$00,$00,$01,$01,$01,$01,$02,$02,$02,$02,$02,$03,$03
        BYTE $03,$03,$04,$04,$04,$04,$05,$05,$05,$05,$05,$06,$06,$06,$06,$07
        BYTE $07,$07,$07,$08,$08,$08,$08,$08,$09,$09,$09,$09,$0A,$0A,$0A,$0A
        BYTE $0A,$0B,$0B,$0B,$0B,$0C,$0C,$0C,$0C,$0D,$0D,$0D,$0D,$0D,$0E,$0E
        BYTE $0E,$0E,$0F,$0F,$0F,$0F,$10
nose_of:
        BYTE $A1,$A1,$A1,$A1,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2
        BYTE $A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2,$A2
        BYTE $A2,$A2,$A2,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3
        BYTE $A3,$A3,$A3,$A3,$A3,$A4,$A4,$A4,$A4,$A4,$A4,$A4,$A4,$A4,$A4,$A4
        BYTE $A4,$A4,$A4,$A4,$A4,$A4,$A4
beam_ptr_of:
        BYTE $CD,$CD,$CD,$CD,$CD,$CD,$CE,$CE,$CE,$CE,$CF,$CF,$CF,$CF,$D0,$D0
        BYTE $D0
alpha_next:
        BYTE $01,$02,$03,$04,$05,$06,$07,$08,$09,$0A,$0B,$0C,$0D,$0E,$0F,$10
        BYTE $11,$12,$13,$14,$15,$16,$17,$18,$19,$1A,$30,$01,$01,$01,$01,$01
        BYTE $01,$3F,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$21,$01
        BYTE $31,$32,$33,$34,$35,$36,$37,$38,$39,$2E,$01,$01,$01,$01,$01,$20
alpha_prev:
        BYTE $01,$20,$01,$02,$03,$04,$05,$06,$07,$08,$09,$0A,$0B,$0C,$0D,$0E
        BYTE $0F,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$01,$01,$01,$01,$01
        BYTE $3F,$2E,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$39,$01
        BYTE $1A,$30,$31,$32,$33,$34,$35,$36,$37,$38,$01,$01,$01,$01,$01,$21
mod_12:
; ---- solid rows of characters $80-$FF (first row, last row; 8 = non-solid)
solid_lo_init:
        BYTE $00,$00,$03,$03,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$02,$00
        BYTE $02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
solid_hi_init:
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$04,$04,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
; ---- terrain characters $80-$BF, restored after a boss borrows them
terrain_chars:
        BYTE $FE,$AA,$55,$55,$00,$A9,$55,$55,$55,$55,$56,$00,$55,$55,$AA,$BE
        BYTE $03,$0E,$09,$39,$25,$E5,$95,$55,$80,$90,$50,$58,$54,$56,$55,$55
        BYTE $3F,$EA,$95,$95,$80,$A9,$95,$95,$F8,$A4,$54,$54,$01,$54,$54,$54
        BYTE $95,$95,$E5,$95,$80,$95,$95,$95,$54,$54,$54,$54,$04,$54,$54,$54
        BYTE $55,$55,$56,$54,$58,$50,$90,$80,$55,$95,$E5,$25,$39,$09,$0E,$03
        BYTE $95,$95,$A9,$80,$95,$95,$EA,$2F,$54,$54,$54,$01,$54,$54,$A4,$A4
        BYTE $95,$95,$95,$80,$95,$E5,$95,$95,$54,$54,$54,$04,$54,$54,$54,$54
        BYTE $95,$55,$55,$55,$00,$A9,$55,$55,$55,$55,$55,$55,$00,$6A,$55,$55
        BYTE $55,$55,$55,$55,$55,$55,$55,$00,$55,$55,$AE,$55,$55,$AA,$55,$00
        BYTE $65,$65,$75,$65,$65,$65,$65,$65,$56,$59,$65,$B5,$55,$AA,$55,$00
        BYTE $55,$A5,$59,$5E,$56,$55,$55,$00,$77,$00,$15,$80,$15,$00,$77,$55
        BYTE $77,$00,$64,$00,$54,$00,$77,$55,$00,$AA,$69,$55,$00,$69,$55,$00
        BYTE $55,$41,$69,$41,$69,$41,$55,$00,$A8,$B4,$94,$94,$94,$54,$54,$00
        BYTE $55,$41,$7D,$41,$7D,$41,$55,$00,$55,$62,$62,$62,$51,$51,$55,$00
        BYTE $55,$55,$00,$55,$55,$41,$00,$00,$FB,$AA,$55,$00,$AE,$55,$55,$00
        BYTE $00,$0E,$39,$E5,$95,$AA,$95,$55,$FA,$A9,$95,$7D,$55,$AA,$55,$55
        BYTE $00,$90,$54,$54,$54,$A4,$54,$54,$1A,$2E,$1A,$19,$1A,$2E,$1A,$19
        BYTE $94,$A4,$94,$54,$94,$A4,$94,$54,$29,$B9,$29,$19,$29,$B9,$29,$19
        BYTE $3E,$A9,$55,$19,$2E,$19,$19,$19,$19,$19,$19,$2E,$19,$55,$A9,$2E
        BYTE $FF,$AA,$6D,$55,$AA,$55,$69,$55,$FF,$AA,$41,$6D,$AA,$55,$69,$55
        BYTE $FF,$AA,$79,$55,$AA,$55,$69,$55,$FF,$82,$BE,$82,$BE,$82,$BE,$AA
        BYTE $FB,$AA,$6E,$5A,$A6,$69,$96,$00,$EF,$AA,$B9,$A5,$9A,$69,$96,$00
        BYTE $5A,$6D,$B5,$55,$99,$66,$55,$00,$A5,$79,$5E,$55,$66,$99,$55,$00
        BYTE $55,$55,$AA,$00,$69,$AA,$B9,$55,$55,$82,$BE,$82,$BE,$AA,$69,$BE
        BYTE $18,$24,$14,$24,$18,$14,$18,$24,$61,$92,$51,$61,$92,$51,$61,$92
        BYTE $60,$90,$18,$24,$18,$09,$06,$09,$09,$06,$24,$18,$24,$60,$90,$60
        BYTE $09,$06,$24,$18,$90,$60,$90,$64,$60,$90,$18,$24,$06,$09,$06,$19
        BYTE $00,$00,$66,$99,$55,$00,$00,$00,$A4,$25,$19,$09,$05,$01,$00,$00
        BYTE $1A,$58,$64,$60,$50,$40,$00,$00,$60,$41,$60,$41,$60,$41,$60,$50
        BYTE $00,$6A,$55,$60,$41,$60,$41,$60,$00,$AA,$55,$04,$04,$18,$10,$10
        BYTE $00,$A9,$55,$09,$41,$09,$41,$09,$10,$10,$18,$04,$04,$04,$04,$04
        BYTE $04,$04,$10,$10,$24,$04,$04,$04,$14,$69,$69,$14,$00,$00,$00,$00
; ---- deterministic horizontally cohesive motherboard PCB interior strips
pcb_row1: BYTE $99,$91,$95,$96,$91,$98,$97,$9A
pcb_row2: BYTE $90,$93,$91,$90,$9B,$94,$97,$90
pcb_row3: BYTE $9C,$90,$92,$9C,$97,$90,$9C,$9A
; ---- the 5x7 font for big text: seven rows, each a table by screen code
big_font0:
        BYTE $00,$0E,$1E,$0E,$1E,$1F,$1F,$0E,$11,$0E,$07,$11,$10,$11,$11,$0E
        BYTE $1E,$0E,$1E,$0F,$1F,$11,$11,$11,$11,$11,$1F,$0E,$00,$0E,$00,$00
        BYTE $00,$04,$00,$0A,$04,$00,$00,$04,$02,$08,$00,$00,$00,$00,$00,$01
        BYTE $0E,$04,$0E,$1F,$02,$1F,$06,$1F,$0E,$0E,$00,$00,$02,$00,$08,$0E
big_font1:
        BYTE $00,$11,$11,$11,$11,$10,$10,$11,$11,$04,$02,$12,$10,$1B,$19,$11
        BYTE $11,$11,$11,$10,$04,$11,$11,$11,$11,$11,$01,$08,$00,$02,$00,$00
        BYTE $00,$04,$00,$0A,$0F,$00,$00,$04,$04,$04,$15,$04,$00,$00,$00,$01
        BYTE $11,$0C,$11,$02,$06,$10,$08,$01,$11,$11,$0C,$00,$04,$00,$04,$11
big_font2:
        BYTE $00,$11,$11,$10,$11,$10,$10,$10,$11,$04,$02,$14,$10,$15,$15,$11
        BYTE $11,$11,$11,$10,$04,$11,$11,$11,$0A,$0A,$02,$08,$00,$02,$00,$00
        BYTE $00,$04,$00,$1F,$14,$00,$00,$08,$08,$02,$0E,$04,$00,$00,$00,$02
        BYTE $13,$04,$01,$04,$0A,$1E,$10,$02,$11,$11,$0C,$00,$08,$00,$02,$01
big_font3:
        BYTE $00,$1F,$1E,$10,$11,$1E,$1E,$17,$1F,$04,$02,$18,$10,$15,$13,$11
        BYTE $1E,$11,$1E,$0E,$04,$11,$11,$15,$04,$04,$04,$08,$00,$02,$00,$00
        BYTE $00,$04,$00,$0A,$0E,$00,$00,$00,$08,$02,$1F,$1F,$00,$0E,$00,$04
        BYTE $15,$04,$02,$02,$12,$01,$1E,$04,$0E,$0F,$00,$00,$10,$00,$01,$02
big_font4:
        BYTE $00,$11,$11,$10,$11,$10,$10,$11,$11,$04,$02,$14,$10,$11,$11,$11
        BYTE $10,$15,$14,$01,$04,$11,$11,$15,$0A,$04,$08,$08,$00,$02,$00,$00
        BYTE $00,$04,$00,$1F,$05,$00,$00,$00,$08,$02,$0E,$04,$0C,$00,$00,$08
        BYTE $19,$04,$04,$01,$1F,$01,$11,$08,$11,$01,$0C,$00,$08,$00,$02,$04
big_font5:
        BYTE $00,$11,$11,$11,$11,$10,$10,$11,$11,$04,$12,$12,$10,$11,$11,$11
        BYTE $10,$12,$12,$01,$04,$11,$0A,$1B,$11,$04,$10,$08,$00,$02,$00,$00
        BYTE $00,$00,$00,$0A,$1E,$00,$00,$00,$04,$04,$15,$04,$04,$00,$0C,$10
        BYTE $11,$04,$08,$11,$02,$11,$11,$08,$11,$02,$0C,$00,$04,$00,$04,$00
big_font6:
        BYTE $00,$11,$1E,$0E,$1E,$1F,$10,$0F,$11,$0E,$0C,$11,$1F,$11,$11,$0E
        BYTE $10,$0D,$11,$1E,$04,$0E,$04,$11,$11,$04,$1F,$0E,$00,$0E,$00,$00
        BYTE $00,$04,$00,$0A,$04,$00,$00,$00,$02,$08,$00,$00,$08,$00,$0C,$10
        BYTE $0E,$0E,$1F,$0E,$02,$0E,$0E,$08,$0E,$0C,$00,$00,$02,$00,$08,$04
big_rows_lo: BYTE <big_font0,<big_font1,<big_font2,<big_font3,<big_font4,<big_font5,<big_font6
big_rows_hi: BYTE >big_font0,>big_font1,>big_font2,>big_font3,>big_font4,>big_font5,>big_font6
; ---- remaining retro computers, peripherals & stage CPU intros
prop2_chars:   ; spectrum: 16/19 chars, 4x6
        BYTE $00,$01,$0A,$0A,$1A,$1A,$15,$15,$00,$55,$AA,$AA,$AA,$AA,$55,$55
        BYTE $00,$40,$A0,$A0,$A4,$A4,$54,$54,$14,$14,$14,$14,$14,$14,$14,$14
        BYTE $00,$00,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$AA
        BYTE $14,$14,$14,$14,$14,$14,$54,$94,$15,$17,$15,$00,$00,$00,$15,$1A
        BYTE $55,$55,$55,$00,$00,$00,$55,$55,$54,$D4,$54,$00,$00,$00,$50,$50
        BYTE $15,$15,$00,$15,$1A,$15,$1A,$15,$55,$55,$00,$55,$AA,$55,$AA,$55
        BYTE $50,$50,$00,$54,$94,$58,$9C,$6C,$56,$51,$5E,$55,$55,$6A,$00,$00
        BYTE $AA,$55,$AA,$55,$55,$AA,$00,$00,$BF,$6C,$FC,$BC,$B4,$A9,$00,$00
prop2_map:
        BYTE $C0,$C1,$C1,$C2
        BYTE $C3,$C4,$C4,$C3
        BYTE $C3,$C5,$C5,$C6
        BYTE $C7,$C8,$C8,$C9
        BYTE $CA,$CB,$CB,$CC
        BYTE $CD,$CE,$CE,$CF
prop2_cram:
        BYTE $08,$08,$08,$08
        BYTE $08,$0B,$0B,$08
        BYTE $08,$0B,$0B,$08
        BYTE $0F,$08,$08,$0D
        BYTE $08,$08,$08,$0F
        BYTE $0B,$08,$08,$0B
prop2_tops:
        BYTE $01,$01,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
prop4_chars:   ; ibm: 20/34 chars, 6x6
        BYTE $00,$00,$00,$01,$01,$01,$01,$01,$6A,$AE,$AA,$EE,$BB,$AA,$55,$AA
        BYTE $A0,$E0,$A0,$E4,$B4,$A4,$64,$64,$01,$01,$01,$01,$01,$01,$01,$01
        BYTE $F7,$DF,$FF,$FF,$FF,$DF,$F7,$FF,$01,$01,$2A,$2E,$2B,$2E,$2A,$AE
        BYTE $77,$DD,$77,$55,$AA,$AA,$AA,$FF,$B4,$64,$2A,$AE,$BB,$FE,$FB,$5E
        BYTE $00,$00,$80,$80,$80,$80,$80,$E0,$AA,$AA,$BB,$EE,$BA,$EA,$BA,$EA
        BYTE $AA,$AA,$BB,$AA,$00,$51,$51,$00,$A0,$E0,$F0,$F0,$30,$70,$70,$30
        BYTE $EB,$EE,$EA,$EE,$FF,$D0,$1F,$1A,$AA,$ED,$BA,$EE,$FF,$00,$FF,$FF
        BYTE $51,$55,$55,$AA,$FF,$00,$FF,$FE,$70,$70,$70,$B0,$F0,$70,$40,$80
        BYTE $2A,$36,$3A,$69,$6A,$BF,$7B,$6A,$BB,$FF,$BB,$FF,$55,$FF,$BB,$AA
        BYTE $7A,$AA,$BA,$AA,$AA,$FF,$BB,$AA,$80,$C0,$C0,$90,$90,$E0,$90,$90
prop4_map:
        BYTE $C0,$C1,$C1,$C1,$C2,$20
        BYTE $C3,$C4,$C4,$C4,$C2,$20
        BYTE $C5,$C6,$C6,$C6,$C7,$C8
        BYTE $C4,$C9,$CA,$CA,$CA,$CB
        BYTE $CC,$CD,$CE,$CE,$CE,$CF
        BYTE $D0,$D1,$D1,$D1,$D2,$D3
prop4_cram:
        BYTE $01,$09,$09,$09,$09,$08
        BYTE $01,$0D,$0D,$0D,$0F,$08
        BYTE $0F,$0D,$0D,$0D,$0F,$0F
        BYTE $0F,$09,$09,$09,$09,$0F
        BYTE $0F,$0F,$0F,$0F,$0F,$0F
        BYTE $09,$0F,$0F,$0F,$09,$09
prop4_tops:
        BYTE $03,$00,$00,$00,$00,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00
prop5_chars:   ; tandy1000: 19/30 chars, 6x6
        BYTE $02,$06,$0B,$0F,$0E,$0A,$0A,$09,$AA,$EE,$BB,$FF,$AB,$AA,$00,$55
        BYTE $A0,$E4,$B8,$FC,$A8,$A8,$28,$68,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D
        BYTE $5D,$7F,$FF,$FF,$FF,$FF,$FF,$FF,$E8,$F8,$E8,$F8,$E8,$F8,$E8,$F8
        BYTE $00,$00,$00,$00,$00,$00,$01,$01,$55,$00,$FF,$FF,$FF,$AA,$AA,$AA
        BYTE $00,$40,$40,$80,$C0,$C0,$90,$D0,$01,$03,$02,$02,$01,$0A,$06,$0A
        BYTE $BB,$FF,$BB,$6E,$6B,$6A,$AB,$AA,$AA,$FF,$BA,$E5,$A4,$E5,$A5,$A5
        BYTE $AA,$FF,$AA,$54,$00,$50,$55,$55,$90,$F0,$A0,$20,$20,$60,$60,$60
        BYTE $AA,$EE,$AB,$FF,$00,$FF,$FF,$EE,$55,$55,$FF,$AA,$00,$FF,$AB,$AA
        BYTE $60,$60,$F0,$F0,$00,$FC,$AC,$FD,$2A,$1A,$1A,$29,$37,$3F,$2B,$2A
        BYTE $AA,$AA,$AA,$EB,$AA,$FF,$BB,$AA
prop5_map:
        BYTE $20,$C0,$C1,$C1,$C2,$20
        BYTE $20,$C3,$C4,$C4,$C5,$20
        BYTE $C6,$C4,$C7,$C7,$C4,$C8
        BYTE $C9,$CA,$CB,$CC,$CC,$CD
        BYTE $C9,$CE,$CF,$CF,$CF,$D0
        BYTE $D1,$D2,$D2,$D2,$D2,$D2
prop5_cram:
        BYTE $08,$09,$09,$09,$09,$08
        BYTE $08,$0F,$0D,$0D,$0D,$08
        BYTE $01,$0F,$0F,$0F,$0F,$0F
        BYTE $09,$09,$09,$09,$09,$09
        BYTE $0F,$0F,$09,$09,$09,$0F
        BYTE $09,$09,$09,$09,$09,$09
prop5_tops:
        BYTE $00,$00,$00,$00,$00,$00,$06,$00,$01,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00
prop6_chars:   ; amiga500: 19/27 chars, 6x6
        BYTE $0A,$0F,$2F,$3F,$3F,$2A,$29,$2A,$AA,$FF,$FF,$FF,$FF,$AA,$55,$AA
        BYTE $80,$C0,$E0,$F0,$F0,$A0,$A0,$A0,$37,$37,$37,$35,$3F,$3F,$3F,$17
        BYTE $FF,$FF,$FF,$55,$FF,$FF,$FF,$FF,$A0,$A0,$A0,$E0,$E0,$A0,$A0,$A0
        BYTE $00,$00,$00,$0B,$0F,$0A,$0F,$2A,$55,$00,$00,$FF,$FF,$AA,$FF,$AA
        BYTE $00,$00,$00,$80,$C0,$C0,$C0,$E0,$1F,$1F,$3F,$3F,$24,$3B,$63,$7F
        BYTE $FF,$FF,$FF,$AA,$AA,$EE,$AA,$FF,$FF,$FF,$FF,$BF,$AF,$AE,$AA,$EF
        BYTE $FF,$FF,$FF,$FF,$FF,$BA,$AA,$FE,$E0,$E0,$F0,$F0,$F0,$50,$18,$F8
        BYTE $AB,$AB,$AA,$EA,$EA,$FF,$FF,$AA,$BB,$EF,$AA,$FE,$AA,$FF,$FF,$AA
        BYTE $EF,$AB,$AB,$AA,$AF,$FF,$FF,$AA,$FA,$FA,$FA,$BF,$FA,$FF,$FF,$AA
        BYTE $A8,$E8,$A8,$AC,$AC,$FC,$FC,$A8
prop6_map:
        BYTE $20,$C0,$C1,$C1,$C2,$20
        BYTE $20,$C3,$C4,$C4,$C5,$20
        BYTE $20,$C3,$C4,$C4,$C5,$20
        BYTE $C6,$C7,$C7,$C7,$C7,$C8
        BYTE $C9,$CA,$CA,$CB,$CC,$CD
        BYTE $CE,$CF,$CF,$D0,$D1,$D2
prop6_cram:
        BYTE $08,$09,$09,$09,$09,$08
        BYTE $08,$0E,$0E,$0E,$0B,$08
        BYTE $08,$0B,$0B,$0B,$09,$08
        BYTE $09,$09,$09,$09,$09,$01
        BYTE $01,$09,$09,$09,$09,$01
        BYTE $09,$09,$09,$09,$09,$09
prop6_tops:
        BYTE $00,$00,$00,$00,$00,$00,$03,$00,$03,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00
prop7_chars:   ; macintosh: 16/21 chars, 4x6
        BYTE $00,$00,$00,$03,$0B,$0B,$0F,$0F,$00,$00,$00,$F0,$FF,$FF,$FF,$FF
        BYTE $00,$00,$00,$0F,$FF,$FF,$FF,$FF,$00,$00,$00,$C0,$E0,$E0,$F0,$F0
        BYTE $0F,$0E,$0E,$0E,$0E,$0E,$0E,$0F,$FF,$AA,$00,$55,$55,$FF,$FF,$FF
        BYTE $F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $0F,$0F,$0F,$0F,$0F,$0F,$0F,$0E,$FF,$FF,$FF,$FF,$FE,$40,$FE,$FF
        BYTE $0F,$0F,$0F,$06,$06,$00,$3F,$BF,$FF,$FF,$FF,$AA,$BD,$00,$FF,$FF
        BYTE $F0,$F0,$F0,$90,$90,$00,$FC,$FE,$FF,$FF,$FF,$EF,$FA,$FF,$FF,$AA
        BYTE $FF,$FF,$FF,$FF,$AA,$FF,$FF,$AA,$FF,$EF,$FF,$FB,$AF,$FF,$FF,$AA
prop7_map:
        BYTE $C0,$C1,$C2,$C3
        BYTE $C4,$C5,$C5,$C6
        BYTE $C4,$C7,$C7,$C6
        BYTE $C8,$C7,$C9,$C6
        BYTE $CA,$CB,$CB,$CC
        BYTE $CD,$CE,$CE,$CF
prop7_cram:
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0B,$0B,$0F
        BYTE $0F,$0B,$0B,$0F
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F
prop7_tops:
        BYTE $03,$03,$03,$03,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
prop8_chars:   ; ibmat: 20/33 chars, 6x6
        BYTE $00,$00,$00,$01,$01,$01,$01,$01,$6A,$AE,$AA,$EE,$BB,$AA,$55,$AA
        BYTE $90,$E0,$A0,$A4,$A4,$A4,$64,$64,$01,$01,$01,$01,$01,$01,$01,$01
        BYTE $90,$85,$96,$99,$95,$95,$95,$95,$01,$51,$55,$55,$55,$55,$55,$55
        BYTE $01,$01,$2A,$2E,$2A,$2E,$2A,$AE,$95,$95,$85,$90,$AA,$EE,$AA,$95
        BYTE $57,$57,$53,$00,$AA,$AA,$AA,$FF,$A4,$64,$6A,$AA,$AA,$AE,$BA,$6A
        BYTE $00,$00,$80,$80,$80,$80,$80,$E0,$AA,$EE,$BB,$EE,$BB,$EE,$BB,$EE
        BYTE $AA,$EE,$BF,$EA,$BA,$E9,$BA,$E9,$AA,$EE,$FF,$AA,$AA,$56,$AA,$99
        BYTE $90,$D0,$A0,$A0,$A0,$E0,$A0,$A0,$AA,$AA,$AA,$AA,$80,$3F,$26,$2A
        BYTE $AA,$AA,$AA,$AA,$00,$FF,$AA,$EA,$A0,$A0,$A0,$A0,$20,$C0,$80,$80
        BYTE $66,$6B,$56,$9A,$D6,$FF,$BB,$AA,$AA,$EE,$AA,$EE,$AA,$FF,$BB,$AA
prop8_map:
        BYTE $C0,$C1,$C1,$C1,$C2,$20
        BYTE $C3,$C4,$C5,$C5,$C2,$20
        BYTE $C6,$C7,$C8,$C8,$C9,$CA
        BYTE $CB,$CB,$CB,$CC,$CD,$CE
        BYTE $CF,$D0,$D0,$D0,$D0,$D1
        BYTE $D2,$D3,$D3,$D3,$D3,$CE
prop8_cram:
        BYTE $01,$09,$09,$09,$09,$08
        BYTE $01,$08,$08,$08,$09,$08
        BYTE $09,$09,$0D,$0D,$09,$09
        BYTE $09,$09,$09,$09,$09,$09
        BYTE $09,$09,$09,$09,$09,$09
        BYTE $09,$09,$09,$09,$09,$09
prop8_tops:
        BYTE $03,$00,$00,$00,$00,$00,$00,$00,$00,$00,$02,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00
prop9_chars:   ; clone286: 19/29 chars, 6x6
        BYTE $0A,$1E,$2B,$3F,$3A,$2A,$28,$25,$AA,$EE,$BB,$FF,$AA,$AA,$00,$55
        BYTE $80,$D0,$A0,$F0,$B0,$A0,$A0,$A0,$25,$25,$25,$25,$25,$25,$25,$25
        BYTE $55,$55,$55,$55,$55,$55,$55,$55,$70,$70,$70,$70,$70,$70,$70,$70
        BYTE $00,$00,$00,$01,$01,$01,$03,$03,$28,$AF,$BB,$EA,$AA,$EA,$AA,$ED
        BYTE $00,$FF,$BB,$AE,$A6,$A9,$AA,$99,$A0,$E8,$B8,$AD,$A9,$AD,$AA,$EE
        BYTE $03,$07,$07,$07,$07,$07,$07,$07,$BB,$FF,$BB,$EA,$AB,$EE,$AB,$EA
        BYTE $BA,$FF,$BB,$AA,$AA,$55,$AA,$AA,$00,$80,$80,$80,$80,$80,$80,$80
        BYTE $06,$06,$06,$0A,$00,$3F,$2A,$2E,$AA,$EE,$AA,$AA,$00,$FF,$AA,$AE
        BYTE $80,$80,$80,$80,$00,$F0,$F0,$F0,$AA,$AE,$AA,$AE,$AA,$FF,$BB,$AA
        BYTE $A8,$E4,$64,$D8,$9C,$FC,$B8,$A8
prop9_map:
        BYTE $20,$C0,$C1,$C1,$C2,$20
        BYTE $20,$C3,$C4,$C4,$C5,$20
        BYTE $C6,$C7,$C8,$C8,$C9,$20
        BYTE $CA,$CB,$CB,$CC,$CC,$CD
        BYTE $CE,$CF,$CF,$CF,$CF,$D0
        BYTE $D1,$D1,$D1,$D1,$D1,$D2
prop9_cram:
        BYTE $08,$09,$09,$09,$09,$08
        BYTE $08,$08,$08,$08,$01,$08
        BYTE $01,$09,$09,$09,$09,$08
        BYTE $01,$09,$09,$09,$09,$01
        BYTE $09,$09,$09,$09,$09,$01
        BYTE $09,$09,$09,$09,$09,$09
prop9_tops:
        BYTE $00,$00,$00,$00,$00,$00,$03,$00,$00,$00,$00,$00,$00,$01,$00,$00
        BYTE $00,$00,$00
prop10_chars:   ; floppy525: 11/11 chars, 4x3
        BYTE $00,$00,$00,$00,$3F,$7F,$6A,$7F,$00,$00,$00,$00,$FF,$FF,$AA,$FF
        BYTE $00,$00,$00,$00,$FC,$FE,$AA,$FE,$BB,$7F,$65,$60,$61,$61,$61,$61
        BYTE $BB,$FF,$55,$00,$55,$05,$00,$01,$BB,$FF,$55,$00,$55,$50,$00,$40
        BYTE $BA,$FE,$5A,$0A,$4A,$4A,$4A,$4A,$61,$61,$60,$64,$7F,$BF,$6A,$15
        BYTE $02,$55,$00,$C5,$AA,$AA,$AA,$55,$80,$55,$00,$00,$FF,$FF,$AA,$55
        BYTE $4A,$4A,$0A,$0A,$FE,$FD,$A9,$54
prop10_map:
        BYTE $C0,$C1,$C1,$C2
        BYTE $C3,$C4,$C5,$C6
        BYTE $C7,$C8,$C9,$CA
prop10_cram:
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0D,$0F,$0F
prop10_tops:
        BYTE $04,$04,$04,$00,$00,$00,$00,$00,$00,$00,$00
prop11_chars:   ; cassette: 11/11 chars, 4x3
        BYTE $00,$00,$00,$00,$3F,$7F,$7A,$75,$00,$00,$00,$00,$FF,$FF,$AA,$55
        BYTE $00,$00,$00,$00,$F0,$F8,$B8,$78,$74,$75,$75,$75,$75,$75,$74,$75
        BYTE $00,$55,$20,$8F,$20,$55,$00,$55,$00,$55,$21,$C8,$21,$55,$00,$55
        BYTE $78,$78,$78,$78,$78,$78,$78,$78,$6A,$60,$6F,$6F,$60,$AA,$6A,$1D
        BYTE $FF,$00,$99,$99,$00,$FF,$AA,$55,$C8,$00,$99,$99,$00,$FF,$AA,$55
        BYTE $F8,$18,$A8,$A8,$18,$F4,$A4,$50
prop11_map:
        BYTE $C0,$C1,$C1,$C2
        BYTE $C3,$C4,$C5,$C6
        BYTE $C7,$C8,$C9,$CA
prop11_cram:
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0A,$0A,$0F
        BYTE $0A,$0F,$0F,$0F
prop11_tops:
        BYTE $04,$04,$04,$00,$00,$00,$00,$00,$00,$00,$00
prop15_chars:   ; diskbox: 12/12 chars, 5x3
        BYTE $00,$00,$00,$6A,$6A,$7F,$7E,$6A,$00,$00,$00,$A9,$A9,$FD,$AD,$A9
        BYTE $00,$00,$01,$01,$01,$01,$01,$01,$7F,$45,$FF,$FF,$BB,$EE,$BF,$F7
        BYTE $FD,$55,$FF,$FF,$BB,$EE,$BF,$F6,$00,$00,$C0,$C0,$C0,$C0,$C7,$CF
        BYTE $00,$00,$00,$00,$00,$00,$F0,$F8,$01,$01,$01,$01,$02,$01,$00,$00
        BYTE $BF,$EF,$BB,$EE,$FF,$AA,$55,$00,$BF,$FE,$BB,$EE,$FF,$AA,$55,$00
        BYTE $CF,$CF,$CF,$CF,$8F,$8F,$0A,$01,$B8,$F8,$B8,$F8,$B8,$F4,$A4,$50
prop15_map:
        BYTE $20,$C0,$C1,$20,$20
        BYTE $C2,$C3,$C4,$C5,$C6
        BYTE $C7,$C8,$C9,$CA,$CB
prop15_cram:
        BYTE $08,$0A,$0A,$08,$08
        BYTE $08,$0F,$0F,$0F,$0F
        BYTE $08,$0F,$0F,$0F,$0F
prop15_tops:
        BYTE $02,$02,$02,$00,$00,$00,$03,$00,$00,$00,$00,$00
intro4_chars:   ; cpu_80286: 13/13 chars, 4x4
        BYTE $2F,$5F,$A5,$99,$D6,$59,$D6,$59,$FF,$FF,$55,$99,$66,$99,$55,$FF
        BYTE $F8,$F5,$55,$99,$67,$99,$67,$59,$D6,$57,$D7,$57,$D7,$57,$D7,$57
        BYTE $FF,$FF,$FF,$FE,$FA,$FE,$FF,$FE,$FF,$FF,$AF,$EF,$AF,$EF,$FF,$FF
        BYTE $67,$59,$67,$59,$67,$59,$67,$59,$D7,$57,$D7,$57,$D7,$57,$D7,$57
        BYTE $FA,$FF,$FB,$FF,$FF,$FF,$FF,$EE,$BF,$FF,$AF,$FF,$FF,$FF,$FF,$EE
        BYTE $D7,$5D,$DD,$55,$65,$5F,$1F,$00,$55,$99,$66,$99,$55,$FF,$FF,$00
        BYTE $67,$99,$67,$99,$55,$F5,$F4,$00
intro4_map:
        BYTE $C0,$C1,$C1,$C2
        BYTE $C3,$C4,$C5,$C6
        BYTE $C7,$C8,$C9,$C6
        BYTE $CA,$CB,$CB,$CC
intro4_cram:
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F
        BYTE $0F,$0F,$0F,$0F
intro4_text:   ; INTEL 80286  10 MHZ  1982
        BYTE $0C,$06,$07,$09,$0E,$14,$05,$0C,$20,$38,$30,$32,$38,$36,$20,$20
        BYTE $31,$30,$20,$0D,$08,$1A,$20,$20,$31,$39,$38,$32,$00,$0D,$04,$03
        BYTE $10,$12,$0F,$14,$05,$03,$14,$05,$04,$20,$0D,$0F,$04,$05,$20,$01
        BYTE $14,$20,$31,$36,$2D,$02,$09,$14,$20,$13,$10,$05,$05,$04,$00,$0E
        BYTE $05,$03,$09,$02,$0D,$20,$10,$03,$20,$01,$14,$2C,$20,$32,$38,$36
        BYTE $20,$03,$0C,$0F,$0E,$05,$13,$2C,$20,$0F,$13,$2F,$32,$00,$FF
prop_cols:   BYTE 7,8,4,7,6,6,6,4,6,6,4,4,3,5,5,5
prop_rows:   BYTE 6,6,6,6,6,6,6,6,6,6,3,3,4,4,3,3
prop_nchars: BYTE 20,20,16,19,20,19,19,16,20,19,11,11,8,12,12,12
prop_chars_lo: BYTE <prop0_chars,<prop1_chars,<prop2_chars,<prop3_chars,<prop4_chars,<prop5_chars,<prop6_chars,<prop7_chars,<prop8_chars,<prop9_chars,<prop10_chars,<prop11_chars,<prop12_chars,<prop13_chars,<prop14_chars,<prop15_chars
prop_chars_hi: BYTE >prop0_chars,>prop1_chars,>prop2_chars,>prop3_chars,>prop4_chars,>prop5_chars,>prop6_chars,>prop7_chars,>prop8_chars,>prop9_chars,>prop10_chars,>prop11_chars,>prop12_chars,>prop13_chars,>prop14_chars,>prop15_chars
prop_map_lo: BYTE <prop0_map,<prop1_map,<prop2_map,<prop3_map,<prop4_map,<prop5_map,<prop6_map,<prop7_map,<prop8_map,<prop9_map,<prop10_map,<prop11_map,<prop12_map,<prop13_map,<prop14_map,<prop15_map
prop_map_hi: BYTE >prop0_map,>prop1_map,>prop2_map,>prop3_map,>prop4_map,>prop5_map,>prop6_map,>prop7_map,>prop8_map,>prop9_map,>prop10_map,>prop11_map,>prop12_map,>prop13_map,>prop14_map,>prop15_map
prop_cram_lo: BYTE <prop0_cram,<prop1_cram,<prop2_cram,<prop3_cram,<prop4_cram,<prop5_cram,<prop6_cram,<prop7_cram,<prop8_cram,<prop9_cram,<prop10_cram,<prop11_cram,<prop12_cram,<prop13_cram,<prop14_cram,<prop15_cram
prop_cram_hi: BYTE >prop0_cram,>prop1_cram,>prop2_cram,>prop3_cram,>prop4_cram,>prop5_cram,>prop6_cram,>prop7_cram,>prop8_cram,>prop9_cram,>prop10_cram,>prop11_cram,>prop12_cram,>prop13_cram,>prop14_cram,>prop15_cram
prop_tops_lo: BYTE <prop0_tops,<prop1_tops,<prop2_tops,<prop3_tops,<prop4_tops,<prop5_tops,<prop6_tops,<prop7_tops,<prop8_tops,<prop9_tops,<prop10_tops,<prop11_tops,<prop12_tops,<prop13_tops,<prop14_tops,<prop15_tops
prop_tops_hi: BYTE >prop0_tops,>prop1_tops,>prop2_tops,>prop3_tops,>prop4_tops,>prop5_tops,>prop6_tops,>prop7_tops,>prop8_tops,>prop9_tops,>prop10_tops,>prop11_tops,>prop12_tops,>prop13_tops,>prop14_tops,>prop15_tops
intro_cols:   BYTE 6,6,6,8,4
intro_rows:   BYTE 4,4,4,4,4
intro_nchars: BYTE 15,15,15,15,13
intro_chars_lo: BYTE <intro0_chars,<intro1_chars,<intro2_chars,<intro3_chars,<intro4_chars
intro_chars_hi: BYTE >intro0_chars,>intro1_chars,>intro2_chars,>intro3_chars,>intro4_chars
intro_map_lo: BYTE <intro0_map,<intro1_map,<intro2_map,<intro3_map,<intro4_map
intro_map_hi: BYTE >intro0_map,>intro1_map,>intro2_map,>intro3_map,>intro4_map
intro_cram_lo: BYTE <intro0_cram,<intro1_cram,<intro2_cram,<intro3_cram,<intro4_cram
intro_cram_hi: BYTE >intro0_cram,>intro1_cram,>intro2_cram,>intro3_cram,>intro4_cram
intro_text_lo: BYTE <intro0_text,<intro1_text,<intro2_text,<intro3_text,<intro4_text
intro_text_hi: BYTE >intro0_text,>intro1_text,>intro2_text,>intro3_text,>intro4_text
; ---- the bosses: characters, map, colour RAM, colours and eye/guns
boss0_chars:   ; MCS6502: 49 chars (8 anim), 14x9
        BYTE $00,$34,$24,$24,$24,$24,$24,$24,$00,$0B,$09,$09,$09,$09,$24,$24
        BYTE $00,$00,$00,$00,$34,$24,$24,$24,$00,$D0,$90,$90,$90,$94,$24,$24
        BYTE $24,$24,$24,$24,$00,$00,$00,$00,$24,$24,$94,$90,$90,$90,$90,$00
        BYTE $24,$24,$24,$24,$24,$24,$34,$00,$24,$24,$09,$09,$09,$09,$0A,$00
        BYTE $00,$02,$01,$01,$01,$01,$01,$01,$00,$AA,$AA,$00,$00,$00,$00,$00
        BYTE $00,$80,$80,$80,$80,$80,$80,$80,$01,$01,$01,$01,$01,$01,$01,$01
        BYTE $00,$00,$00,$00,$0C,$0F,$0C,$0C,$00,$00,$00,$00,$0C,$3C,$CC,$0C
        BYTE $00,$00,$00,$00,$30,$CC,$CC,$CC,$00,$00,$00,$00,$3C,$C0,$30,$0C
        BYTE $80,$80,$80,$80,$80,$80,$80,$80,$01,$01,$01,$01,$01,$01,$01,$00
        BYTE $00,$00,$3F,$20,$20,$20,$20,$20,$00,$00,$FF,$00,$00,$00,$00,$00
        BYTE $00,$00,$FF,$01,$01,$01,$01,$01,$0C,$00,$00,$00,$00,$00,$00,$00
        BYTE $30,$00,$00,$00,$00,$00,$00,$00,$F0,$00,$00,$00,$00,$00,$00,$00
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$0C,$0F,$0C,$0C,$0C,$00,$00,$00
        BYTE $0C,$3C,$CC,$0C,$0C,$00,$00,$00,$3C,$C0,$C0,$C0,$3C,$00,$00,$00
        BYTE $3C,$C0,$30,$0C,$F0,$00,$00,$00,$3C,$C0,$FC,$CC,$FC,$00,$00,$00
        BYTE $FC,$C0,$F0,$0C,$F0,$00,$00,$00,$FC,$CC,$CC,$CC,$FC,$00,$00,$00
        BYTE $F0,$0C,$30,$C0,$FC,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01
        BYTE $20,$20,$20,$20,$20,$15,$00,$00,$00,$00,$00,$00,$00,$55,$00,$00
        BYTE $01,$01,$01,$01,$01,$55,$00,$00,$00,$00,$00,$00,$00,$00,$08,$00
        BYTE $00,$00,$00,$00,$00,$08,$02,$A0,$00,$00,$00,$00,$00,$0A,$0A,$0A
        BYTE $00,$00,$00,$00,$00,$AA,$A2,$A0,$00,$00,$00,$00,$00,$00,$3C,$3C
        BYTE $00,$0A,$00,$00,$00,$00,$00,$00,$08,$0A,$00,$00,$00,$00,$00,$00
        BYTE $0A,$0A,$00,$00,$00,$00,$00,$00,$A8,$AA,$00,$00,$00,$00,$00,$00
        BYTE $01,$01,$01,$01,$01,$01,$00,$00,$00,$00,$00,$00,$00,$AA,$00,$00
        BYTE $80,$80,$80,$80,$80,$80,$00,$00
boss0_map:
        BYTE $20,$82,$83,$84,$85,$82,$83,$84,$85,$82,$83,$84,$85,$20
        BYTE $8A,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8C
        BYTE $8D,$20,$20,$20,$20,$20,$20,$8E,$8F,$90,$91,$20,$20,$92
        BYTE $93,$20,$94,$95,$96,$20,$20,$97,$97,$98,$99,$20,$20,$92
        BYTE $20,$20,$9A,$20,$8D,$9B,$9C,$9D,$9E,$9F,$A0,$A1,$A2,$92
        BYTE $A3,$20,$A4,$A5,$A6,$20,$20,$A7,$A8,$A9,$AA,$20,$20,$92
        BYTE $8D,$AB,$20,$20,$20,$20,$20,$AC,$AD,$AE,$AF,$20,$20,$92
        BYTE $B0,$B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1,$B2
        BYTE $20,$86,$87,$88,$89,$86,$87,$88,$89,$86,$87,$88,$89,$20
boss0_cram:
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$09,$09,$09,$09,$08,$08,$08
        BYTE $08,$08,$09,$09,$09,$08,$08,$09,$09,$09,$09,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$09,$09,$09,$09,$09,$09,$09,$09,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$09,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$08
boss0_solid_lo:
        BYTE $01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$00,$04,$04,$04,$04
        BYTE $00,$00,$02,$02,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$01,$00,$05,$00,$06,$05,$05,$05,$06,$01,$00,$00,$00,$00,$05
        BYTE $00
boss0_solid_hi:
        BYTE $07,$07,$07,$07,$06,$06,$06,$06,$07,$02,$07,$07,$07,$07,$07,$07
        BYTE $07,$06,$07,$02,$07,$00,$00,$00,$07,$04,$04,$04,$04,$04,$04,$04
        BYTE $04,$07,$05,$05,$05,$06,$07,$07,$07,$07,$01,$01,$01,$01,$05,$05
        BYTE $05
boss1_chars:   ; Z80A CPU: 50 chars (8 anim), 12x11
        BYTE $00,$00,$00,$EA,$55,$00,$00,$00,$00,$00,$00,$B0,$50,$00,$00,$00
        BYTE $00,$00,$00,$0A,$01,$A8,$D4,$00,$00,$2B,$15,$A0,$50,$00,$00,$00
        BYTE $00,$00,$00,$0E,$05,$00,$00,$00,$00,$00,$00,$AB,$55,$00,$00,$00
        BYTE $00,$E8,$54,$0A,$05,$00,$00,$00,$00,$00,$00,$A0,$40,$2A,$17,$00
        BYTE $00,$00,$00,$00,$00,$2A,$10,$10,$00,$00,$00,$00,$00,$AA,$00,$00
        BYTE $00,$00,$00,$00,$00,$A8,$08,$08,$10,$10,$10,$10,$10,$11,$10,$10
        BYTE $F0,$F0,$00,$00,$00,$55,$00,$00,$00,$00,$00,$00,$00,$55,$00,$00
        BYTE $08,$08,$08,$08,$08,$48,$08,$08,$10,$10,$10,$10,$10,$10,$10,$10
        BYTE $03,$00,$00,$03,$03,$00,$00,$00,$F3,$30,$C0,$00,$F3,$00,$00,$00
        BYTE $F3,$C3,$C3,$C3,$F3,$00,$00,$00,$00,$03,$03,$03,$F0,$00,$00,$00
        BYTE $C0,$33,$33,$33,$C0,$00,$00,$00,$F0,$00,$30,$30,$F0,$00,$00,$00
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$00,$00,$00,$00,$0F,$08,$08,$08
        BYTE $00,$00,$00,$00,$FF,$00,$00,$00,$00,$00,$00,$00,$F0,$10,$10,$10
        BYTE $08,$08,$08,$08,$08,$08,$08,$05,$00,$00,$00,$00,$00,$00,$00,$55
        BYTE $10,$10,$10,$10,$10,$10,$10,$50,$00,$00,$00,$00,$00,$00,$FC,$0C
        BYTE $00,$00,$00,$00,$00,$00,$FC,$CC,$00,$00,$00,$00,$00,$00,$30,$CC
        BYTE $30,$C0,$FC,$00,$00,$00,$00,$03,$FC,$CC,$FC,$00,$00,$00,$00,$CF
        BYTE $CC,$CC,$FC,$00,$00,$00,$00,$0C,$FC,$CC,$CC,$00,$00,$00,$00,$C0
        BYTE $0C,$0C,$0C,$03,$00,$00,$00,$28,$0C,$0F,$0C,$CC,$00,$00,$00,$28
        BYTE $CC,$0C,$0C,$0F,$00,$00,$00,$2A,$C0,$C0,$C0,$C0,$00,$00,$00,$A8
        BYTE $10,$10,$10,$10,$11,$10,$10,$10,$00,$00,$00,$00,$55,$00,$00,$00
        BYTE $28,$28,$08,$08,$55,$00,$00,$00,$28,$28,$28,$28,$55,$00,$00,$00
        BYTE $2A,$2A,$2A,$2A,$55,$00,$00,$00,$88,$80,$A0,$A8,$55,$00,$00,$00
        BYTE $08,$08,$08,$08,$48,$08,$08,$08,$10,$10,$02,$00,$00,$00,$00,$00
        BYTE $00,$00,$AA,$00,$00,$00,$00,$00,$08,$08,$80,$00,$00,$00,$00,$00
boss1_map:
        BYTE $20,$8A,$8B,$8B,$8B,$20,$20,$8B,$8B,$8B,$8C,$20
        BYTE $82,$8D,$8E,$8F,$8F,$8F,$8F,$8F,$8F,$8F,$90,$83
        BYTE $84,$91,$20,$92,$93,$94,$95,$96,$97,$20,$98,$85
        BYTE $86,$91,$20,$20,$99,$9A,$9A,$9B,$20,$20,$98,$87
        BYTE $88,$91,$20,$20,$98,$20,$20,$91,$20,$20,$98,$89
        BYTE $82,$91,$20,$20,$9C,$9D,$9D,$9E,$20,$20,$98,$83
        BYTE $84,$91,$20,$20,$9F,$A0,$A0,$A1,$20,$20,$98,$85
        BYTE $86,$91,$20,$20,$A2,$A3,$A4,$A5,$20,$20,$98,$87
        BYTE $88,$91,$20,$20,$A6,$A7,$A8,$A9,$20,$20,$98,$89
        BYTE $82,$AA,$AB,$AB,$AC,$AD,$AE,$AF,$AB,$AB,$B0,$83
        BYTE $20,$B1,$B2,$B2,$B2,$B2,$B2,$B2,$B2,$B2,$B3,$20
boss1_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $09,$08,$09,$08,$08,$08,$08,$08,$08,$08,$08,$0B
        BYTE $09,$08,$08,$09,$09,$09,$09,$09,$09,$08,$08,$0B
        BYTE $09,$08,$08,$08,$09,$09,$09,$09,$08,$08,$08,$0B
        BYTE $09,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0B
        BYTE $09,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0B
        BYTE $09,$08,$08,$08,$09,$09,$09,$09,$08,$08,$08,$0B
        BYTE $09,$08,$08,$08,$09,$09,$09,$09,$08,$08,$08,$0B
        BYTE $09,$08,$08,$08,$09,$09,$09,$09,$08,$08,$08,$0B
        BYTE $09,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0B
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
boss1_solid_lo:
        BYTE $01,$01,$01,$01,$01,$01,$01,$01,$05,$05,$05,$00,$00,$05,$00,$00
        BYTE $00,$00,$00,$01,$00,$00,$00,$04,$04,$04,$00,$07,$00,$06,$06,$06
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$04,$00,$00,$00,$00,$00,$00
        BYTE $02,$00
boss1_solid_hi:
        BYTE $06,$06,$06,$06,$06,$06,$06,$06,$07,$05,$07,$07,$05,$05,$07,$07
        BYTE $04,$04,$04,$04,$04,$04,$07,$07,$04,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$04,$04,$04,$04,$04,$07,$02
        BYTE $02,$02
boss2_chars:   ; I8088: 66 chars (8 anim), 14x9
        BYTE $00,$38,$18,$18,$18,$18,$18,$18,$00,$07,$06,$06,$06,$06,$18,$18
        BYTE $00,$00,$00,$00,$38,$18,$18,$18,$00,$E0,$60,$60,$60,$68,$18,$18
        BYTE $28,$28,$28,$18,$00,$00,$00,$00,$28,$28,$A8,$A0,$A0,$A0,$60,$00
        BYTE $28,$28,$28,$28,$28,$28,$38,$00,$28,$28,$0A,$0A,$0A,$0A,$09,$00
        BYTE $00,$01,$03,$03,$03,$03,$03,$03,$00,$55,$FF,$D5,$D5,$FF,$FF,$FF
        BYTE $00,$55,$FF,$55,$55,$FF,$FF,$FF,$00,$55,$FF,$57,$57,$FF,$FF,$FF
        BYTE $00,$40,$C0,$C0,$C0,$C0,$C0,$C0,$03,$03,$03,$03,$03,$03,$03,$03
        BYTE $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FC,$FC,$FC,$FC,$FC,$FC,$FC
        BYTE $FF,$00,$FF,$80,$80,$81,$80,$80,$FF,$00,$FF,$00,$00,$51,$41,$41
        BYTE $FF,$00,$FF,$00,$00,$04,$44,$14,$FF,$00,$FF,$00,$00,$54,$10,$10
        BYTE $FF,$00,$FF,$00,$00,$54,$40,$50,$FF,$00,$FF,$00,$00,$40,$40,$40
        BYTE $FF,$0F,$CF,$0F,$0F,$0F,$0F,$0F,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        BYTE $03,$03,$03,$03,$03,$03,$03,$00,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$3F
        BYTE $AA,$00,$3F,$10,$10,$10,$10,$10,$AA,$00,$FF,$00,$00,$00,$00,$00
        BYTE $AA,$00,$FF,$02,$02,$02,$02,$02,$FC,$3C,$3C,$3C,$3C,$3C,$3C,$3C
        BYTE $C0,$C1,$C0,$C0,$C0,$C0,$C0,$C0,$41,$51,$00,$00,$00,$00,$00,$00
        BYTE $04,$04,$00,$00,$00,$00,$00,$00,$10,$10,$00,$00,$00,$00,$00,$00
        BYTE $40,$54,$00,$00,$00,$00,$00,$00,$0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F
        BYTE $3F,$3F,$3F,$3F,$3F,$3F,$3F,$3F,$10,$10,$10,$10,$10,$10,$10,$10
        BYTE $3C,$3C,$3C,$3C,$3C,$3C,$3C,$3C,$80,$83,$80,$80,$80,$83,$80,$80
        BYTE $00,$F3,$C3,$C3,$C3,$F3,$00,$00,$00,$F3,$33,$F3,$33,$F3,$00,$00
        BYTE $00,$F3,$33,$33,$33,$F3,$00,$00,$00,$F0,$30,$F0,$30,$F0,$00,$00
        BYTE $00,$03,$03,$03,$03,$03,$03,$03,$3F,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $10,$10,$10,$10,$10,$2A,$00,$FF,$00,$00,$00,$00,$00,$AA,$00,$FF
        BYTE $02,$02,$02,$02,$02,$AA,$00,$FF,$3C,$3C,$3C,$3C,$3C,$3C,$3C,$FC
        BYTE $00,$00,$00,$00,$00,$50,$50,$50,$00,$00,$00,$00,$00,$55,$11,$00
        BYTE $00,$00,$00,$00,$00,$55,$55,$55,$00,$00,$00,$00,$00,$50,$10,$00
        BYTE $FC,$FC,$FC,$FC,$FC,$FC,$FC,$FF,$80,$80,$80,$80,$80,$00,$00,$FF
        BYTE $10,$10,$00,$00,$00,$00,$00,$FF,$00,$00,$00,$00,$00,$00,$00,$FF
        BYTE $55,$55,$00,$00,$00,$00,$00,$FF,$40,$50,$00,$00,$00,$00,$00,$FF
        BYTE $0F,$0F,$0F,$0F,$0F,$0F,$0F,$FF,$02,$02,$02,$02,$02,$02,$03,$00
        BYTE $FF,$FF,$FF,$EA,$EA,$FF,$FF,$00,$FF,$FF,$FF,$AA,$AA,$FF,$FF,$00
        BYTE $FF,$FF,$FF,$AB,$AB,$FF,$FF,$00,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$00
boss2_map:
        BYTE $20,$82,$83,$84,$85,$82,$83,$84,$85,$82,$83,$84,$85,$20
        BYTE $8A,$8B,$8C,$8C,$8C,$8C,$8C,$8C,$8C,$8C,$8C,$8C,$8D,$8E
        BYTE $8F,$90,$90,$90,$90,$91,$92,$93,$94,$95,$96,$97,$98,$99
        BYTE $9A,$9B,$9C,$9D,$9E,$9F,$A0,$A1,$A2,$A3,$A4,$A4,$A5,$99
        BYTE $20,$A6,$A7,$20,$8F,$A8,$A9,$AA,$AB,$AC,$AB,$AD,$A5,$99
        BYTE $AE,$AF,$B0,$B1,$B2,$B3,$99,$B4,$B5,$B6,$B7,$20,$A5,$99
        BYTE $8F,$90,$90,$90,$90,$B8,$B9,$BA,$BB,$BC,$BD,$BB,$BE,$99
        BYTE $BF,$C0,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C2,$C3
        BYTE $20,$86,$87,$88,$89,$86,$87,$88,$89,$86,$87,$88,$89,$20
boss2_cram:
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$08
        BYTE $0A,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0E
        BYTE $0A,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0E
        BYTE $0A,$0C,$09,$09,$09,$0C,$0A,$08,$08,$08,$08,$08,$0C,$0E
        BYTE $08,$0C,$08,$08,$0A,$0C,$09,$09,$09,$09,$09,$09,$0C,$0E
        BYTE $0A,$0C,$0C,$0C,$0C,$0C,$0A,$08,$08,$08,$08,$08,$0C,$0E
        BYTE $0A,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0E
        BYTE $0E,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,$0E
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$08
boss2_solid_lo:
        BYTE $01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$01,$01,$01,$01,$01,$00,$00,$05
        BYTE $00,$00,$05,$05,$05,$05,$00,$00,$00,$07,$00,$00,$00,$00,$00,$00
        BYTE $00,$00
boss2_solid_hi:
        BYTE $07,$07,$07,$07,$06,$06,$06,$06,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$06,$07,$07,$02,$07,$07,$07,$01
        BYTE $01,$01,$01,$07,$07,$07,$07,$07,$05,$05,$05,$05,$07,$07,$07,$07
        BYTE $07,$07,$07,$06,$07,$06,$07,$07,$07,$07,$07,$07,$07,$06,$06,$06
        BYTE $06,$06
boss3_chars:   ; MC68000P8: 41 chars (8 anim), 15x8
        BYTE $00,$C0,$80,$80,$8C,$88,$88,$88,$00,$3C,$28,$28,$28,$28,$28,$28
        BYTE $00,$0C,$08,$08,$C8,$88,$88,$88,$00,$C3,$82,$82,$82,$82,$82,$82
        BYTE $14,$14,$14,$14,$14,$14,$3C,$00,$44,$44,$44,$C4,$04,$04,$0C,$00
        BYTE $41,$41,$41,$41,$41,$41,$C3,$00,$44,$44,$44,$4C,$40,$40,$C0,$00
        BYTE $00,$01,$03,$03,$03,$03,$03,$03,$00,$55,$55,$00,$00,$00,$00,$00
        BYTE $00,$55,$55,$00,$00,$00,$2A,$80,$00,$55,$55,$00,$00,$00,$A0,$08
        BYTE $00,$40,$40,$40,$40,$40,$40,$40,$03,$03,$03,$03,$03,$03,$03,$03
        BYTE $00,$00,$00,$00,$00,$00,$3F,$20,$00,$00,$00,$00,$00,$00,$FF,$00
        BYTE $00,$00,$00,$00,$00,$00,$FF,$01,$BC,$B3,$B0,$80,$2A,$00,$00,$00
        BYTE $F8,$38,$38,$08,$A0,$00,$00,$00,$40,$40,$40,$40,$40,$40,$40,$40
        BYTE $03,$03,$03,$00,$00,$00,$00,$00,$20,$20,$20,$20,$20,$20,$20,$20
        BYTE $01,$01,$01,$01,$01,$01,$01,$01,$00,$0F,$30,$3F,$33,$3F,$00,$00
        BYTE $00,$3F,$33,$3F,$33,$3F,$00,$00,$00,$3F,$33,$33,$33,$3F,$00,$00
        BYTE $00,$00,$00,$00,$00,$03,$03,$03,$00,$00,$00,$00,$00,$28,$2A,$2A
        BYTE $00,$00,$00,$00,$00,$8A,$22,$2A,$00,$00,$00,$00,$00,$AA,$AA,$AA
        BYTE $00,$00,$00,$00,$00,$28,$A8,$28,$20,$15,$00,$00,$00,$00,$00,$00
        BYTE $00,$55,$00,$00,$00,$00,$00,$00,$01,$55,$00,$00,$00,$00,$00,$00
        BYTE $2A,$28,$00,$00,$00,$00,$00,$00,$2A,$AA,$00,$00,$00,$00,$00,$00
        BYTE $AA,$AA,$00,$00,$00,$00,$00,$00,$28,$28,$00,$00,$00,$00,$00,$00
        BYTE $03,$03,$03,$03,$03,$03,$00,$00,$00,$00,$00,$00,$00,$55,$00,$00
        BYTE $40,$40,$40,$40,$40,$40,$00,$00
boss3_map:
        BYTE $20,$82,$83,$84,$85,$82,$83,$84,$85,$82,$83,$84,$85,$82,$20
        BYTE $8A,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8B,$8C,$8D,$8B,$8B,$8B,$8E
        BYTE $8F,$20,$90,$91,$92,$20,$20,$20,$20,$93,$94,$20,$20,$20,$95
        BYTE $96,$20,$97,$20,$98,$20,$20,$99,$9A,$9B,$9B,$9B,$20,$20,$95
        BYTE $9C,$20,$97,$20,$98,$20,$20,$9D,$9E,$9F,$9F,$A0,$20,$20,$95
        BYTE $8F,$20,$A1,$A2,$A3,$20,$20,$A4,$A5,$A6,$A6,$A7,$20,$20,$95
        BYTE $A8,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$A9,$AA
        BYTE $20,$86,$87,$88,$89,$86,$87,$88,$89,$86,$87,$88,$89,$86,$20
boss3_cram:
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$08
        BYTE $0A,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $0A,$08,$09,$09,$09,$08,$08,$08,$08,$09,$09,$08,$08,$08,$08
        BYTE $0A,$08,$08,$08,$08,$08,$08,$09,$09,$09,$09,$09,$08,$08,$08
        BYTE $0A,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $0A,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $0A,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$08
boss3_solid_lo:
        BYTE $01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$00,$06,$06
        BYTE $06,$00,$00,$00,$00,$00,$00,$01,$01,$01,$05,$05,$05,$05,$05,$00
        BYTE $01,$00,$00,$00,$00,$00,$00,$05,$00
boss3_solid_hi:
        BYTE $07,$07,$07,$07,$06,$06,$06,$06,$07,$02,$07,$07,$07,$07,$07,$06
        BYTE $07,$04,$04,$07,$02,$07,$07,$05,$05,$05,$07,$07,$07,$07,$07,$01
        BYTE $01,$01,$01,$01,$01,$01,$05,$05,$05
boss4_chars:   ; 80286-10: 57 chars (16 anim), 13x10
        BYTE $00,$0A,$0B,$0B,$0B,$0B,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$2C,$2C
        BYTE $00,$B0,$B0,$B0,$B0,$BC,$2C,$2C,$00,$2C,$2C,$2C,$2C,$2C,$2C,$2C
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $2C,$2C,$BC,$B0,$B0,$B0,$B0,$00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00
        BYTE $2C,$2C,$0B,$0B,$0B,$0B,$0A,$00,$2C,$2C,$2C,$2C,$00,$00,$00,$00
        BYTE $00,$0A,$39,$35,$35,$35,$35,$35,$00,$FF,$55,$55,$55,$55,$55,$50
        BYTE $00,$FF,$55,$55,$55,$55,$55,$00,$00,$FF,$55,$55,$55,$55,$55,$05
        BYTE $00,$A8,$5C,$5C,$5C,$5C,$5C,$5C,$35,$35,$35,$35,$35,$35,$35,$35
        BYTE $53,$53,$53,$53,$53,$53,$53,$53,$FF,$FF,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $FF,$FF,$AA,$AA,$80,$A2,$A2,$A2,$FF,$FF,$AA,$AA,$8A,$82,$88,$8A
        BYTE $FF,$FF,$AA,$AA,$20,$28,$28,$28,$FF,$FF,$AA,$AA,$20,$A2,$A0,$A2
        BYTE $FF,$FF,$AA,$AA,$22,$A2,$A2,$A2,$85,$C5,$C5,$C5,$C5,$C5,$C5,$C5
        BYTE $5C,$5C,$5C,$5C,$5C,$5C,$5C,$5C,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $80,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$8A,$AA,$AA,$AA,$AA,$AA,$00,$3F
        BYTE $28,$AA,$AA,$AA,$AA,$AA,$00,$FF,$A0,$AA,$AA,$AA,$AA,$AA,$00,$FC
        BYTE $20,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$2A,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $C5,$C5,$C5,$C5,$C5,$C5,$C5,$C5,$30,$30,$30,$30,$30,$30,$30,$30
        BYTE $AA,$AA,$AA,$A8,$AA,$AA,$AA,$A8,$00,$00,$AA,$08,$2A,$2A,$28,$08
        BYTE $00,$00,$AA,$28,$88,$28,$A8,$08,$00,$00,$AA,$0A,$88,$08,$88,$08
        BYTE $AA,$AA,$AA,$0A,$AA,$0A,$8A,$0A,$53,$53,$53,$53,$53,$53,$53,$51
        BYTE $AA,$AA,$AA,$AA,$AA,$AA,$FF,$FF,$AA,$A8,$AA,$A8,$AA,$A8,$FF,$FF
        BYTE $AA,$8A,$AA,$AA,$AA,$88,$FF,$FF,$AA,$88,$AA,$88,$AA,$88,$FF,$FF
        BYTE $AA,$AA,$AA,$8A,$AA,$A8,$FF,$FF,$AA,$8A,$AA,$AA,$AA,$8A,$FF,$FF
        BYTE $35,$35,$35,$35,$35,$35,$15,$00,$50,$55,$55,$55,$55,$55,$FF,$00
        BYTE $00,$55,$55,$55,$55,$55,$FF,$00,$05,$55,$55,$55,$55,$55,$FF,$00
        BYTE $5C,$5C,$5C,$5C,$5C,$5C,$FC,$00
boss4_map:
        BYTE $20,$20,$82,$83,$84,$85,$82,$83,$84,$85,$82,$20,$20
        BYTE $20,$92,$93,$94,$94,$94,$94,$94,$94,$94,$95,$96,$20
        BYTE $86,$97,$98,$99,$9A,$9B,$9C,$9D,$9E,$99,$9F,$A0,$87
        BYTE $88,$97,$98,$A1,$A2,$A3,$A4,$A5,$A6,$A7,$A8,$A0,$89
        BYTE $8A,$97,$98,$A1,$A1,$A9,$20,$20,$A1,$A1,$A8,$A0,$8B
        BYTE $8C,$97,$98,$A1,$A1,$A9,$20,$20,$A1,$A1,$A8,$A0,$8D
        BYTE $86,$97,$98,$A1,$AA,$AB,$AC,$AD,$AE,$A1,$A8,$A0,$87
        BYTE $88,$97,$AF,$B0,$B1,$B2,$B3,$B4,$B5,$B0,$A8,$A0,$89
        BYTE $20,$B6,$B7,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B9,$BA,$20
        BYTE $20,$20,$8E,$8F,$90,$91,$8E,$8F,$90,$91,$8E,$20,$20
boss4_cram:
        BYTE $08,$08,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$08,$08
        BYTE $08,$0A,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0E,$08
        BYTE $0A,$0A,$09,$09,$09,$09,$09,$09,$09,$09,$0A,$0E,$0A
        BYTE $0A,$0A,$09,$08,$08,$0A,$0A,$0A,$08,$08,$0A,$0E,$0A
        BYTE $0A,$0A,$09,$08,$08,$0A,$08,$08,$08,$08,$0A,$0E,$0A
        BYTE $0A,$0A,$09,$08,$08,$0A,$08,$08,$08,$08,$0A,$0E,$0A
        BYTE $0A,$0A,$09,$08,$08,$08,$08,$08,$08,$08,$0A,$0E,$0A
        BYTE $0A,$0A,$09,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0E,$0A
        BYTE $08,$0A,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08
        BYTE $08,$08,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$08,$08
boss4_solid_lo:
        BYTE $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$00,$00,$00,$00
        BYTE $01,$01,$01,$01,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$02,$02,$02,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$01,$00,$00
boss4_solid_hi:
        BYTE $07,$07,$07,$07,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
        BYTE $07,$07,$06,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$06,$06,$06,$06,$06
boss_chars_lo: BYTE <boss0_chars,<boss1_chars,<boss2_chars,<boss3_chars,<boss4_chars
boss_chars_hi: BYTE >boss0_chars,>boss1_chars,>boss2_chars,>boss3_chars,>boss4_chars
boss_map_lo: BYTE <boss0_map,<boss1_map,<boss2_map,<boss3_map,<boss4_map
boss_map_hi: BYTE >boss0_map,>boss1_map,>boss2_map,>boss3_map,>boss4_map
boss_cram_lo: BYTE <boss0_cram,<boss1_cram,<boss2_cram,<boss3_cram,<boss4_cram
boss_cram_hi: BYTE >boss0_cram,>boss1_cram,>boss2_cram,>boss3_cram,>boss4_cram
boss_solid_lo_lo: BYTE <boss0_solid_lo,<boss1_solid_lo,<boss2_solid_lo,<boss3_solid_lo,<boss4_solid_lo
boss_solid_lo_hi: BYTE >boss0_solid_lo,>boss1_solid_lo,>boss2_solid_lo,>boss3_solid_lo,>boss4_solid_lo
boss_solid_hi_lo: BYTE <boss0_solid_hi,<boss1_solid_hi,<boss2_solid_hi,<boss3_solid_hi,<boss4_solid_hi
boss_solid_hi_hi: BYTE >boss0_solid_hi,>boss1_solid_hi,>boss2_solid_hi,>boss3_solid_hi,>boss4_solid_hi
boss_nchars: BYTE 49,50,66,41,57
; ---- dim backdrop assembly fragments around each boss
boss0_asm:   ; 6502 (MCS6502)
        BYTE $03,$03,$0C,$04,$01,$20,$23,$24,$30,$30,$00,$03,$1A,$13,$14,$01
        BYTE $20,$24,$04,$30,$32,$30,$00,$09,$06,$0C,$04,$18,$20,$23,$24,$06
        BYTE $06,$00,$10,$04,$02,$0E,$05,$20,$24,$30,$38,$31,$30,$00,$11,$1B
        BYTE $0A,$13,$12,$20,$24,$06,$06,$04,$32,$00,$FF
boss1_asm:   ; Z80 (Z80A CPU)
        BYTE $03,$03,$0C,$04,$20,$01,$2C,$28,$08,$0C,$29,$00,$03,$1B,$04,$0A
        BYTE $0E,$1A,$20,$0C,$0F,$0F,$10,$00,$09,$06,$0C,$04,$20,$02,$03,$2C
        BYTE $24,$31,$30,$00,$10,$04,$0C,$04,$09,$12,$00,$11,$1B,$05,$18,$20
        BYTE $01,$06,$2C,$01,$06,$27,$00,$FF
boss2_asm:   ; 8088 (I8088)
        BYTE $03,$03,$0D,$0F,$16,$20,$01,$18,$2C,$30,$00,$03,$1B,$09,$0E,$14
        BYTE $20,$32,$31,$08,$00,$09,$06,$0D,$0F,$16,$20,$1B,$02,$18,$1D,$2C
        BYTE $01,$0C,$00,$10,$04,$12,$05,$10,$20,$0D,$0F,$16,$13,$02,$00,$11
        BYTE $1B,$10,$15,$13,$08,$20,$04,$13,$00,$FF
boss3_asm:   ; 68000 (MC68000P8)
        BYTE $03,$03,$0D,$0F,$16,$05,$2E,$0C,$20,$04,$30,$2C,$04,$31,$00,$03
        BYTE $1A,$0C,$05,$01,$20,$24,$34,$30,$30,$30,$2C,$01,$30,$00,$09,$05
        BYTE $04,$02,$12,$01,$20,$04,$30,$2C,$0C,$0F,$0F,$10,$00,$10,$04,$02
        BYTE $13,$12,$20,$13,$15,$02,$00,$11,$1B,$12,$14,$13,$00,$FF
boss4_asm:   ; 80286 (80286-10)
        BYTE $03,$03,$0D,$0F,$16,$20,$01,$18,$2C,$05,$13,$00,$03,$1B,$05,$0E
        BYTE $14,$05,$12,$20,$38,$2C,$30,$00,$09,$06,$0C,$0D,$13,$17,$20,$01
        BYTE $18,$00,$10,$04,$10,$15,$13,$08,$20,$30,$00,$11,$1B,$09,$12,$05
        BYTE $14,$00,$FF
boss_asm_lo: BYTE <boss0_asm,<boss1_asm,<boss2_asm,<boss3_asm,<boss4_asm
boss_asm_hi: BYTE >boss0_asm,>boss1_asm,>boss2_asm,>boss3_asm,>boss4_asm
boss_cols:   BYTE 14,12,14,15,13
boss_rows:   BYTE 9,11,9,8,10
boss_d022:   BYTE 11,11,7,12,4
boss_d023:   BYTE 12,12,8,15,7
boss_core_x: BYTE 21,40,21,21,44
boss_core_y: BYTE 28,30,28,24,32
boss_core_w: BYTE 16,16,16,16,16
boss_core_h: BYTE 16,16,16,16,16
boss_gun0_x: BYTE 8,10,10,8,10
boss_gun0_y: BYTE 12,9,12,12,12
boss_gun1_x: BYTE 8,10,10,8,10
boss_gun1_y: BYTE 60,79,60,52,68
boss0_anim1:   ; MCS6502 frame 1 (8 chars)
        BYTE $00,$0B,$09,$09,$09,$09,$24,$24,$00,$00,$00,$00,$34,$24,$24,$24
        BYTE $00,$D0,$90,$90,$90,$94,$24,$24,$00,$34,$24,$24,$24,$24,$24,$24
        BYTE $24,$24,$94,$90,$90,$90,$90,$00,$24,$24,$24,$24,$24,$24,$34,$00
        BYTE $24,$24,$09,$09,$09,$09,$0A,$00,$24,$24,$24,$24,$00,$00,$00,$00
boss0_anim2:   ; MCS6502 frame 2 (8 chars)
        BYTE $00,$00,$00,$00,$34,$24,$24,$24,$00,$D0,$90,$90,$90,$94,$24,$24
        BYTE $00,$34,$24,$24,$24,$24,$24,$24,$00,$0B,$09,$09,$09,$09,$24,$24
        BYTE $24,$24,$24,$24,$24,$24,$34,$00,$24,$24,$09,$09,$09,$09,$0A,$00
        BYTE $24,$24,$24,$24,$00,$00,$00,$00,$24,$24,$94,$90,$90,$90,$90,$00
boss0_anim3:   ; MCS6502 frame 3 (8 chars)
        BYTE $00,$D0,$90,$90,$90,$94,$24,$24,$00,$34,$24,$24,$24,$24,$24,$24
        BYTE $00,$0B,$09,$09,$09,$09,$24,$24,$00,$00,$00,$00,$34,$24,$24,$24
        BYTE $24,$24,$09,$09,$09,$09,$0A,$00,$24,$24,$24,$24,$00,$00,$00,$00
        BYTE $24,$24,$94,$90,$90,$90,$90,$00,$24,$24,$24,$24,$24,$24,$34,$00
boss1_anim1:   ; Z80A CPU frame 1 (8 chars)
        BYTE $00,$00,$00,$0A,$01,$A8,$D4,$00,$00,$2B,$15,$A0,$50,$00,$00,$00
        BYTE $00,$00,$00,$0E,$05,$00,$00,$00,$00,$00,$00,$AB,$55,$00,$00,$00
        BYTE $00,$E8,$54,$0A,$05,$00,$00,$00,$00,$00,$00,$A0,$40,$2A,$17,$00
        BYTE $00,$00,$00,$EA,$55,$00,$00,$00,$00,$00,$00,$B0,$50,$00,$00,$00
boss1_anim2:   ; Z80A CPU frame 2 (8 chars)
        BYTE $00,$00,$00,$0E,$05,$00,$00,$00,$00,$00,$00,$AB,$55,$00,$00,$00
        BYTE $00,$E8,$54,$0A,$05,$00,$00,$00,$00,$00,$00,$A0,$40,$2A,$17,$00
        BYTE $00,$00,$00,$EA,$55,$00,$00,$00,$00,$00,$00,$B0,$50,$00,$00,$00
        BYTE $00,$00,$00,$0A,$01,$A8,$D4,$00,$00,$2B,$15,$A0,$50,$00,$00,$00
boss1_anim3:   ; Z80A CPU frame 3 (8 chars)
        BYTE $00,$E8,$54,$0A,$05,$00,$00,$00,$00,$00,$00,$A0,$40,$2A,$17,$00
        BYTE $00,$00,$00,$EA,$55,$00,$00,$00,$00,$00,$00,$B0,$50,$00,$00,$00
        BYTE $00,$00,$00,$0A,$01,$A8,$D4,$00,$00,$2B,$15,$A0,$50,$00,$00,$00
        BYTE $00,$00,$00,$0E,$05,$00,$00,$00,$00,$00,$00,$AB,$55,$00,$00,$00
boss2_anim1:   ; I8088 frame 1 (8 chars)
        BYTE $00,$07,$06,$06,$06,$06,$18,$18,$00,$00,$00,$00,$38,$18,$18,$18
        BYTE $00,$E0,$60,$60,$60,$68,$18,$18,$00,$38,$18,$18,$18,$18,$18,$18
        BYTE $28,$28,$A8,$A0,$A0,$A0,$60,$00,$28,$28,$28,$28,$28,$28,$38,$00
        BYTE $28,$28,$0A,$0A,$0A,$0A,$09,$00,$28,$28,$28,$18,$00,$00,$00,$00
boss2_anim2:   ; I8088 frame 2 (8 chars)
        BYTE $00,$00,$00,$00,$38,$18,$18,$18,$00,$E0,$60,$60,$60,$68,$18,$18
        BYTE $00,$38,$18,$18,$18,$18,$18,$18,$00,$07,$06,$06,$06,$06,$18,$18
        BYTE $28,$28,$28,$28,$28,$28,$38,$00,$28,$28,$0A,$0A,$0A,$0A,$09,$00
        BYTE $28,$28,$28,$18,$00,$00,$00,$00,$28,$28,$A8,$A0,$A0,$A0,$60,$00
boss2_anim3:   ; I8088 frame 3 (8 chars)
        BYTE $00,$E0,$60,$60,$60,$68,$18,$18,$00,$38,$18,$18,$18,$18,$18,$18
        BYTE $00,$07,$06,$06,$06,$06,$18,$18,$00,$00,$00,$00,$38,$18,$18,$18
        BYTE $28,$28,$0A,$0A,$0A,$0A,$09,$00,$28,$28,$28,$18,$00,$00,$00,$00
        BYTE $28,$28,$A8,$A0,$A0,$A0,$60,$00,$28,$28,$28,$28,$28,$28,$38,$00
boss3_anim1:   ; MC68000P8 frame 1 (8 chars)
        BYTE $00,$3C,$28,$28,$28,$28,$28,$28,$00,$0C,$08,$08,$C8,$88,$88,$88
        BYTE $00,$C3,$82,$82,$82,$82,$82,$82,$00,$C0,$80,$80,$8C,$88,$88,$88
        BYTE $44,$44,$44,$C4,$04,$04,$0C,$00,$41,$41,$41,$41,$41,$41,$C3,$00
        BYTE $44,$44,$44,$4C,$40,$40,$C0,$00,$14,$14,$14,$14,$14,$14,$3C,$00
boss3_anim2:   ; MC68000P8 frame 2 (8 chars)
        BYTE $00,$0C,$08,$08,$C8,$88,$88,$88,$00,$C3,$82,$82,$82,$82,$82,$82
        BYTE $00,$C0,$80,$80,$8C,$88,$88,$88,$00,$3C,$28,$28,$28,$28,$28,$28
        BYTE $41,$41,$41,$41,$41,$41,$C3,$00,$44,$44,$44,$4C,$40,$40,$C0,$00
        BYTE $14,$14,$14,$14,$14,$14,$3C,$00,$44,$44,$44,$C4,$04,$04,$0C,$00
boss3_anim3:   ; MC68000P8 frame 3 (8 chars)
        BYTE $00,$C3,$82,$82,$82,$82,$82,$82,$00,$C0,$80,$80,$8C,$88,$88,$88
        BYTE $00,$3C,$28,$28,$28,$28,$28,$28,$00,$0C,$08,$08,$C8,$88,$88,$88
        BYTE $44,$44,$44,$4C,$40,$40,$C0,$00,$14,$14,$14,$14,$14,$14,$3C,$00
        BYTE $44,$44,$44,$C4,$04,$04,$0C,$00,$41,$41,$41,$41,$41,$41,$C3,$00
; ---- stages: 8x8-aligned runs [f_style<<4|floor_rows, c_style<<4|ceil_rows, len]
stage0_runs:   ; 148 runs (444B), 379 cols, arena @330
        BYTE $01,$00,$2A,$35,$35,$01,$05,$05,$05,$25,$05,$01,$04,$05,$01,$04,$57,$01,$15,$57,$01,$05,$05,$01
        BYTE $05,$25,$01,$05,$04,$01,$05,$24,$01,$05,$03,$02,$25,$03,$01,$04,$03,$04,$24,$03,$01,$03,$03,$01
        BYTE $23,$23,$01,$02,$01,$02,$02,$21,$01,$02,$00,$01,$02,$11,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01
        BYTE $A2,$62,$07,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04,$02,$21,$01,$02,$00,$06
        BYTE $13,$00,$01,$03,$00,$02,$64,$00,$02,$64,$11,$01,$02,$12,$01,$02,$13,$01,$02,$03,$02,$02,$14,$01
        BYTE $13,$04,$01,$03,$04,$04,$03,$24,$01,$03,$02,$01,$72,$61,$02,$82,$61,$01,$A2,$61,$03,$92,$61,$01
        BYTE $72,$61,$02,$14,$13,$01,$04,$03,$02,$57,$03,$02,$05,$03,$01,$25,$14,$01,$04,$04,$01,$24,$04,$01
        BYTE $03,$04,$01,$03,$24,$01,$03,$03,$05,$14,$03,$01,$04,$03,$02,$15,$03,$01,$05,$14,$01,$05,$04,$02
        BYTE $25,$15,$01,$04,$05,$01,$24,$05,$01,$03,$05,$01,$03,$04,$01,$03,$57,$01,$14,$57,$01,$04,$01,$03
        BYTE $24,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$08,$92,$62,$01,$22,$22,$01,$71,$01,$06
        BYTE $12,$01,$01,$72,$01,$04,$14,$21,$01,$15,$00,$01,$05,$11,$01,$05,$12,$01,$25,$13,$01,$04,$03,$01
        BYTE $04,$14,$01,$04,$04,$06,$57,$24,$01,$57,$03,$01,$03,$03,$04,$23,$43,$01,$02,$01,$01,$02,$21,$01
        BYTE $02,$00,$01,$22,$00,$01,$01,$00,$01,$72,$00,$02,$82,$00,$01,$A2,$00,$04,$92,$00,$01,$72,$00,$02
        BYTE $13,$00,$01,$03,$00,$02,$64,$00,$03,$02,$00,$06,$13,$00,$01,$03,$00,$01,$14,$00,$01,$15,$00,$01
        BYTE $16,$00,$01,$06,$00,$02,$06,$11,$01,$06,$01,$02,$26,$01,$01,$04,$01,$01,$24,$01,$01,$02,$01,$05
        BYTE $13,$01,$01,$03,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$07,$92,$62,$01,$22,$22,$01
        BYTE $71,$01,$06,$12,$01,$01,$72,$01,$02,$01,$01,$02,$01,$21,$01,$01,$00,$09,$01,$11,$01,$72,$01,$05
        BYTE $82,$01,$01,$82,$12,$01,$A2,$62,$08,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04
        BYTE $14,$21,$01,$04,$00,$01,$24,$11,$01,$01,$01,$31
        BYTE $FF
stage0_props:   ; col (2B), prop_id, base_rows
        WORD 78
        BYTE 0,2
        WORD 126
        BYTE 12,2
        WORD 173
        BYTE 1,2
        WORD 222
        BYTE 10,2
        WORD 268
        BYTE 0,2
        WORD 306
        BYTE 1,2
        WORD $FFFF
stage0_waves:   ; scroll (2B), kind, y, count, first_spot
        WORD 248
        BYTE 4,90,2,0
        WORD 496
        BYTE 4,61,2,8
        WORD 520
        BYTE 7,54,1,0
        WORD 678
        BYTE 0,119,5,0
        WORD 1008
        BYTE 4,90,2,2
        WORD 1034
        BYTE 0,93,6,0
        WORD 1149
        BYTE 7,66,1,0
        WORD 1187
        BYTE 1,39,2,0
        WORD 1393
        BYTE 0,100,6,0
        WORD 1543
        BYTE 5,19,1,10
        WORD 1610
        BYTE 6,77,1,0
        WORD 1715
        BYTE 2,67,4,0
        WORD 1735
        BYTE 7,50,1,0
        WORD 1768
        BYTE 4,90,2,4
        WORD 2072
        BYTE 4,90,2,6
        WORD 2084
        BYTE 0,43,6,0
        WORD 2277
        BYTE 0,47,5,0
        WORD 2385
        BYTE 7,115,1,0
        WORD $FFFF
stage0_spots:   ; turret & robot guard places: world x (2B), height px
        WORD 588
        BYTE 16
        WORD 772
        BYTE 16
        WORD 1348
        BYTE 16
        WORD 1540
        BYTE 16
        WORD 2108
        BYTE 16
        WORD 2292
        BYTE 16
        WORD 2412
        BYTE 16
        WORD 2604
        BYTE 16
        WORD 828
        BYTE 16
        WORD 896
        BYTE 16
        WORD 1998
        BYTE 8
stage1_runs:   ; 136 runs (408B), 398 cols, arena @349
        BYTE $01,$00,$2A,$02,$00,$04,$34,$00,$01,$04,$00,$01,$65,$00,$03,$02,$00,$03,$02,$11,$01,$13,$01,$01
        BYTE $14,$14,$01,$04,$04,$08,$04,$44,$01,$04,$01,$04,$24,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01
        BYTE $A2,$62,$04,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04,$02,$21,$01,$02,$00,$10
        BYTE $63,$00,$03,$02,$00,$04,$13,$00,$01,$14,$00,$01,$04,$00,$01,$65,$00,$03,$02,$00,$01,$02,$11,$01
        BYTE $72,$61,$02,$82,$61,$01,$A2,$61,$04,$92,$61,$01,$72,$61,$02,$03,$21,$01,$03,$00,$03,$14,$00,$01
        BYTE $04,$00,$01,$15,$00,$01,$16,$00,$01,$06,$00,$0D,$26,$00,$01,$05,$00,$01,$05,$11,$01,$66,$01,$03
        BYTE $02,$01,$02,$02,$21,$01,$02,$00,$06,$02,$11,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$07
        BYTE $92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$03,$72,$12,$01,$03,$13,$01,$03,$03,$03
        BYTE $14,$03,$01,$15,$03,$01,$05,$03,$01,$05,$23,$01,$05,$02,$02,$05,$22,$01,$25,$00,$01,$04,$00,$01
        BYTE $04,$11,$01,$04,$01,$01,$15,$01,$01,$05,$01,$01,$66,$01,$01,$66,$21,$01,$66,$00,$01,$04,$00,$05
        BYTE $04,$11,$01,$04,$01,$01,$24,$01,$01,$72,$61,$02,$82,$61,$01,$A2,$61,$03,$92,$61,$01,$72,$61,$02
        BYTE $03,$13,$01,$03,$03,$09,$23,$03,$01,$02,$03,$04,$13,$03,$01,$03,$03,$03,$43,$03,$01,$01,$03,$02
        BYTE $01,$57,$02,$01,$02,$01,$01,$22,$01,$01,$01,$09,$01,$57,$02,$01,$01,$01,$12,$01,$01,$72,$01,$05
        BYTE $82,$01,$01,$82,$12,$01,$A2,$62,$04,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04
        BYTE $14,$21,$01,$04,$00,$02,$15,$00,$01,$05,$00,$01,$01,$00,$01,$01,$11,$01,$01,$01,$08,$01,$21,$01
        BYTE $01,$00,$01,$01,$11,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$07,$92,$62,$01,$22,$22,$01
        BYTE $71,$01,$06,$12,$01,$01,$72,$01,$03,$72,$12,$01,$03,$13,$01,$03,$03,$01,$23,$43,$01,$01,$01,$31
        BYTE $FF
stage1_props:   ; col (2B), prop_id, base_rows
        WORD 78
        BYTE 2,2
        WORD 130
        BYTE 11,2
        WORD 181
        BYTE 3,2
        WORD 232
        BYTE 12,2
        WORD 284
        BYTE 2,2
        WORD 326
        BYTE 3,2
        WORD $FFFF
stage1_waves:   ; scroll (2B), kind, y, count, first_spot
        WORD 248
        BYTE 4,90,2,0
        WORD 300
        BYTE 3,59,3,0
        WORD 324
        BYTE 5,50,1,2
        WORD 520
        BYTE 7,128,1,0
        WORD 610
        BYTE 8,33,3,0
        WORD 777
        BYTE 2,67,4,0
        WORD 945
        BYTE 8,68,4,0
        WORD 1072
        BYTE 4,90,2,3
        WORD 1093
        BYTE 7,105,1,0
        WORD 1141
        BYTE 1,27,4,0
        WORD 1148
        BYTE 5,50,1,5
        WORD 1290
        BYTE 2,73,4,0
        WORD 1450
        BYTE 6,66,1,0
        WORD 1471
        BYTE 1,49,2,0
        WORD 1661
        BYTE 0,73,5,0
        WORD 1806
        BYTE 7,117,1,0
        WORD 1896
        BYTE 4,90,2,6
        WORD 1972
        BYTE 5,50,1,8
        WORD 2191
        BYTE 8,31,4,0
        WORD 2232
        BYTE 4,90,2,9
        WORD 2308
        BYTE 5,50,1,11
        WORD 2381
        BYTE 3,69,4,0
        WORD 2423
        BYTE 7,92,1,0
        WORD 2588
        BYTE 4,131,2,12
        WORD $FFFF
stage1_spots:   ; turret & robot guard places: world x (2B), height px
        WORD 588
        BYTE 16
        WORD 748
        BYTE 16
        WORD 644
        BYTE 16
        WORD 1412
        BYTE 16
        WORD 1596
        BYTE 16
        WORD 1468
        BYTE 16
        WORD 2236
        BYTE 16
        WORD 2396
        BYTE 16
        WORD 2292
        BYTE 16
        WORD 2572
        BYTE 16
        WORD 2756
        BYTE 16
        WORD 2628
        BYTE 16
        WORD 2920
        BYTE 8
        WORD 2948
        BYTE 8
stage2_runs:   ; 139 runs (417B), 416 cols, arena @368
        BYTE $01,$00,$2A,$01,$33,$01,$01,$36,$01,$01,$01,$02,$01,$57,$02,$01,$01,$07,$01,$57,$02,$01,$01,$06
        BYTE $01,$56,$02,$01,$01,$02,$12,$01,$01,$13,$01,$01,$03,$21,$01,$03,$00,$01,$72,$01,$05,$82,$01,$01
        BYTE $82,$12,$01,$A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$03,$72,$12,$01
        BYTE $03,$13,$01,$03,$03,$01,$03,$14,$01,$03,$04,$02,$03,$15,$01,$56,$05,$02,$04,$05,$01,$15,$05,$01
        BYTE $05,$05,$01,$05,$25,$01,$05,$03,$03,$05,$23,$01,$05,$02,$01,$05,$13,$01,$05,$03,$01,$05,$14,$01
        BYTE $05,$04,$05,$25,$24,$01,$03,$03,$06,$03,$23,$01,$72,$61,$02,$82,$61,$01,$A2,$61,$05,$92,$61,$01
        BYTE $72,$61,$02,$02,$21,$01,$02,$00,$07,$13,$00,$01,$14,$00,$01,$15,$00,$01,$16,$00,$01,$06,$00,$01
        BYTE $06,$11,$01,$06,$01,$03,$26,$01,$01,$05,$21,$01,$05,$00,$02,$66,$00,$03,$03,$00,$01,$04,$00,$02
        BYTE $17,$00,$01,$07,$00,$01,$66,$00,$03,$03,$11,$01,$23,$01,$01,$01,$01,$06,$12,$01,$01,$72,$01,$05
        BYTE $82,$01,$01,$82,$12,$01,$A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04
        BYTE $22,$01,$01,$01,$01,$05,$01,$54,$02,$01,$01,$05,$01,$57,$02,$01,$01,$11,$12,$01,$01,$72,$61,$02
        BYTE $82,$61,$01,$A2,$61,$05,$92,$61,$01,$72,$61,$02,$02,$21,$01,$02,$00,$0D,$13,$11,$01,$14,$12,$01
        BYTE $15,$13,$01,$05,$03,$04,$25,$03,$01,$04,$03,$03,$04,$14,$01,$57,$04,$01,$57,$15,$01,$05,$05,$01
        BYTE $25,$05,$01,$04,$05,$02,$24,$05,$01,$02,$25,$01,$02,$02,$01,$02,$22,$01,$02,$00,$04,$02,$11,$01
        BYTE $72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01
        BYTE $72,$01,$04,$22,$01,$01,$01,$01,$02,$01,$56,$02,$01,$01,$09,$01,$54,$02,$01,$01,$03,$12,$01,$01
        BYTE $72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01
        BYTE $72,$01,$04,$22,$01,$01,$01,$01,$32
        BYTE $FF
stage2_props:   ; col (2B), prop_id, base_rows
        WORD 78
        BYTE 4,2
        WORD 133
        BYTE 13,2
        WORD 189
        BYTE 5,2
        WORD 244
        BYTE 14,2
        WORD 300
        BYTE 4,2
        WORD 346
        BYTE 5,2
        WORD $FFFF
stage2_waves:   ; scroll (2B), kind, y, count, first_spot
        WORD 248
        BYTE 4,90,2,0
        WORD 300
        BYTE 8,130,3,0
        WORD 324
        BYTE 5,50,1,2
        WORD 520
        BYTE 7,83,1,0
        WORD 580
        BYTE 4,48,3,12
        WORD 714
        BYTE 1,87,3,0
        WORD 843
        BYTE 5,128,1,15
        WORD 1012
        BYTE 3,54,2,0
        WORD 1136
        BYTE 4,90,2,3
        WORD 1151
        BYTE 3,44,3,0
        WORD 1212
        BYTE 5,50,1,5
        WORD 1218
        BYTE 7,40,1,0
        WORD 1332
        BYTE 1,82,3,0
        WORD 1500
        BYTE 6,84,1,0
        WORD 1527
        BYTE 1,53,2,0
        WORD 1679
        BYTE 3,42,2,0
        WORD 1848
        BYTE 3,88,2,0
        WORD 1894
        BYTE 7,114,1,0
        WORD 2011
        BYTE 0,36,6,0
        WORD 2024
        BYTE 4,90,2,6
        WORD 2100
        BYTE 5,50,1,8
        WORD 2187
        BYTE 3,50,4,0
        WORD 2346
        BYTE 8,81,4,0
        WORD 2392
        BYTE 4,90,2,9
        WORD 2468
        BYTE 5,50,1,11
        WORD 2504
        BYTE 7,108,1,0
        WORD 2526
        BYTE 5,95,1,16
        WORD 2713
        BYTE 5,58,1,17
        WORD $FFFF
stage2_spots:   ; turret & robot guard places: world x (2B), height px
        WORD 588
        BYTE 16
        WORD 764
        BYTE 16
        WORD 644
        BYTE 16
        WORD 1476
        BYTE 16
        WORD 1652
        BYTE 16
        WORD 1532
        BYTE 16
        WORD 2364
        BYTE 16
        WORD 2540
        BYTE 16
        WORD 2420
        BYTE 16
        WORD 2732
        BYTE 16
        WORD 2908
        BYTE 16
        WORD 2788
        BYTE 16
        WORD 912
        BYTE 40
        WORD 940
        BYTE 40
        WORD 968
        BYTE 40
        WORD 1250
        BYTE 8
        WORD 2886
        BYTE 8
        WORD 3073
        BYTE 8
stage3_runs:   ; 180 runs (540B), 435 cols, arena @386
        BYTE $01,$00,$2A,$35,$33,$01,$05,$14,$01,$05,$04,$01,$05,$36,$01,$25,$57,$01,$03,$57,$01,$03,$04,$02
        BYTE $03,$24,$01,$03,$03,$04,$14,$14,$01,$04,$04,$03,$04,$44,$01,$24,$02,$01,$01,$22,$01,$01,$01,$02
        BYTE $01,$55,$02,$01,$01,$04,$12,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$06,$92,$62,$01
        BYTE $22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04,$22,$01,$01,$01,$01,$07,$01,$57,$02,$01,$01,$02
        BYTE $01,$12,$01,$14,$13,$01,$15,$14,$01,$05,$04,$05,$05,$24,$01,$25,$03,$01,$04,$23,$01,$04,$02,$04
        BYTE $24,$02,$01,$72,$61,$02,$82,$61,$01,$A2,$61,$05,$92,$61,$01,$72,$61,$02,$14,$13,$01,$15,$03,$01
        BYTE $16,$03,$01,$06,$03,$01,$06,$23,$01,$06,$02,$02,$26,$02,$01,$04,$13,$01,$04,$03,$02,$24,$03,$01
        BYTE $03,$03,$02,$03,$14,$01,$03,$04,$01,$23,$04,$01,$02,$04,$03,$13,$04,$01,$01,$04,$01,$01,$24,$01
        BYTE $01,$03,$01,$01,$23,$01,$01,$02,$04,$01,$22,$01,$01,$01,$04,$72,$01,$05,$82,$01,$01,$82,$12,$01
        BYTE $A2,$62,$04,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$03,$72,$12,$01,$14,$13,$01
        BYTE $15,$14,$01,$05,$15,$01,$05,$05,$01,$25,$05,$01,$04,$25,$01,$24,$04,$01,$03,$04,$02,$23,$04,$01
        BYTE $02,$15,$01,$02,$05,$04,$34,$05,$01,$04,$25,$01,$04,$04,$01,$04,$24,$01,$04,$03,$01,$04,$57,$02
        BYTE $04,$04,$06,$04,$24,$01,$24,$02,$01,$72,$61,$02,$82,$61,$01,$A2,$61,$03,$92,$61,$01,$72,$61,$02
        BYTE $03,$01,$04,$23,$01,$01,$02,$01,$06,$02,$21,$01,$02,$00,$03,$34,$00,$01,$65,$00,$03,$04,$00,$01
        BYTE $16,$11,$01,$06,$01,$01,$06,$12,$01,$01,$13,$01,$01,$03,$03,$01,$14,$01,$01,$04,$02,$01,$44,$01
        BYTE $01,$01,$05,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06
        BYTE $12,$01,$01,$72,$01,$04,$22,$01,$01,$01,$01,$01,$57,$01,$02,$01,$01,$01,$12,$01,$01,$13,$12,$01
        BYTE $03,$13,$01,$03,$14,$01,$03,$04,$03,$03,$24,$01,$03,$03,$02,$14,$03,$01,$15,$03,$01,$05,$03,$03
        BYTE $25,$03,$01,$04,$14,$01,$24,$04,$01,$02,$04,$03,$02,$24,$01,$02,$02,$01,$72,$61,$02,$82,$61,$01
        BYTE $A2,$61,$05,$92,$61,$01,$72,$61,$02,$14,$13,$01,$15,$03,$01,$05,$03,$01,$05,$14,$01,$05,$04,$09
        BYTE $25,$24,$01,$03,$02,$01,$23,$02,$01,$01,$02,$02,$01,$54,$02,$01,$01,$04,$12,$01,$01,$72,$01,$05
        BYTE $82,$01,$01,$82,$12,$01,$A2,$62,$04,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04
        BYTE $14,$21,$01,$15,$00,$01,$45,$11,$01,$01,$01,$31
        BYTE $FF
stage3_props:   ; col (2B), prop_id, base_rows
        WORD 78
        BYTE 6,2
        WORD 128
        BYTE 15,2
        WORD 177
        BYTE 7,2
        WORD 227
        BYTE 12,2
        WORD 276
        BYTE 6,2
        WORD 326
        BYTE 13,2
        WORD 366
        BYTE 7,2
        WORD $FFFF
stage3_waves:   ; scroll (2B), kind, y, count, first_spot
        WORD 248
        BYTE 4,90,2,0
        WORD 300
        BYTE 1,45,2,0
        WORD 324
        BYTE 5,50,1,2
        WORD 520
        BYTE 7,52,1,0
        WORD 582
        BYTE 2,59,4,0
        WORD 759
        BYTE 0,110,7,0
        WORD 904
        BYTE 1,127,4,0
        WORD 1040
        BYTE 4,90,2,3
        WORD 1077
        BYTE 0,102,6,0
        WORD 1116
        BYTE 5,50,1,5
        WORD 1137
        BYTE 7,45,1,0
        WORD 1224
        BYTE 8,72,3,0
        WORD 1378
        BYTE 4,66,3,12
        WORD 1550
        BYTE 4,106,3,15
        WORD 1590
        BYTE 6,81,1,0
        WORD 1708
        BYTE 1,48,2,0
        WORD 1826
        BYTE 7,99,1,0
        WORD 1832
        BYTE 4,90,2,6
        WORD 1908
        BYTE 5,50,1,8
        WORD 2024
        BYTE 8,83,2,0
        WORD 2185
        BYTE 0,99,7,0
        WORD 2366
        BYTE 8,46,3,0
        WORD 2442
        BYTE 7,103,1,0
        WORD 2540
        BYTE 3,38,2,0
        WORD 2552
        BYTE 4,90,2,9
        WORD 2628
        BYTE 5,50,1,11
        WORD 2675
        BYTE 3,59,3,0
        WORD 2846
        BYTE 1,53,4,0
        WORD $FFFF
stage3_spots:   ; turret & robot guard places: world x (2B), height px
        WORD 588
        BYTE 16
        WORD 764
        BYTE 16
        WORD 644
        BYTE 16
        WORD 1380
        BYTE 16
        WORD 1540
        BYTE 16
        WORD 1436
        BYTE 16
        WORD 2172
        BYTE 16
        WORD 2348
        BYTE 16
        WORD 2228
        BYTE 16
        WORD 2892
        BYTE 16
        WORD 3052
        BYTE 16
        WORD 2948
        BYTE 16
        WORD 1710
        BYTE 32
        WORD 1738
        BYTE 32
        WORD 1766
        BYTE 32
        WORD 1882
        BYTE 24
        WORD 1926
        BYTE 16
        WORD 1954
        BYTE 16
stage4_runs:   ; 173 runs (519B), 454 cols, arena @405
        BYTE $01,$00,$2A,$01,$01,$02,$01,$34,$01,$01,$37,$01,$01,$57,$02,$01,$01,$04,$01,$57,$02,$01,$01,$08
        BYTE $01,$12,$01,$01,$02,$01,$01,$34,$01,$01,$44,$01,$01,$01,$05,$72,$01,$05,$82,$01,$01,$82,$12,$01
        BYTE $A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$03,$72,$12,$01,$14,$02,$01
        BYTE $15,$02,$01,$16,$02,$01,$17,$02,$01,$07,$02,$02,$27,$13,$01,$06,$14,$01,$26,$15,$01,$05,$05,$01
        BYTE $25,$05,$01,$04,$05,$02,$15,$05,$01,$05,$05,$01,$16,$05,$01,$06,$21,$01,$06,$00,$02,$05,$00,$01
        BYTE $57,$00,$02,$43,$00,$01,$01,$00,$06,$12,$00,$01,$72,$61,$02,$82,$61,$01,$A2,$61,$05,$92,$61,$01
        BYTE $72,$61,$02,$03,$13,$01,$03,$14,$01,$57,$04,$02,$02,$04,$01,$03,$15,$01,$03,$05,$02,$14,$05,$01
        BYTE $04,$05,$04,$24,$05,$01,$03,$25,$01,$03,$04,$02,$03,$24,$01,$02,$02,$01,$57,$02,$01,$57,$22,$01
        BYTE $45,$01,$01,$01,$01,$07,$01,$54,$02,$01,$01,$06,$12,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01
        BYTE $A2,$62,$06,$92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$04,$22,$01,$01,$01,$01,$04
        BYTE $01,$56,$02,$01,$01,$03,$12,$12,$01,$02,$02,$01,$13,$15,$01,$03,$05,$03,$03,$25,$01,$03,$04,$02
        BYTE $14,$04,$01,$04,$04,$01,$04,$15,$01,$04,$05,$04,$15,$05,$01,$05,$25,$01,$25,$03,$01,$03,$23,$01
        BYTE $72,$61,$02,$82,$61,$01,$A2,$61,$05,$92,$61,$01,$72,$61,$02,$14,$13,$01,$04,$14,$01,$04,$04,$01
        BYTE $24,$04,$01,$03,$04,$02,$14,$04,$01,$04,$04,$01,$15,$04,$01,$45,$04,$01,$02,$04,$05,$02,$24,$01
        BYTE $02,$03,$01,$02,$14,$01,$02,$04,$05,$02,$24,$01,$02,$03,$02,$02,$14,$01,$13,$15,$01,$03,$05,$03
        BYTE $03,$25,$01,$14,$43,$01,$04,$01,$04,$24,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$06
        BYTE $92,$62,$01,$22,$22,$01,$71,$01,$06,$12,$01,$01,$72,$01,$03,$72,$12,$01,$14,$13,$01,$04,$14,$01
        BYTE $04,$04,$02,$04,$15,$01,$24,$05,$01,$03,$05,$03,$03,$57,$02,$03,$04,$05,$03,$57,$02,$03,$04,$01
        BYTE $14,$05,$01,$04,$05,$06,$24,$05,$01,$03,$25,$01,$03,$03,$01,$03,$23,$01,$72,$61,$02,$82,$61,$01
        BYTE $A2,$61,$05,$92,$61,$01,$72,$61,$02,$02,$02,$02,$56,$22,$01,$56,$01,$01,$01,$01,$10,$01,$56,$02
        BYTE $01,$01,$05,$12,$01,$01,$72,$01,$05,$82,$01,$01,$82,$12,$01,$A2,$62,$06,$92,$62,$01,$22,$22,$01
        BYTE $71,$01,$06,$12,$01,$01,$72,$01,$04,$22,$01,$01,$01,$01,$33
        BYTE $FF
stage4_props:   ; col (2B), prop_id, base_rows
        WORD 78
        BYTE 8,2
        WORD 130
        BYTE 14,2
        WORD 183
        BYTE 9,2
        WORD 235
        BYTE 13,2
        WORD 288
        BYTE 8,2
        WORD 340
        BYTE 15,2
        WORD 383
        BYTE 9,2
        WORD $FFFF
stage4_waves:   ; scroll (2B), kind, y, count, first_spot
        WORD 248
        BYTE 4,90,2,0
        WORD 300
        BYTE 3,140,2,0
        WORD 324
        BYTE 5,50,1,2
        WORD 512
        BYTE 8,70,2,0
        WORD 520
        BYTE 7,56,1,0
        WORD 673
        BYTE 5,130,2,12
        WORD 796
        BYTE 0,110,6,0
        WORD 918
        BYTE 8,101,4,0
        WORD 1035
        BYTE 8,141,3,0
        WORD 1088
        BYTE 4,90,2,3
        WORD 1131
        BYTE 7,87,1,0
        WORD 1162
        BYTE 3,84,3,0
        WORD 1164
        BYTE 5,50,1,5
        WORD 1315
        BYTE 1,95,2,0
        WORD 1475
        BYTE 1,60,3,0
        WORD 1614
        BYTE 5,103,2,14
        WORD 1810
        BYTE 6,64,1,0
        WORD 1835
        BYTE 7,75,1,0
        WORD 1928
        BYTE 4,90,2,6
        WORD 1939
        BYTE 8,68,4,0
        WORD 2004
        BYTE 5,50,1,8
        WORD 2061
        BYTE 8,91,3,0
        WORD 2217
        BYTE 0,113,6,0
        WORD 2379
        BYTE 1,85,3,0
        WORD 2451
        BYTE 7,60,1,0
        WORD 2540
        BYTE 5,99,2,16
        WORD 2688
        BYTE 4,90,2,9
        WORD 2695
        BYTE 0,28,6,0
        WORD 2764
        BYTE 5,50,1,11
        WORD 2862
        BYTE 0,103,5,0
        WORD 2972
        BYTE 8,128,2,0
        WORD $FFFF
stage4_spots:   ; turret & robot guard places: world x (2B), height px
        WORD 588
        BYTE 16
        WORD 764
        BYTE 16
        WORD 644
        BYTE 16
        WORD 1428
        BYTE 16
        WORD 1604
        BYTE 16
        WORD 1484
        BYTE 16
        WORD 2268
        BYTE 16
        WORD 2444
        BYTE 16
        WORD 2324
        BYTE 16
        WORD 3028
        BYTE 16
        WORD 3204
        BYTE 16
        WORD 3084
        BYTE 16
        WORD 1033
        BYTE 8
        WORD 1138
        BYTE 32
        WORD 1974
        BYTE 32
        WORD 2024
        BYTE 32
        WORD 2900
        BYTE 8
        WORD 2936
        BYTE 8
stage_runs_lo: BYTE <stage0_runs,<stage1_runs,<stage2_runs,<stage3_runs,<stage4_runs
stage_runs_hi: BYTE >stage0_runs,>stage1_runs,>stage2_runs,>stage3_runs,>stage4_runs
stage_props_lo: BYTE <stage0_props,<stage1_props,<stage2_props,<stage3_props,<stage4_props
stage_props_hi: BYTE >stage0_props,>stage1_props,>stage2_props,>stage3_props,>stage4_props
stage_waves_lo: BYTE <stage0_waves,<stage1_waves,<stage2_waves,<stage3_waves,<stage4_waves
stage_waves_hi: BYTE >stage0_waves,>stage1_waves,>stage2_waves,>stage3_waves,>stage4_waves
stage_spots_lo: BYTE <stage0_spots,<stage1_spots,<stage2_spots,<stage3_spots,<stage4_spots
stage_spots_hi: BYTE >stage0_spots,>stage1_spots,>stage2_spots,>stage3_spots,>stage4_spots
stage_length_lo: BYTE <2700,<2850,<3000,<3150,<3300
stage_length_hi: BYTE >2700,>2850,>3000,>3150,>3300
stage_arena_lo:  BYTE <330,<349,<368,<386,<405
stage_arena_hi:  BYTE >330,>349,>368,>386,>405
; ---- stage palettes: sky, dark ($D022), mid ($D023), light (CRAM), flesh, armour, eye
look_sky: BYTE 0,0,0,0,0
look_dark: BYTE 11,11,11,11,11
look_mid: BYTE 15,12,15,12,15
look_light: BYTE 3,5,7,3,1
look_flesh: BYTE 8,2,5,14,8
look_armour: BYTE 14,14,14,15,14
look_eye: BYTE 2,7,2,2,2
code2_end:
; ---- the music: turbo-sid's player with the ZacWalk tunes and effects
        ORG $A000
; The ZacWalk soundtrack and sound effects: turbo-sid's player and data, built for $A000
; with zero page $FB-$FE (python tools/mid2sid.py zacwalk --org $A000). Do not edit.
        BYTE $4C,$0C,$A0,$4C,$C8,$A0,$4C,$89,$A0,$4C,$9F,$A0,$D8,$A8,$A2,$81,$A9,$00,$9D,$FA,$C3,$CA,$D0,$FA
        BYTE $A2,$18,$9D,$00,$D4,$CA,$10,$FA,$A9,$0F,$8D,$6C,$C4,$8D,$74,$C4,$A9,$FF,$8D,$76,$C4,$B9,$C5,$AC
        BYTE $8D,$72,$C4,$B9,$CB,$AC,$8D,$73,$C4,$B9,$D1,$AC,$8D,$75,$C4,$8C,$71,$C4,$98,$0A,$6D,$71,$C4,$A8
        BYTE $B9,$A1,$AC,$8D,$4F,$C4,$B9,$B3,$AC,$8D,$50,$C4,$B9,$A2,$AC,$8D,$56,$C4,$B9,$B4,$AC,$8D,$57,$C4
        BYTE $B9,$A3,$AC,$8D,$5D,$C4,$B9,$B5,$AC,$8D,$5E,$C4,$A2,$00,$20,$78,$A0,$A2,$07,$20,$78,$A0,$A2,$0E
        BYTE $A9,$FE,$9D,$25,$C4,$20,$96,$A4,$20,$00,$A4,$A9,$01,$9D,$FB,$C3,$60,$C9,$0D,$B0,$11,$A8,$AE,$76
        BYTE $C4,$30,$08,$B9,$F1,$AC,$DD,$F1,$AC,$90,$03,$8C,$76,$C4,$60,$A9,$00,$8D,$74,$C4,$A9,$0F,$8D,$6C
        BYTE $C4,$A2,$00,$20,$B5,$A0,$A2,$07,$20,$B5,$A0,$A2,$0E,$A9,$FE,$9D,$25,$C4,$BD,$51,$C4,$D0,$08,$BD
        BYTE $16,$C4,$29,$FE,$9D,$04,$D4,$60,$D8,$AD,$74,$C4,$F0,$0F,$A2,$00,$20,$76,$A1,$A2,$07,$20,$76,$A1
        BYTE $A2,$0E,$20,$76,$A1,$AD,$77,$C4,$D0,$05,$AD,$76,$C4,$30,$03,$20,$EA,$A4,$AC,$64,$C4,$F0,$71,$AD
        BYTE $65,$C4,$D0,$56,$B9,$2D,$AB,$C9,$FF,$D0,$0B,$B9,$99,$AB,$8D,$64,$C4,$A8,$D0,$F0,$F0,$5A,$C9,$80
        BYTE $90,$17,$29,$70,$8D,$6A,$C4,$AD,$6B,$C4,$29,$0F,$19,$99,$AB,$8D,$6B,$C4,$C8,$8C,$64,$C4,$4C,$F4
        BYTE $A0,$C9,$00,$D0,$12,$B9,$99,$AB,$8D,$68,$C4,$A9,$00,$8D,$69,$C4,$C8,$8C,$64,$C4,$4C,$60,$A1,$8D
        BYTE $65,$C4,$B9,$99,$AB,$8D,$66,$C4,$B9,$05,$AC,$8D,$67,$C4,$C8,$8C,$64,$C4,$18,$AD,$69,$C4,$6D,$66
        BYTE $C4,$8D,$69,$C4,$AD,$68,$C4,$6D,$67,$C4,$8D,$68,$C4,$CE,$65,$C4,$AD,$68,$C4,$8D,$16,$D4,$AD,$6B
        BYTE $C4,$8D,$17,$D4,$AD,$6A,$C4,$0D,$6C,$C4,$8D,$18,$D4,$60,$DE,$FB,$C3,$BD,$FB,$C3,$C9,$02,$D0,$39
        BYTE $20,$00,$A4,$BD,$01,$C4,$C9,$60,$B0,$37,$BC,$10,$C4,$B9,$06,$AA,$30,$11,$29,$40,$D0,$2B,$98,$DD
        BYTE $13,$C4,$D0,$07,$A9,$FE,$9D,$25,$C4,$D0,$1E,$A9,$FE,$9D,$25,$C4,$BD,$51,$C4,$D0,$14,$A9,$0F,$9D
        BYTE $05,$D4,$A9,$00,$9D,$06,$D4,$F0,$08,$BD,$FB,$C3,$D0,$03,$20,$71,$A3,$BC,$15,$C4,$F0,$39,$B9,$5B
        BYTE $AA,$C9,$FF,$D0,$0B,$B9,$95,$AA,$9D,$15,$C4,$A8,$D0,$F0,$F0,$27,$9D,$16,$C4,$B9,$95,$AA,$30,$0D
        BYTE $C9,$40,$90,$02,$09,$80,$18,$7D,$12,$C4,$4C,$EF,$A1,$29,$7F,$9D,$14,$C4,$C8,$98,$9D,$15,$C4,$BD
        BYTE $2B,$C4,$D0,$03,$20,$3A,$A3,$BC,$14,$C4,$B9,$F2,$A5,$8D,$6D,$C4,$B9,$53,$A6,$8D,$6E,$C4,$BC,$13
        BYTE $C4,$B9,$5C,$A9,$F0,$23,$10,$12,$18,$6D,$6D,$C4,$8D,$6D,$C4,$AD,$6E,$C4,$69,$FF,$8D,$6E,$C4,$4C
        BYTE $39,$A2,$18,$6D,$6D,$C4,$8D,$6D,$C4,$AD,$6E,$C4,$69,$00,$8D,$6E,$C4,$B9,$B2,$A8,$F0,$64,$BD,$2B
        BYTE $C4,$F0,$0B,$DE,$2B,$C4,$D0,$5A,$20,$3A,$A3,$4C,$A2,$A2,$BD,$3B,$C4,$D0,$16,$18,$BD,$3C,$C4,$7D
        BYTE $3E,$C4,$9D,$3C,$C4,$BD,$3D,$C4,$7D,$3F,$C4,$9D,$3D,$C4,$4C,$7C,$A2,$38,$BD,$3C,$C4,$FD,$3E,$C4
        BYTE $9D,$3C,$C4,$BD,$3D,$C4,$FD,$3F,$C4,$9D,$3D,$C4,$DE,$3A,$C4,$D0,$0E,$B9,$B2,$A8,$9D,$3A,$C4,$BD
        BYTE $3B,$C4,$49,$01,$9D,$3B,$C4,$18,$AD,$6D,$C4,$7D,$3C,$C4,$8D,$6D,$C4,$AD,$6E,$C4,$7D,$3D,$C4,$8D
        BYTE $6E,$C4,$BC,$26,$C4,$F0,$78,$BD,$27,$C4,$D0,$37,$B9,$CF,$AA,$C9,$FF,$D0,$0B,$B9,$FE,$AA,$9D,$26
        BYTE $C4,$A8,$D0,$F0,$F0,$61,$C9,$80,$90,$13,$29,$0F,$9D,$2A,$C4,$B9,$FE,$AA,$9D,$29,$C4,$C8,$98,$9D
        BYTE $26,$C4,$4C,$0B,$A3,$9D,$27,$C4,$B9,$FE,$AA,$9D,$28,$C4,$C8,$98,$9D,$26,$C4,$BD,$28,$C4,$30,$0F
        BYTE $18,$7D,$29,$C4,$9D,$29,$C4,$BD,$2A,$C4,$69,$00,$4C,$03,$A3,$18,$7D,$29,$C4,$9D,$29,$C4,$BD,$2A
        BYTE $C4,$69,$FF,$29,$0F,$9D,$2A,$C4,$DE,$27,$C4,$BD,$51,$C4,$D0,$29,$BD,$29,$C4,$9D,$02,$D4,$BD,$2A
        BYTE $C4,$9D,$03,$D4,$4C,$24,$A3,$BD,$51,$C4,$D0,$15,$AD,$6D,$C4,$9D,$00,$D4,$AD,$6E,$C4,$9D,$01,$D4
        BYTE $BD,$16,$C4,$3D,$25,$C4,$9D,$04,$D4,$60,$BC,$13,$C4,$B9,$B2,$A8,$F0,$2E,$B9,$07,$A9,$8D,$71,$C4
        BYTE $BC,$14,$C4,$B9,$F3,$A5,$38,$F9,$F2,$A5,$8D,$6F,$C4,$B9,$54,$A6,$F9,$53,$A6,$AC,$71,$C4,$F0,$07
        BYTE $4A,$6E,$6F,$C4,$88,$D0,$F9,$9D,$3F,$C4,$AD,$6F,$C4,$9D,$3E,$C4,$60,$BD,$11,$C4,$9D,$FB,$C3,$BD
        BYTE $01,$C4,$C9,$60,$F0,$7C,$B0,$79,$9D,$12,$C4,$9D,$14,$C4,$BC,$10,$C4,$98,$9D,$13,$C4,$BD,$51,$C4
        BYTE $D0,$0C,$B9,$B4,$A6,$9D,$05,$D4,$B9,$09,$A7,$9D,$06,$D4,$B9,$5E,$A7,$9D,$15,$C4,$B9,$B3,$A7,$F0
        BYTE $08,$9D,$26,$C4,$A9,$00,$9D,$27,$C4,$B9,$08,$A8,$F0,$08,$8D,$64,$C4,$A9,$00,$8D,$65,$C4,$BD,$51
        BYTE $C4,$D0,$17,$AD,$6B,$C4,$3D,$E3,$A5,$8D,$6B,$C4,$B9,$B1,$A9,$F0,$09,$AD,$6B,$C4,$1D,$D4,$A5,$8D
        BYTE $6B,$C4,$B9,$5D,$A8,$9D,$2B,$C4,$B9,$B2,$A8,$4A,$69,$00,$9D,$3A,$C4,$A9,$00,$9D,$3B,$C4,$9D,$3C
        BYTE $C4,$9D,$3D,$C4,$A9,$FF,$9D,$25,$C4,$60,$A9,$FE,$9D,$25,$C4,$60,$BD,$FD,$C3,$85,$FB,$BD,$FE,$C3
        BYTE $85,$FC,$A0,$00,$B1,$FB,$30,$26,$C8,$C9,$62,$90,$52,$D0,$09,$B1,$FB,$C8,$8D,$6C,$C4,$4C,$0C,$A4
        BYTE $C9,$63,$D0,$0E,$B1,$FB,$C8,$8D,$64,$C4,$A9,$00,$8D,$65,$C4,$4C,$0C,$A4,$C8,$4C,$0C,$A4,$C8,$C9
        BYTE $C0,$90,$10,$C9,$FF,$F0,$22,$29,$3F,$18,$6D,$72,$C4,$9D,$00,$C4,$4C,$0C,$A4,$29,$3F,$18,$6D,$73
        BYTE $C4,$8C,$71,$C4,$A8,$B9,$71,$AC,$9D,$FF,$C3,$AC,$71,$C4,$4C,$0C,$A4,$20,$96,$A4,$4C,$00,$A4,$C9
        BYTE $60,$B0,$04,$18,$7D,$40,$C4,$9D,$01,$C4,$BD,$00,$C4,$9D,$10,$C4,$BD,$FF,$C3,$9D,$11,$C4,$B1,$FB
        BYTE $C9,$FF,$F0,$0F,$98,$18,$65,$FB,$9D,$FD,$C3,$A5,$FC,$69,$00,$9D,$FE,$C3,$60,$4C,$96,$A4,$BD,$4F
        BYTE $C4,$85,$FD,$BD,$50,$C4,$85,$FE,$BC,$FC,$C3,$B1,$FD,$C8,$C9,$FD,$90,$2C,$F0,$13,$C9,$FE,$D0,$09
        BYTE $B1,$FD,$9D,$40,$C4,$C8,$4C,$A3,$A4,$B1,$FD,$A8,$4C,$A3,$A4,$B1,$FD,$C8,$48,$98,$9D,$FC,$C3,$68
        BYTE $A8,$B9,$30,$B1,$9D,$FD,$C3,$B9,$56,$B1,$9D,$FE,$C3,$60,$48,$98,$9D,$FC,$C3,$68,$A8,$B9,$36,$AF
        BYTE $9D,$FD,$C3,$B9,$33,$B0,$9D,$FE,$C3,$60,$AE,$75,$C4,$AC,$76,$C4,$30,$48,$A9,$FF,$8D,$76,$C4,$AD
        BYTE $77,$C4,$F0,$08,$B9,$F1,$AC,$CD,$78,$C4,$90,$36,$B9,$F1,$AC,$8D,$78,$C4,$B9,$D7,$AC,$8D,$7A,$C4
        BYTE $B9,$E4,$AC,$8D,$7B,$C4,$A9,$01,$8D,$77,$C4,$8D,$79,$C4,$A9,$FF,$9D,$51,$C4,$AD,$6B,$C4,$3D,$E3
        BYTE $A5,$8D,$6B,$C4,$A9,$0F,$9D,$05,$D4,$A9,$00,$9D,$06,$D4,$9D,$04,$D4,$60,$AD,$77,$C4,$F0,$72,$CE
        BYTE $79,$C4,$D0,$6D,$AD,$7A,$C4,$85,$FB,$AD,$7B,$C4,$85,$FC,$A0,$00,$AD,$77,$C4,$30,$24,$A9,$FF,$8D
        BYTE $77,$C4,$B1,$FB,$9D,$05,$D4,$C8,$B1,$FB,$9D,$06,$D4,$C8,$B1,$FB,$0A,$0A,$0A,$0A,$9D,$02,$D4,$B1
        BYTE $FB,$4A,$4A,$4A,$4A,$9D,$03,$D4,$C8,$B1,$FB,$F0,$35,$8D,$71,$C4,$C8,$B1,$FB,$8C,$6F,$C4,$A8,$B9
        BYTE $F2,$A5,$9D,$00,$D4,$B9,$53,$A6,$9D,$01,$D4,$AC,$6F,$C4,$C8,$B1,$FB,$8D,$79,$C4,$AD,$71,$C4,$9D
        BYTE $04,$D4,$C8,$98,$18,$65,$FB,$8D,$7A,$C4,$A5,$FC,$69,$00,$8D,$7B,$C4,$60,$A9,$00,$8D,$77,$C4,$9D
        BYTE $51,$C4,$9D,$06,$D4,$A9,$0F,$9D,$05,$D4,$A9,$FE,$9D,$25,$C4,$BD,$29,$C4,$9D,$02,$D4,$BD,$2A,$C4
        BYTE $9D,$03,$D4,$60,$01,$00,$00,$00,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$04,$FE,$00,$00,$00,$00
        BYTE $00,$00,$FD,$00,$00,$00,$00,$00,$00,$FB,$16,$27,$39,$4B,$5F,$74,$8A,$A1,$BA,$D4,$F0,$0E,$2D,$4E
        BYTE $71,$96,$BE,$E7,$14,$42,$74,$A9,$E0,$1B,$5A,$9C,$E2,$2D,$7B,$CF,$27,$85,$E8,$51,$C1,$37,$B4,$38
        BYTE $C4,$59,$F7,$9D,$4E,$0A,$D0,$A2,$81,$6D,$67,$70,$89,$B2,$ED,$3B,$9C,$13,$A0,$45,$02,$DA,$CE,$E0
        BYTE $11,$64,$DA,$76,$39,$26,$40,$89,$04,$B4,$9C,$C0,$23,$C8,$B4,$EB,$72,$4C,$80,$12,$08,$68,$39,$80
        BYTE $45,$90,$68,$D6,$E3,$99,$00,$24,$10,$FF,$FF,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$02,$02
        BYTE $02,$02,$02,$02,$02,$03,$03,$03,$03,$03,$04,$04,$04,$04,$05,$05,$05,$06,$06,$06,$07,$07,$08,$08
        BYTE $09,$09,$0A,$0A,$0B,$0C,$0D,$0D,$0E,$0F,$10,$11,$12,$13,$14,$15,$17,$18,$1A,$1B,$1D,$1F,$20,$22
        BYTE $24,$27,$29,$2B,$2E,$31,$34,$37,$3A,$3E,$41,$45,$49,$4E,$52,$57,$5C,$62,$68,$6E,$75,$7C,$83,$8B
        BYTE $93,$9C,$A5,$AF,$B9,$C4,$D0,$DD,$EA,$F8,$FF,$FF,$07,$07,$07,$07,$00,$00,$00,$00,$06,$05,$05,$09
        BYTE $22,$07,$07,$07,$07,$00,$00,$00,$00,$06,$05,$8A,$09,$22,$07,$07,$07,$07,$0A,$0A,$0A,$00,$00,$00
        BYTE $00,$06,$07,$33,$08,$0A,$22,$0B,$07,$07,$07,$07,$05,$00,$00,$00,$00,$06,$33,$07,$06,$09,$0A,$07
        BYTE $07,$07,$07,$07,$07,$07,$00,$00,$00,$00,$06,$05,$07,$06,$09,$22,$07,$07,$07,$07,$06,$07,$05,$09
        BYTE $22,$A5,$A5,$A5,$A5,$64,$B7,$F8,$F0,$65,$65,$44,$85,$82,$F5,$F5,$F5,$F5,$64,$B7,$F8,$F0,$65,$54
        BYTE $68,$85,$72,$B5,$B5,$B5,$B5,$A8,$A8,$A8,$64,$B7,$F8,$F0,$68,$75,$93,$68,$88,$92,$0B,$F5,$F5,$F5
        BYTE $F5,$6A,$64,$B7,$F8,$F0,$65,$93,$75,$55,$85,$0A,$B5,$B5,$B5,$B5,$F5,$F5,$F5,$64,$B7,$F8,$F0,$65
        BYTE $65,$75,$55,$85,$72,$F5,$F5,$F5,$F5,$65,$75,$54,$85,$72,$01,$05,$07,$0A,$0F,$12,$12,$19,$05,$05
        BYTE $05,$05,$05,$20,$24,$26,$29,$0F,$12,$12,$19,$05,$05,$05,$05,$05,$01,$05,$07,$0A,$01,$0A,$05,$0F
        BYTE $12,$12,$19,$2E,$05,$31,$2E,$2E,$05,$05,$20,$24,$26,$29,$33,$0F,$12,$12,$19,$05,$31,$05,$05,$05
        BYTE $05,$01,$05,$07,$0A,$20,$29,$24,$0F,$12,$12,$19,$05,$05,$05,$05,$05,$05,$20,$24,$29,$26,$05,$05
        BYTE $05,$05,$05,$01,$06,$06,$09,$00,$0E,$0E,$00,$10,$15,$15,$10,$18,$0E,$0E,$0E,$0E,$00,$0E,$0E,$00
        BYTE $10,$15,$1C,$10,$18,$01,$06,$06,$09,$20,$20,$20,$00,$0E,$0E,$00,$24,$28,$00,$24,$24,$18,$2C,$0E
        BYTE $0E,$0E,$0E,$0E,$00,$0E,$0E,$00,$10,$00,$28,$10,$10,$2C,$01,$06,$06,$09,$0E,$0E,$0E,$00,$0E,$0E
        BYTE $00,$10,$15,$28,$10,$10,$18,$0E,$0E,$0E,$0E,$10,$28,$15,$10,$18,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$0F,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0F,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$34,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$0F,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0F,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$0F,$00,$00,$00,$00,$00,$00,$00,$00,$00,$12,$00,$00,$12,$0A,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$12,$00,$1E,$12,$10,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$10,$18,$18,$10
        BYTE $1E,$00,$00,$00,$00,$00,$00,$00,$00,$00,$12,$10,$00,$12,$12,$1E,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$12,$00,$00,$12,$12,$10,$00,$00,$00,$00,$12,$00,$00,$12,$08,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$05,$00,$00,$05,$05,$00,$00,$00,$00,$00,$00,$00,$00,$05,$00,$08,$05,$06,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$07,$00,$06,$07,$07,$06,$06,$00,$00,$00,$00,$00,$00,$00,$00,$00,$05
        BYTE $06,$00,$05,$05,$06,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$05,$00,$00,$05,$05,$06,$00,$00
        BYTE $00,$00,$05,$00,$00,$05,$05,$00,$00,$00,$00,$00,$00,$00,$00,$03,$00,$00,$03,$03,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$03,$00,$05,$03,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$04,$00,$04,$04
        BYTE $04,$04,$05,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$04,$00,$03,$03,$05,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$03,$00,$00,$03,$03,$04,$00,$00,$00,$00,$03,$00,$00,$03,$03,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$18,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$18,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$18,$00,$00,$00,$00,$01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01
        BYTE $01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$00,$00,$00,$00,$01,$01
        BYTE $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
        BYTE $01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$80,$80
        BYTE $80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$00,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$00,$80,$00
        BYTE $80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$00,$80,$80,$00,$80,$80,$80,$80,$80,$80,$80
        BYTE $80,$80,$80,$80,$00,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80
        BYTE $80,$00,$80,$80,$80,$80,$80,$80,$80,$80,$00,$00,$81,$41,$41,$FF,$41,$FF,$81,$41,$FF,$81,$41,$81
        BYTE $41,$FF,$81,$80,$FF,$81,$41,$41,$81,$81,$80,$FF,$81,$81,$80,$81,$81,$80,$FF,$81,$41,$21,$FF,$21
        BYTE $FF,$81,$21,$FF,$81,$41,$81,$21,$FF,$81,$41,$FF,$11,$FF,$81,$41,$81,$81,$81,$80,$FF,$00,$CC,$9F
        BYTE $00,$00,$00,$00,$D4,$00,$00,$D8,$A1,$CE,$00,$00,$CC,$CA,$00,$D8,$AD,$A8,$CC,$CA,$CA,$00,$D8,$D4
        BYTE $D4,$D8,$D4,$D4,$00,$CC,$9F,$00,$00,$00,$00,$D4,$00,$00,$D8,$A1,$CE,$00,$00,$D0,$00,$00,$00,$00
        BYTE $D6,$A3,$D0,$CC,$CA,$C8,$00,$00,$88,$01,$83,$08,$FF,$83,$08,$FF,$88,$02,$83,$08,$FF,$88,$FF,$83
        BYTE $0A,$30,$30,$FF,$82,$0A,$FF,$86,$60,$60,$FF,$85,$64,$64,$FF,$86,$50,$50,$FF,$84,$3C,$3C,$FF,$83
        BYTE $08,$18,$FF,$82,$10,$FF,$00,$00,$00,$00,$7F,$00,$00,$7F,$00,$00,$00,$00,$7F,$00,$00,$00,$40,$34
        BYTE $F8,$08,$12,$40,$28,$00,$00,$04,$FC,$19,$00,$05,$FB,$1D,$00,$06,$FA,$21,$00,$08,$F8,$25,$00,$40
        BYTE $F0,$00,$40,$28,$00,$00,$90,$00,$78,$78,$30,$60,$FF,$90,$00,$78,$48,$78,$48,$FF,$90,$00,$06,$1E
        BYTE $FF,$90,$00,$78,$78,$60,$70,$FF,$90,$00,$78,$78,$78,$78,$78,$78,$78,$38,$FF,$90,$00,$78,$68,$78
        BYTE $68,$FF,$90,$00,$78,$78,$78,$58,$FF,$90,$00,$06,$32,$FF,$90,$00,$78,$78,$78,$78,$FF,$90,$00,$78
        BYTE $78,$78,$78,$FF,$90,$00,$78,$78,$78,$18,$78,$08,$FF,$90,$00,$78,$78,$10,$78,$78,$10,$FF,$90,$00
        BYTE $78,$28,$FF,$90,$00,$78,$28,$78,$28,$FF,$90,$00,$78,$28,$78,$28,$FF,$00,$D0,$04,$0B,$0B,$0B,$55
        BYTE $00,$B0,$1C,$28,$28,$D8,$D8,$0A,$B0,$38,$00,$9A,$00,$C0,$04,$0B,$0B,$0B,$52,$00,$C0,$10,$0B,$0B
        BYTE $0B,$0B,$0B,$0B,$0B,$0B,$00,$B0,$32,$DE,$DE,$22,$22,$28,$C0,$16,$0E,$0E,$0E,$0E,$00,$A0,$31,$33
        BYTE $A6,$00,$D0,$04,$07,$07,$07,$49,$00,$B0,$14,$1C,$1C,$E4,$E4,$42,$D0,$04,$08,$08,$08,$08,$44,$44
        BYTE $00,$D0,$14,$24,$24,$24,$DC,$DC,$DC,$52,$D0,$06,$2B,$DA,$00,$D0,$16,$36,$36,$CA,$CA,$60,$D0,$34
        BYTE $C6,$C6,$3A,$3A,$67,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF,$FF,$00,$00,$00,$FE,$FF
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF,$FF,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FE,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$FF,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF,$FF,$FF,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$FF,$FF,$00,$00,$00,$FF,$FF,$00,$00,$00,$06,$0C,$12,$18,$24,$30,$60
        BYTE $07,$0E,$15,$1C,$2A,$38,$54,$70,$07,$0E,$15,$1C,$2A,$38,$70,$07,$08,$0F,$16,$17,$1E,$25,$2D,$34
        BYTE $3C,$78,$08,$10,$18,$20,$30,$40,$60,$80,$05,$0A,$0F,$14,$1E,$28,$50,$7C,$BE,$F2,$18,$5A,$98,$C4
        BYTE $06,$3E,$6E,$A6,$D8,$06,$48,$82,$A8,$DF,$1D,$B1,$B1,$B1,$B2,$B2,$B2,$B2,$B3,$B3,$B3,$B3,$B3,$B4
        BYTE $B4,$B4,$B4,$B4,$B5,$00,$0D,$1A,$2C,$3B,$4C,$00,$07,$0F,$16,$21,$29,$07,$07,$07,$07,$07,$07,$FE
        BYTE $0E,$69,$76,$86,$AB,$E8,$04,$20,$BD,$DF,$F2,$29,$AC,$AD,$AD,$AD,$AD,$AD,$AD,$AE,$AE,$AE,$AE,$AE
        BYTE $AF,$01,$03,$00,$00,$02,$04,$03,$05,$05,$05,$00,$01,$05,$03,$00,$40,$41,$4D,$01,$41,$44,$01,$41
        BYTE $3B,$01,$40,$3B,$01,$00,$09,$57,$80,$81,$57,$01,$21,$45,$01,$81,$55,$01,$21,$43,$01,$81,$53,$01
        BYTE $21,$40,$01,$81,$50,$01,$21,$3D,$01,$81,$4E,$01,$21,$3A,$01,$81,$4C,$01,$21,$37,$01,$81,$49,$01
        BYTE $21,$35,$01,$81,$47,$01,$21,$32,$01,$81,$45,$01,$21,$2F,$01,$81,$43,$01,$21,$2C,$01,$81,$40,$01
        BYTE $21,$29,$01,$81,$3E,$01,$21,$27,$01,$81,$3C,$01,$21,$24,$01,$81,$39,$01,$21,$21,$01,$20,$21,$0C
        BYTE $00,$02,$00,$80,$81,$5D,$01,$81,$57,$01,$80,$57,$02,$00,$02,$00,$80,$41,$5C,$01,$41,$5A,$01,$41
        BYTE $57,$01,$40,$57,$02,$00,$06,$02,$80,$81,$4E,$01,$81,$4B,$01,$81,$47,$01,$81,$44,$01,$81,$40,$01
        BYTE $81,$3D,$01,$81,$3A,$01,$81,$36,$01,$81,$33,$01,$81,$2F,$01,$80,$2F,$04,$00,$09,$08,$80,$41,$1E
        BYTE $01,$41,$19,$01,$81,$41,$02,$81,$3E,$02,$81,$3C,$02,$81,$39,$02,$81,$36,$02,$81,$34,$02,$81,$31
        BYTE $02,$81,$2E,$02,$81,$2C,$02,$81,$29,$02,$81,$26,$02,$81,$24,$02,$81,$21,$02,$81,$1E,$02,$81,$1C
        BYTE $02,$81,$19,$02,$80,$19,$10,$00,$08,$65,$80,$41,$3C,$02,$41,$40,$02,$41,$43,$02,$41,$48,$02,$41
        BYTE $4C,$02,$41,$4F,$02,$41,$54,$02,$40,$54,$08,$00,$08,$86,$40,$41,$48,$04,$41,$4C,$04,$41,$4F,$04
        BYTE $41,$54,$04,$41,$4F,$04,$41,$54,$04,$41,$58,$04,$40,$58,$0A,$00,$0A,$09,$80,$81,$53,$02,$21,$3E
        BYTE $02,$81,$50,$02,$21,$3C,$02,$81,$4E,$02,$21,$3A,$02,$81,$4B,$02,$21,$39,$02,$81,$48,$02,$21,$37
        BYTE $02,$81,$46,$02,$21,$35,$02,$81,$43,$02,$21,$33,$02,$81,$40,$02,$21,$31,$02,$81,$3D,$02,$21,$2F
        BYTE $02,$81,$3B,$02,$21,$2D,$02,$81,$38,$02,$21,$2B,$02,$81,$35,$02,$21,$29,$02,$81,$32,$02,$21,$27
        BYTE $02,$81,$30,$02,$21,$25,$02,$81,$2D,$02,$21,$23,$02,$81,$2A,$02,$21,$21,$02,$81,$27,$02,$21,$1F
        BYTE $02,$81,$25,$02,$21,$1D,$02,$81,$22,$02,$21,$1B,$02,$81,$1F,$02,$21,$19,$02,$81,$1C,$02,$21,$17
        BYTE $02,$81,$1A,$02,$21,$15,$02,$81,$17,$02,$21,$13,$02,$81,$14,$02,$21,$11,$02,$81,$12,$02,$21,$0F
        BYTE $02,$20,$0F,$1E,$00,$05,$C4,$80,$41,$45,$0C,$41,$40,$0C,$41,$45,$0C,$41,$40,$0C,$41,$45,$0C,$41
        BYTE $40,$0C,$41,$45,$0C,$41,$40,$0C,$41,$45,$04,$40,$45,$04,$00,$03,$00,$80,$41,$41,$01,$41,$3E,$01
        BYTE $41,$3A,$01,$41,$36,$01,$40,$36,$02,$00,$05,$01,$80,$21,$58,$01,$81,$5D,$01,$21,$52,$01,$81,$5A
        BYTE $01,$21,$4C,$01,$81,$56,$01,$21,$47,$01,$81,$53,$01,$21,$41,$01,$81,$4F,$01,$21,$3B,$01,$81,$4C
        BYTE $01,$21,$36,$01,$81,$49,$01,$21,$30,$01,$81,$45,$01,$80,$45,$02,$00,$02,$01,$80,$11,$4A,$01,$11
        BYTE $4F,$01,$10,$4F,$03,$00,$4F,$6D,$89,$A5,$C1,$E5,$07,$26,$3B,$4C,$5F,$62,$74,$87,$9C,$A3,$AA,$B1
        BYTE $B8,$BF,$C6,$CD,$D4,$E7,$FA,$0D,$20,$33,$46,$4D,$54,$5B,$62,$69,$70,$77,$7E,$83,$88,$90,$97,$9F
        BYTE $A7,$AC,$B3,$BA,$C1,$C8,$D1,$D8,$E1,$E9,$07,$23,$3F,$5B,$7A,$97,$AF,$BD,$C7,$D7,$E1,$E7,$ED,$F3
        BYTE $F6,$08,$1B,$30,$39,$41,$4A,$52,$5B,$63,$6C,$74,$87,$9A,$9E,$A2,$AB,$B3,$BC,$C4,$CD,$D5,$DE,$E6
        BYTE $EA,$F0,$F6,$FA,$00,$06,$0C,$11,$16,$1B,$21,$2A,$32,$3B,$43,$61,$7D,$99,$B5,$D6,$F5,$11,$27,$39
        BYTE $4D,$56,$5B,$60,$63,$75,$88,$9D,$AE,$BF,$D0,$E1,$F2,$FD,$0A,$17,$24,$2B,$34,$45,$56,$67,$78,$89
        BYTE $9A,$A2,$AA,$AF,$B7,$BF,$C4,$CF,$DA,$E5,$F6,$FD,$06,$1C,$30,$44,$64,$7D,$94,$AB,$BC,$C9,$D6,$E3
        BYTE $F0,$FD,$00,$12,$34,$58,$61,$6B,$74,$7D,$86,$90,$99,$A1,$AC,$B7,$C3,$CF,$DB,$F5,$FC,$03,$0C,$16
        BYTE $1F,$28,$31,$3B,$44,$4C,$55,$5E,$68,$72,$79,$80,$89,$91,$99,$B7,$D3,$EF,$0B,$27,$41,$5B,$6E,$7D
        BYTE $90,$93,$A5,$B8,$CD,$D6,$E0,$E9,$F3,$FC,$06,$0F,$17,$23,$2F,$45,$4D,$55,$5E,$68,$71,$7B,$84,$8E
        BYTE $97,$9F,$A4,$AA,$AF,$B5,$BA,$BF,$C5,$CD,$D5,$DE,$E5,$ED,$0B,$28,$4B,$6C,$8A,$B5,$B5,$B5,$B5,$B5
        BYTE $B5,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B7,$B7,$B7,$B7
        BYTE $B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B8
        BYTE $B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9
        BYTE $B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$BA,$BA,$BA,$BA,$BA,$BA,$BA
        BYTE $BA,$BA,$BA,$BA,$BA,$BA,$BA,$BA,$BA,$BA,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB
        BYTE $BB,$BB,$BB,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC
        BYTE $BC,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE
        BYTE $BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF
        BYTE $BF,$BF,$BF,$BF,$BF,$BF,$BF,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C1
        BYTE $C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1
        BYTE $C1,$C1,$C1,$C2,$C2,$C2,$C2,$C2,$9E,$AE,$C1,$CF,$DC,$F5,$12,$15,$1C,$23,$2A,$31,$38,$3D,$44,$4B
        BYTE $61,$74,$87,$8E,$95,$9C,$A3,$AA,$AF,$B6,$BD,$C2,$C7,$CC,$D1,$D8,$DF,$E6,$EB,$EF,$F3,$F7,$C2,$C2
        BYTE $C2,$C2,$C2,$C2,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        BYTE $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$00,$01,$02,$03,$04,$05,$FE,$FC,$05,$FE,$FE,$05
        BYTE $FE,$00,$05,$05,$FE,$F9,$05,$06,$FE,$F9,$07,$08,$FE,$EF,$08,$FE,$F6,$08,$FE,$F2,$08,$FE,$F4,$08
        BYTE $FE,$F6,$08,$09,$FE,$FB,$00,$01,$02,$03,$FE,$00,$04,$05,$FE,$FC,$05,$FE,$FE,$05,$FE,$00,$05,$05
        BYTE $FE,$F9,$05,$06,$FF,$14,$0A,$0B,$0C,$0D,$0E,$0F,$10,$11,$12,$13,$14,$15,$FE,$00,$16,$17,$18,$19
        BYTE $16,$FE,$02,$16,$FE,$FB,$18,$FE,$05,$19,$0A,$FE,$00,$0B,$0C,$0D,$1A,$1A,$1B,$FE,$02,$1B,$FE,$00
        BYTE $1A,$1A,$FE,$05,$1A,$FE,$0B,$1B,$FF,$0C,$1A,$1A,$1A,$1A,$1C,$1D,$1E,$1F,$20,$21,$22,$23,$FE,$00
        BYTE $24,$25,$26,$27,$24,$28,$29,$2A,$FE,$FF,$1B,$1B,$1B,$1B,$2B,$2C,$2D,$2E,$2F,$30,$31,$32,$FF,$0C
        BYTE $33,$34,$35,$36,$37,$38,$FE,$FC,$38,$FE,$FE,$38,$FE,$00,$38,$38,$FE,$05,$38,$39,$FE,$05,$3A,$3B
        BYTE $3B,$3B,$FE,$0A,$3B,$FE,$05,$3B,$FE,$03,$3B,$3C,$3D,$3E,$3F,$40,$FE,$FB,$33,$34,$35,$36,$FE,$00
        BYTE $37,$38,$FE,$FC,$38,$FE,$FE,$38,$FE,$00,$38,$38,$FE,$05,$38,$39,$FF,$14,$41,$42,$43,$44,$45,$46
        BYTE $47,$48,$49,$4A,$4B,$4C,$FE,$00,$4D,$4E,$FE,$02,$4E,$FE,$00,$4D,$FE,$05,$4D,$FE,$00,$4E,$FE,$02
        BYTE $4E,$FE,$FF,$4E,$4F,$4F,$4F,$50,$41,$FE,$00,$42,$43,$44,$4D,$4D,$4E,$FE,$02,$4E,$FE,$00,$4D,$4D
        BYTE $FE,$05,$4D,$FE,$FF,$4E,$FF,$0C,$4D,$4D,$4D,$4D,$51,$52,$53,$54,$55,$56,$57,$58,$FE,$00,$59,$5A
        BYTE $5B,$5C,$5A,$5D,$5E,$5F,$60,$61,$62,$63,$FE,$FF,$4E,$4E,$4E,$4E,$FE,$00,$51,$52,$53,$54,$64,$65
        BYTE $66,$67,$FF,$0C,$68,$69,$6A,$6B,$6C,$6D,$FE,$FC,$6D,$6D,$FE,$00,$6D,$6D,$FE,$FE,$6D,$6E,$FE,$FE
        BYTE $6F,$70,$FE,$00,$70,$FE,$03,$70,$FE,$05,$70,$FE,$FC,$70,$FE,$FE,$70,$71,$72,$73,$74,$74,$FE,$FB
        BYTE $68,$69,$6A,$6B,$FE,$00,$6C,$6D,$FE,$FC,$6D,$6D,$FE,$00,$6D,$6D,$FE,$FE,$6D,$6E,$FF,$12,$75,$76
        BYTE $77,$78,$79,$7A,$7B,$7B,$79,$7A,$7C,$7D,$FE,$00,$7E,$FE,$02,$7E,$FE,$04,$7E,$FE,$02,$7E,$FE,$00
        BYTE $7E,$7E,$FE,$02,$7E,$FE,$03,$7E,$7F,$FE,$05,$7F,$80,$81,$75,$FE,$00,$76,$77,$78,$79,$7A,$7B,$7B
        BYTE $82,$83,$7C,$7D,$FF,$0C,$84,$84,$84,$84,$85,$86,$87,$87,$85,$86,$88,$89,$FE,$00,$8A,$FE,$02,$8A
        BYTE $8B,$8C,$8D,$8E,$FE,$04,$8E,$8F,$90,$FE,$06,$90,$91,$92,$93,$93,$93,$93,$FE,$00,$85,$86,$87,$87
        BYTE $94,$95,$88,$89,$FF,$0C,$96,$97,$98,$99,$9A,$9B,$FE,$08,$9B,$FE,$0A,$9B,$FE,$00,$9B,$9B,$FE,$05
        BYTE $9B,$9C,$FE,$05,$9D,$9E,$9F,$A0,$A1,$9E,$A2,$9E,$FE,$07,$96,$97,$98,$99,$FE,$00,$9A,$9B,$FE,$08
        BYTE $9B,$FE,$0A,$9B,$FE,$00,$9B,$9B,$FE,$05,$9B,$9C,$FF,$14,$A3,$A4,$A5,$A6,$A7,$A8,$A9,$AA,$AB,$AC
        BYTE $AD,$AE,$FE,$00,$AF,$B0,$FE,$FB,$B0,$FE,$FF,$AF,$B1,$B2,$B3,$FE,$00,$B0,$A3,$A4,$A5,$A6,$B4,$B4
        BYTE $FE,$01,$B4,$FE,$03,$B4,$FE,$05,$B4,$B4,$B4,$FE,$04,$B4,$FF,$0C,$B5,$B6,$B5,$B6,$B7,$B8,$B9,$BA
        BYTE $BB,$BC,$BD,$BE,$FE,$00,$BF,$C0,$FE,$FB,$C0,$FE,$FF,$BF,$C1,$C2,$FE,$04,$C1,$FE,$00,$C0,$C3,$C4
        BYTE $C3,$C4,$B7,$B8,$B9,$BA,$C5,$C6,$FE,$05,$B7,$C7,$FF,$0C,$C8,$C9,$CA,$CB,$CC,$CD,$FE,$08,$CD,$FE
        BYTE $0A,$CD,$FE,$00,$CD,$CD,$FE,$05,$CD,$CE,$FE,$05,$CF,$D0,$FE,$0A,$D0,$FE,$0C,$D0,$FE,$0D,$D0,$FE
        BYTE $0A,$D0,$FE,$0F,$D0,$D1,$FE,$07,$C8,$C9,$CA,$CB,$FE,$00,$CC,$CD,$FE,$08,$CD,$FE,$0A,$CD,$FE,$00
        BYTE $CD,$CD,$FE,$05,$CD,$CE,$FF,$14,$D2,$D3,$D4,$D5,$D6,$D7,$D8,$D9,$DA,$DB,$DC,$DD,$FE,$00,$DE,$DF
        BYTE $FE,$F9,$DF,$FE,$FF,$DE,$FE,$00,$DE,$FE,$F9,$DF,$FE,$02,$DE,$FE,$F9,$DF,$D2,$FE,$00,$D3,$D4,$D5
        BYTE $E0,$E0,$FE,$01,$E0,$FE,$03,$E0,$FE,$05,$E0,$E0,$E0,$FE,$04,$E0,$FF,$0C,$E1,$E2,$E1,$E2,$E3,$E4
        BYTE $E5,$E6,$E7,$E8,$E9,$EA,$FE,$00,$EB,$EC,$ED,$EE,$ED,$EF,$F0,$F1,$F2,$F3,$F2,$F3,$E3,$E4,$E5,$E6
        BYTE $F4,$F5,$FE,$05,$F4,$F6,$FF,$0C,$F7,$F8,$FE,$00,$F9,$FA,$FE,$08,$FA,$FE,$0A,$FA,$FE,$00,$FA,$FA
        BYTE $FE,$01,$FA,$FB,$FC,$FD,$00,$FE,$00,$FD,$00,$FE,$08,$FD,$00,$FE,$05,$FD,$00,$FE,$01,$FD,$00,$FE
        BYTE $08,$FD,$00,$FD,$01,$FD,$02,$FD,$03,$FD,$04,$FD,$05,$FF,$02,$FD,$06,$FD,$06,$FE,$00,$FD,$07,$FD
        BYTE $08,$FD,$09,$FD,$0A,$FD,$0B,$FD,$0C,$FD,$0D,$FD,$0E,$FD,$0F,$FE,$FE,$FD,$0F,$FE,$FD,$FD,$0F,$FD
        BYTE $0F,$FD,$0F,$FE,$FE,$FD,$0F,$FE,$FD,$FD,$0F,$FE,$FC,$FD,$0F,$FD,$10,$FD,$11,$FE,$F7,$FD,$11,$FE
        BYTE $02,$FD,$11,$FF,$04,$FE,$FC,$FD,$10,$FD,$10,$FE,$FC,$FD,$12,$FD,$13,$FD,$14,$FD,$15,$FD,$16,$FD
        BYTE $17,$FD,$18,$FD,$19,$FD,$1A,$FD,$1B,$FD,$1C,$FD,$1D,$FD,$1E,$FD,$1F,$FD,$20,$FD,$21,$FD,$22,$FD
        BYTE $23,$FD,$24,$FD,$25,$FF,$06,$62,$0C,$63,$01,$80,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C
        BYTE $C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$FF,$62,$0D,$80,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C
        BYTE $C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$FF,$62,$0E,$80,$C0,$1C,$C1,$1C
        BYTE $1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$FF,$62,$0F,$80
        BYTE $C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C
        BYTE $FF,$62,$0F,$80,$C0,$1C,$C1,$28,$C2,$1C,$C1,$28,$C3,$1C,$C1,$28,$C2,$1C,$C1,$28,$C0,$1C,$C1,$28
        BYTE $C2,$1C,$C1,$28,$C3,$1C,$C1,$28,$C2,$1C,$C1,$23,$FF,$80,$C0,$1C,$C1,$28,$C2,$1C,$C1,$28,$C3,$1C
        BYTE $C1,$28,$C2,$1C,$C1,$28,$C0,$1C,$C1,$28,$C2,$1C,$C1,$28,$C3,$1C,$C1,$28,$C2,$1C,$C1,$23,$FF,$80
        BYTE $C0,$1E,$C1,$2A,$C2,$1E,$C1,$2A,$C3,$1E,$C1,$2A,$C2,$1E,$C1,$2A,$C0,$1E,$C1,$2A,$C2,$1E,$C1,$2A
        BYTE $C3,$1E,$2A,$1E,$25,$FF,$62,$0D,$63,$08,$81,$C0,$1F,$C1,$2B,$C3,$1F,$C1,$2B,$C0,$1F,$26,$C3,$1F
        BYTE $C1,$2B,$FF,$81,$C0,$26,$C1,$32,$C3,$26,$C1,$32,$C0,$26,$2D,$C3,$26,$C1,$32,$FF,$81,$C0,$1F,$C1
        BYTE $2B,$C3,$1F,$C1,$2B,$C0,$1F,$26,$80,$C3,$1F,$1F,$2B,$2B,$FF,$86,$60,$FF,$80,$C4,$18,$82,$60,$80
        BYTE $18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$FF,$80,$C4,$18,$60,$18,$60,$18,$60,$18,$60,$18,$18
        BYTE $18,$18,$18,$18,$18,$18,$FF,$80,$C5,$18,$18,$18,$18,$18,$18,$18,$18,$C6,$18,$18,$18,$18,$C7,$18
        BYTE $18,$18,$18,$FF,$84,$C8,$34,$3B,$83,$37,$FF,$83,$C8,$39,$3B,$85,$40,$FF,$84,$C8,$40,$3C,$83,$37
        BYTE $FF,$83,$C8,$39,$3E,$85,$42,$FF,$84,$C8,$43,$40,$83,$3B,$FF,$83,$C8,$3E,$3B,$85,$37,$FF,$84,$C8
        BYTE $39,$3C,$83,$40,$FF,$83,$C8,$36,$3B,$85,$3F,$FF,$80,$C9,$24,$60,$2B,$60,$30,$60,$2B,$60,$28,$60
        BYTE $2B,$60,$30,$60,$2B,$60,$FF,$80,$C9,$2B,$60,$32,$60,$37,$60,$32,$60,$2B,$2F,$32,$37,$3B,$37,$32
        BYTE $2F,$FF,$80,$C9,$2D,$60,$34,$60,$39,$60,$34,$60,$30,$60,$34,$60,$39,$60,$34,$60,$FF,$80,$C9,$28
        BYTE $60,$2F,$60,$34,$60,$2F,$60,$28,$2B,$2F,$34,$37,$34,$2F,$2B,$FF,$80,$CA,$28,$2F,$34,$2F,$2B,$2F
        BYTE $34,$2F,$28,$2F,$34,$2F,$2B,$2F,$34,$2F,$FF,$80,$CA,$24,$2B,$30,$2B,$28,$2B,$30,$2B,$24,$2B,$30
        BYTE $2B,$28,$2B,$30,$2B,$FF,$84,$CB,$34,$3B,$83,$37,$FF,$83,$CB,$39,$3B,$85,$40,$FF,$84,$CB,$40,$3C
        BYTE $83,$37,$FF,$83,$CB,$39,$3E,$85,$42,$FF,$84,$CB,$43,$40,$83,$3B,$FF,$83,$CB,$3E,$3B,$85,$37,$FF
        BYTE $84,$CB,$39,$3C,$83,$40,$FF,$83,$CB,$36,$3B,$85,$3F,$FF,$85,$CC,$40,$43,$FF,$85,$CC,$3E,$60,$FF
        BYTE $84,$CC,$3C,$83,$40,$84,$45,$FF,$83,$CC,$43,$40,$85,$60,$FF,$84,$CC,$42,$83,$3E,$84,$39,$FF,$84
        BYTE $CC,$3B,$83,$40,$84,$43,$FF,$85,$CC,$40,$60,$FF,$84,$CB,$35,$3C,$83,$38,$FF,$83,$CB,$3A,$3C,$85
        BYTE $41,$FF,$84,$CB,$41,$3D,$83,$38,$FF,$83,$CB,$3A,$3F,$85,$43,$FF,$84,$CB,$3C,$81,$41,$83,$44,$41
        BYTE $FF,$85,$CB,$44,$83,$41,$3C,$FF,$84,$CB,$3D,$81,$41,$83,$46,$41,$FF,$84,$CB,$43,$81,$40,$85,$3C
        BYTE $FF,$62,$0C,$63,$14,$80,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A
        BYTE $C0,$1A,$C1,$1A,$1A,$1A,$FF,$62,$0D,$80,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A
        BYTE $C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$FF,$62,$0E,$80,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A
        BYTE $1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$FF,$62,$0F,$80,$C0,$1A,$C1,$1A,$1A,$1A
        BYTE $C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$FF,$62,$0F,$81,$C0,$1A
        BYTE $C2,$1A,$C3,$26,$80,$C2,$1A,$C1,$1A,$81,$C0,$1A,$80,$C2,$1A,$C0,$1A,$81,$C3,$26,$80,$C2,$1A,$C1
        BYTE $21,$FF,$81,$C0,$1A,$C2,$1A,$C3,$26,$80,$C2,$1A,$C1,$1A,$81,$C0,$1A,$80,$C2,$1A,$C0,$1A,$81,$C3
        BYTE $26,$80,$C2,$1A,$C1,$21,$FF,$81,$C0,$10,$C2,$10,$C3,$1C,$80,$C2,$10,$C1,$10,$81,$C0,$10,$C2,$10
        BYTE $80,$C3,$1C,$1C,$10,$17,$FF,$62,$0C,$63,$1B,$83,$C0,$15,$C1,$15,$C0,$15,$C1,$15,$FF,$83,$C0,$15
        BYTE $C1,$15,$C0,$15,$C1,$15,$FF,$83,$C0,$12,$C3,$12,$81,$C0,$12,$12,$80,$C3,$12,$12,$12,$12,$FF,$62
        BYTE $0C,$63,$26,$85,$C0,$13,$C1,$13,$FF,$85,$C0,$1C,$C1,$1C,$FF,$85,$C0,$18,$C1,$18,$FF,$85,$C0,$12
        BYTE $C1,$12,$FF,$87,$60,$FF,$80,$C4,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$FF
        BYTE $80,$C4,$18,$60,$18,$60,$18,$60,$18,$60,$18,$18,$18,$18,$18,$18,$18,$18,$FF,$80,$C5,$18,$18,$18
        BYTE $18,$18,$18,$18,$18,$C6,$18,$18,$18,$18,$C7,$18,$18,$18,$18,$FF,$84,$C8,$3E,$81,$39,$83,$35,$39
        BYTE $FF,$84,$C8,$3E,$81,$40,$85,$41,$FF,$84,$C8,$41,$81,$3E,$83,$3A,$3E,$FF,$84,$C8,$40,$81,$3C,$85
        BYTE $37,$FF,$84,$C8,$39,$81,$3E,$83,$41,$40,$FF,$84,$C8,$3E,$81,$39,$85,$35,$FF,$84,$C8,$37,$81,$3A
        BYTE $83,$3E,$3A,$FF,$84,$C8,$39,$81,$3D,$85,$40,$FF,$80,$C9,$26,$2D,$32,$2D,$29,$2D,$32,$2D,$26,$2D
        BYTE $32,$2D,$29,$2D,$32,$2D,$FF,$80,$C9,$22,$29,$2E,$29,$26,$29,$2E,$29,$22,$29,$2E,$29,$26,$29,$2E
        BYTE $29,$FF,$87,$CA,$2F,$FF,$87,$CA,$2E,$FF,$84,$CB,$3E,$81,$39,$83,$35,$39,$FF,$84,$CB,$3E,$81,$40
        BYTE $85,$41,$FF,$84,$CB,$41,$81,$3E,$83,$3A,$3E,$FF,$84,$CB,$40,$81,$3C,$85,$37,$FF,$84,$CB,$39,$81
        BYTE $3E,$83,$41,$40,$FF,$84,$CB,$3E,$81,$39,$85,$35,$FF,$84,$CB,$37,$81,$3A,$83,$3E,$3A,$FF,$84,$CB
        BYTE $39,$81,$3D,$85,$40,$FF,$87,$CC,$39,$FF,$86,$CC,$3A,$83,$3E,$FF,$86,$CC,$40,$83,$3C,$FF,$87,$CC
        BYTE $3E,$FF,$86,$CC,$41,$83,$3E,$FF,$86,$CC,$40,$83,$43,$FF,$86,$CC,$40,$83,$60,$FF,$85,$CC,$35,$3E
        BYTE $FF,$85,$CC,$3E,$3A,$FF,$85,$CC,$3A,$37,$FF,$86,$CC,$39,$83,$60,$FF,$84,$CB,$39,$81,$3E,$83,$41
        BYTE $45,$FF,$84,$CB,$41,$81,$3E,$85,$39,$FF,$84,$CB,$3A,$81,$3E,$83,$43,$3E,$FF,$84,$CB,$40,$81,$3D
        BYTE $85,$39,$FF,$62,$0C,$63,$14,$80,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D
        BYTE $1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$FF,$62,$0D,$80,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D
        BYTE $C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$FF,$62,$0E,$80,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D
        BYTE $C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$FF,$62,$0F,$80,$C0,$1D,$C1,$1D
        BYTE $1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$FF,$62,$0F,$81
        BYTE $C0,$1D,$C2,$1D,$80,$C3,$1D,$C1,$1D,$C2,$1D,$C1,$1D,$81,$C0,$1D,$80,$C2,$1D,$C1,$1D,$C3,$1D,$C1
        BYTE $1D,$C2,$1D,$C1,$1D,$FF,$81,$C0,$1D,$C2,$1D,$80,$C3,$1D,$C1,$1D,$C2,$1D,$C1,$1D,$81,$C0,$1D,$80
        BYTE $C2,$1D,$C1,$1D,$C3,$1D,$C1,$1D,$C2,$1D,$C1,$1D,$FF,$81,$C0,$1A,$C2,$1A,$80,$C3,$1A,$C1,$1A,$C2
        BYTE $1A,$C1,$1A,$81,$C0,$1A,$80,$C2,$1A,$C1,$1A,$C3,$1A,$1A,$1A,$1A,$FF,$62,$0D,$63,$26,$83,$C4,$1B
        BYTE $82,$C5,$1B,$80,$C6,$1B,$82,$C4,$1B,$80,$1B,$83,$C5,$1B,$FF,$83,$C4,$1D,$82,$C5,$1D,$80,$C6,$1D
        BYTE $82,$C4,$1D,$80,$1D,$83,$C5,$1D,$FF,$83,$C4,$26,$82,$C5,$26,$80,$C6,$26,$81,$C4,$26,$26,$80,$C5
        BYTE $26,$26,$26,$26,$FF,$62,$0C,$63,$2D,$85,$C4,$1B,$1B,$FF,$85,$C4,$1D,$1D,$FF,$85,$C4,$1F,$1F,$FF
        BYTE $86,$60,$FF,$80,$C7,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$FF,$80,$C7,$18
        BYTE $60,$18,$60,$18,$60,$18,$60,$18,$18,$18,$18,$18,$18,$18,$18,$FF,$80,$C8,$18,$18,$18,$18,$18,$18
        BYTE $18,$18,$C9,$18,$18,$18,$18,$CA,$18,$18,$18,$18,$FF,$81,$CB,$35,$3C,$80,$38,$35,$60,$81,$3F,$80
        BYTE $3C,$81,$3A,$38,$37,$FF,$81,$CB,$35,$3C,$80,$38,$35,$60,$81,$41,$80,$3F,$81,$3C,$3A,$38,$FF,$81
        BYTE $CB,$35,$3D,$80,$38,$35,$60,$81,$3D,$80,$3A,$81,$38,$35,$33,$FF,$81,$CB,$37,$3F,$80,$3A,$37,$60
        BYTE $81,$3D,$80,$3A,$81,$37,$35,$33,$FF,$81,$CB,$37,$40,$80,$3C,$37,$60,$81,$3C,$80,$3A,$81,$37,$34
        BYTE $37,$FF,$81,$60,$CC,$31,$60,$31,$60,$31,$60,$31,$FF,$82,$60,$81,$CD,$32,$35,$83,$3A,$81,$35,$82
        BYTE $60,$FF,$82,$60,$81,$CD,$33,$37,$83,$3C,$81,$37,$82,$60,$FF,$82,$60,$81,$CD,$37,$33,$83,$30,$81
        BYTE $33,$82,$60,$FF,$83,$CB,$38,$3C,$41,$3F,$FF,$84,$CB,$41,$81,$3F,$83,$3C,$38,$FF,$81,$CE,$35,$3C
        BYTE $80,$38,$35,$60,$81,$3F,$80,$3C,$81,$3A,$38,$37,$FF,$81,$CF,$35,$3C,$80,$38,$35,$60,$81,$3F,$80
        BYTE $3C,$81,$3A,$38,$37,$FF,$81,$CF,$35,$3C,$80,$38,$35,$60,$81,$41,$80,$3F,$81,$3C,$3A,$38,$FF,$81
        BYTE $CF,$35,$3D,$80,$38,$35,$60,$81,$3D,$80,$3A,$81,$38,$35,$33,$FF,$81,$CF,$37,$3F,$80,$3A,$37,$60
        BYTE $81,$3D,$80,$3A,$81,$37,$35,$33,$FF,$81,$CF,$37,$40,$80,$3C,$37,$60,$81,$3C,$80,$3A,$81,$37,$34
        BYTE $37,$FF,$84,$D0,$35,$83,$38,$84,$3D,$FF,$84,$D0,$3A,$83,$36,$84,$33,$FF,$85,$D0,$3D,$3A,$FF,$84
        BYTE $D0,$3B,$83,$38,$84,$33,$FF,$84,$D0,$36,$83,$33,$84,$3B,$FF,$85,$D0,$38,$33,$FF,$81,$D1,$31,$34
        BYTE $83,$39,$81,$34,$84,$60,$FF,$81,$D1,$32,$36,$83,$3B,$81,$36,$84,$60,$FF,$81,$D1,$36,$32,$83,$2F
        BYTE $81,$32,$84,$60,$FF,$81,$CE,$31,$3A,$80,$36,$31,$60,$81,$36,$80,$34,$81,$31,$2E,$31,$FF,$83,$CF
        BYTE $38,$3C,$41,$3F,$FF,$84,$CF,$41,$81,$3F,$83,$3C,$38,$FF,$62,$0C,$63,$39,$82,$C0,$18,$C1,$18,$C0
        BYTE $18,$C1,$18,$C0,$18,$C1,$18,$C0,$18,$C1,$18,$FF,$62,$0D,$82,$C0,$18,$C1,$18,$C0,$18,$C1,$18,$C0
        BYTE $18,$C1,$18,$C0,$18,$C1,$18,$FF,$62,$0E,$82,$C0,$18,$C1,$18,$C0,$18,$C1,$18,$C0,$18,$C1,$18,$C0
        BYTE $18,$C1,$18,$FF,$62,$0F,$82,$C0,$18,$C1,$18,$C0,$18,$C1,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80
        BYTE $18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$FF,$62,$0F,$82,$C0,$18,$C2,$18,$C3,$18,$C2,$24,$C0
        BYTE $18,$81,$C2,$18,$80,$C0,$18,$82,$C3,$18,$C2,$1F,$FF,$82,$C0,$18,$C2,$18,$C3,$18,$C2,$24,$C0,$18
        BYTE $81,$C2,$18,$80,$C0,$18,$82,$C3,$18,$C2,$1F,$FF,$82,$C0,$1A,$C2,$1A,$C3,$1A,$C2,$26,$C0,$1A,$C2
        BYTE $1A,$81,$C3,$1A,$80,$1A,$81,$21,$80,$21,$FF,$62,$0D,$63,$40,$85,$C0,$1B,$84,$1B,$80,$60,$81,$C4
        BYTE $13,$88,$60,$FF,$85,$C0,$18,$84,$18,$80,$60,$81,$C4,$13,$88,$60,$FF,$85,$C0,$13,$84,$13,$80,$60
        BYTE $81,$C4,$13,$88,$60,$FF,$85,$C0,$1A,$84,$1A,$80,$60,$81,$C4,$13,$88,$60,$FF,$85,$C0,$1B,$84,$1B
        BYTE $80,$60,$81,$C4,$13,$88,$60,$FF,$85,$C0,$14,$84,$14,$80,$60,$81,$C4,$13,$88,$60,$FF,$8A,$60,$FF
        BYTE $81,$C5,$18,$83,$60,$81,$18,$83,$60,$81,$18,$83,$60,$81,$18,$83,$60,$FF,$81,$C5,$18,$80,$60,$81
        BYTE $18,$80,$60,$81,$18,$80,$60,$81,$18,$80,$60,$81,$18,$80,$18,$81,$18,$80,$18,$81,$18,$80,$18,$81
        BYTE $18,$80,$18,$FF,$81,$C6,$18,$80,$18,$81,$18,$80,$18,$81,$18,$80,$18,$81,$18,$80,$18,$81,$C7,$18
        BYTE $80,$18,$81,$18,$80,$18,$81,$C8,$18,$80,$18,$81,$18,$80,$18,$FF,$87,$C9,$3C,$82,$37,$85,$33,$37
        BYTE $FF,$85,$C9,$3C,$82,$3E,$87,$3F,$85,$3E,$FF,$87,$C9,$3C,$82,$38,$85,$33,$38,$FF,$87,$C9,$3A,$82
        BYTE $35,$85,$32,$35,$FF,$87,$C9,$37,$82,$3C,$85,$3F,$3E,$FF,$85,$C9,$3C,$82,$3A,$87,$37,$85,$33,$FF
        BYTE $87,$C9,$35,$82,$38,$85,$3C,$38,$FF,$87,$C9,$37,$82,$3B,$89,$3E,$FF,$84,$60,$82,$CA,$3F,$3C,$38
        BYTE $33,$86,$60,$FF,$84,$60,$82,$CA,$41,$3C,$38,$35,$86,$60,$FF,$84,$60,$82,$CA,$40,$3D,$39,$3D,$40
        BYTE $83,$60,$FF,$84,$60,$82,$CA,$42,$3D,$39,$3D,$42,$83,$60,$FF,$84,$60,$82,$CA,$45,$42,$60,$42,$45
        BYTE $83,$60,$FF,$82,$CB,$2B,$81,$60,$82,$2B,$80,$60,$81,$2B,$80,$60,$82,$2B,$81,$60,$82,$2B,$80,$60
        BYTE $81,$2B,$80,$60,$FF,$87,$CC,$30,$37,$85,$33,$FF,$87,$CC,$35,$33,$85,$32,$FF,$87,$CD,$3C,$82,$37
        BYTE $85,$33,$37,$FF,$85,$CD,$3C,$82,$3E,$87,$3F,$85,$3E,$FF,$87,$CD,$3C,$82,$38,$85,$33,$38,$FF,$87
        BYTE $CD,$3A,$82,$35,$85,$32,$35,$FF,$87,$CD,$37,$82,$3C,$85,$3F,$3E,$FF,$85,$CD,$3C,$82,$3A,$87,$37
        BYTE $85,$33,$FF,$87,$CD,$35,$82,$38,$85,$3C,$38,$FF,$87,$CD,$37,$82,$3B,$89,$3E,$FF,$82,$CE,$3F,$3C
        BYTE $38,$33,$89,$60,$FF,$82,$CE,$41,$3C,$38,$35,$89,$60,$FF,$82,$CE,$40,$3D,$39,$3D,$40,$87,$60,$FF
        BYTE $82,$CE,$42,$3D,$39,$3D,$42,$87,$60,$FF,$87,$CC,$2B,$32,$85,$2F,$FF,$87,$CC,$2B,$2F,$85,$32,$FF
        BYTE $87,$CD,$37,$82,$3C,$85,$3F,$43,$FF,$87,$CD,$43,$82,$3F,$89,$3C,$FF,$87,$CD,$39,$82,$36,$89,$32
        BYTE $FF,$62,$0C,$63,$47,$80,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13
        BYTE $C0,$13,$C1,$13,$13,$13,$FF,$62,$0D,$80,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13
        BYTE $C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$FF,$62,$0E,$80,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13
        BYTE $13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$FF,$62,$0F,$80,$C0,$13,$C1,$13,$13,$13
        BYTE $C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$FF,$62,$0F,$81,$C0,$13
        BYTE $C2,$13,$C3,$1F,$80,$C2,$13,$C1,$13,$81,$C0,$13,$80,$C2,$13,$C0,$13,$81,$C3,$1F,$C2,$1A,$FF,$81
        BYTE $C0,$13,$C2,$13,$C3,$1F,$80,$C2,$13,$C1,$13,$81,$C0,$13,$80,$C2,$13,$C0,$13,$81,$C3,$1F,$C2,$1A
        BYTE $FF,$81,$C0,$15,$C2,$15,$C3,$21,$80,$C2,$15,$C1,$15,$81,$C0,$15,$80,$C2,$15,$C1,$15,$C3,$21,$21
        BYTE $1C,$1C,$FF,$62,$0C,$63,$50,$82,$C4,$16,$16,$81,$C5,$16,$82,$C4,$16,$16,$81,$C5,$16,$FF,$82,$C4
        BYTE $0E,$0E,$81,$C5,$0E,$82,$C4,$0E,$0E,$81,$C5,$0E,$FF,$82,$C4,$09,$09,$81,$C5,$09,$C4,$09,$80,$09
        BYTE $C6,$09,$C5,$09,$09,$09,$09,$FF,$87,$60,$FF,$80,$C7,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60
        BYTE $80,$18,$82,$60,$FF,$80,$C7,$18,$60,$18,$60,$18,$60,$18,$60,$18,$18,$18,$18,$18,$18,$18,$18,$FF
        BYTE $80,$C8,$18,$18,$18,$18,$18,$18,$18,$18,$C9,$18,$18,$18,$18,$CA,$18,$18,$18,$18,$FF,$84,$CB,$37
        BYTE $81,$3A,$83,$3E,$3A,$FF,$83,$CB,$3E,$81,$3C,$83,$3A,$84,$37,$FF,$84,$CB,$37,$81,$3A,$83,$3F,$3A
        BYTE $FF,$83,$CB,$3C,$81,$39,$83,$35,$84,$39,$FF,$84,$CB,$3A,$81,$37,$83,$3E,$3C,$FF,$83,$CB,$3A,$81
        BYTE $37,$83,$32,$84,$37,$FF,$84,$CB,$37,$81,$3C,$83,$3F,$3C,$FF,$84,$CB,$39,$81,$3E,$85,$42,$FF,$82
        BYTE $CC,$27,$2E,$81,$33,$82,$2B,$2E,$81,$33,$FF,$82,$CC,$2B,$32,$81,$37,$82,$2E,$32,$81,$37,$FF,$81
        BYTE $CD,$26,$80,$60,$81,$26,$80,$60,$26,$60,$81,$26,$80,$60,$81,$26,$80,$60,$26,$60,$FF,$84,$CE,$37
        BYTE $83,$3A,$84,$3E,$FF,$84,$CE,$3C,$83,$3A,$84,$39,$FF,$84,$CF,$37,$81,$3A,$83,$3E,$3A,$FF,$83,$CF
        BYTE $3E,$81,$3C,$83,$3A,$84,$37,$FF,$84,$CF,$37,$81,$3A,$83,$3F,$3A,$FF,$83,$CF,$3C,$81,$39,$83,$35
        BYTE $84,$39,$FF,$84,$CF,$3A,$81,$37,$83,$3E,$3C,$FF,$83,$CF,$3A,$81,$37,$83,$32,$84,$37,$FF,$84,$CF
        BYTE $37,$81,$3C,$83,$3F,$3C,$FF,$84,$CF,$39,$81,$3E,$85,$42,$FF,$85,$D0,$3A,$3F,$FF,$86,$D0,$3E,$83
        BYTE $3A,$FF,$85,$D0,$43,$3F,$FF,$86,$D0,$3E,$83,$39,$FF,$85,$D0,$3C,$43,$FF,$85,$D0,$41,$3C,$FF,$86
        BYTE $D0,$3F,$83,$3C,$FF,$84,$CE,$32,$83,$36,$84,$39,$FF,$84,$CE,$30,$83,$32,$84,$39,$FF,$84,$CF,$3E
        BYTE $81,$3A,$83,$37,$3A,$FF,$85,$CF,$43,$83,$3E,$3A,$FF,$84,$CF,$3D,$81,$39,$85,$34,$FF,$62,$0D,$63
        BYTE $59,$80,$C0,$10,$C1,$10,$1C,$10,$C0,$17,$C1,$10,$1C,$10,$C0,$10,$C1,$10,$1C,$10,$C0,$17,$C1,$10
        BYTE $1C,$17,$FF,$62,$0F,$80,$C0,$10,$C1,$10,$C0,$1C,$C1,$10,$C0,$17,$C1,$10,$C0,$1C,$C1,$10,$C2,$10
        BYTE $10,$1C,$10,$17,$10,$1C,$17,$FF,$62,$0F,$80,$C0,$10,$C1,$10,$C3,$1C,$C0,$10,$C2,$17,$C1,$10,$C3
        BYTE $1C,$C0,$10,$10,$C1,$10,$C3,$1C,$C0,$10,$C2,$17,$C1,$10,$C3,$1C,$C0,$17,$FF,$80,$C0,$10,$C1,$10
        BYTE $C3,$1C,$C0,$10,$C2,$17,$C1,$10,$C3,$1C,$C0,$10,$10,$C1,$10,$C3,$1C,$C0,$10,$C2,$17,$C1,$10,$C3
        BYTE $1C,$C0,$17,$FF,$80,$C0,$16,$C1,$16,$C3,$22,$C0,$16,$C2,$1D,$C1,$16,$C3,$22,$C0,$16,$16,$C1,$16
        BYTE $C2,$22,$C0,$16,$C2,$1D,$16,$22,$1D,$FF,$62,$0E,$63,$5E,$82,$C0,$0F,$C1,$0F,$81,$C2,$0F,$82,$C0
        BYTE $0F,$0F,$81,$C2,$0F,$FF,$82,$C0,$10,$C1,$10,$81,$C2,$10,$82,$C0,$10,$10,$81,$C2,$10,$FF,$82,$C0
        BYTE $0F,$0F,$81,$C2,$0F,$C0,$0F,$80,$0F,$C1,$0F,$C2,$0F,$0F,$0F,$0F,$FF,$62,$0C,$63,$65,$83,$C0,$08
        BYTE $C1,$08,$C0,$08,$C1,$08,$FF,$83,$C0,$09,$09,$81,$09,$C1,$09,$C0,$09,$C1,$09,$FF,$62,$0D,$81,$C0
        BYTE $10,$10,$10,$10,$80,$10,$C1,$10,$C0,$10,$C1,$10,$C0,$10,$C1,$10,$C0,$10,$C1,$10,$FF,$62,$0E,$80
        BYTE $C0,$0F,$C1,$0F,$C0,$1B,$C1,$0F,$C0,$16,$C1,$0F,$C0,$1B,$C1,$0F,$C2,$0F,$0F,$1B,$0F,$16,$0F,$1B
        BYTE $16,$FF,$86,$60,$FF,$84,$C4,$34,$3B,$83,$37,$FF,$85,$C4,$40,$83,$3B,$37,$FF,$84,$C4,$3C,$37,$83
        BYTE $34,$FF,$84,$C4,$3E,$39,$83,$36,$FF,$84,$C4,$40,$3B,$83,$37,$FF,$85,$C4,$43,$40,$FF,$84,$C4,$41
        BYTE $3C,$83,$39,$FF,$84,$C4,$3F,$3B,$83,$36,$FF,$81,$C5,$2B,$80,$60,$81,$2B,$80,$60,$2B,$60,$81,$2B
        BYTE $80,$60,$81,$2B,$80,$60,$2B,$60,$FF,$80,$C6,$2C,$33,$38,$33,$2F,$33,$38,$33,$2C,$33,$38,$33,$2F
        BYTE $33,$38,$33,$FF,$80,$C6,$2D,$34,$39,$34,$31,$34,$39,$34,$2D,$34,$39,$34,$31,$34,$39,$34,$FF,$84
        BYTE $C7,$38,$3F,$83,$3B,$FF,$85,$C7,$44,$83,$3F,$3B,$FF,$84,$C7,$40,$3B,$83,$38,$FF,$84,$C7,$42,$3D
        BYTE $83,$3A,$FF,$84,$C7,$44,$3F,$83,$3B,$FF,$85,$C7,$47,$44,$FF,$84,$C7,$45,$40,$83,$3D,$FF,$84,$C7
        BYTE $43,$3F,$83,$3A,$FF,$85,$C8,$44,$3F,$FF,$85,$C8,$45,$40,$FF,$85,$C8,$47,$44,$FF,$85,$C8,$44,$40
        BYTE $FF,$85,$C8,$44,$83,$40,$3D,$FF,$85,$C8,$45,$83,$40,$3D,$FF,$85,$C8,$47,$83,$44,$40,$FF,$85,$C8
        BYTE $46,$43,$FF,$86,$C8,$3F,$FF,$86,$C8,$40,$FF,$86,$C8,$44,$FF,$86,$C8,$46,$FF,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00

music_end:
; ---- the rest of the program, after the music
        ORG $C480
code3:
mod_13:
; == The bosses ==
; A boss is characters, drawn into the columns of the arena as it scrolls in,
; with its own two colours for $D022/$D023. Its eye is a sprite on its surface:
; the only place it can be hurt, and only while it is open. Its IC legs animate
; in CHARSET in a 4-frame centipede wave and walk the chip around the arena.

; At the warning, with only the arena on screen: the boss's characters take
; the places of the terrain's and the old computers'.
load_boss:
        LDX stage5
        STX boss_k
        LDA boss_chars_lo,X
        STA src
        LDA boss_chars_hi,X
        STA src+1
        LDA #<(CHARSET+C_BOSS_FIRST*8)
        STA ptr
        LDA #>(CHARSET+C_BOSS_FIRST*8)
        STA ptr+1
        LDA boss_nchars,X
        STA t0
        ; characters: 8 bytes each
lb_char:
        LDY #7
lb_byte:
        LDA (src),Y
        STA (ptr),Y
        DEY
        BPL lb_byte
        LDA src
        CLC
        ADC #8
        STA src
        BCC lb_s
        INC src+1
lb_s:
        LDA ptr
        CLC
        ADC #8
        STA ptr
        BCC lb_p
        INC ptr+1
lb_p:
        DEC t0
        BNE lb_char
        ; which of their rows are solid
        LDX boss_k
        LDA boss_solid_lo_lo,X
        STA src
        LDA boss_solid_lo_hi,X
        STA src+1
        LDA boss_solid_hi_lo,X
        STA ptr
        LDA boss_solid_hi_hi,X
        STA ptr+1
        LDA boss_nchars,X
        STA t0
        LDY #0
lb_solid:
        LDA (src),Y
        STA solid_lo+C_BOSS_FIRST,Y
        LDA (ptr),Y
        STA solid_hi+C_BOSS_FIRST,Y
        INY
        CPY t0
        BNE lb_solid
        ; its colours, and where it goes
        LDA boss_d022,X
        STA top_d022
        LDA boss_d023,X
        STA top_d023
        LDA boss_cols,X
        STA boss_w
        STA boss_left
        LDA boss_rows,X
        STA boss_h
        ; vertically in the middle of the arena
        LDA #21
        SEC
        SBC boss_h
        LSR
        STA boss_row
        LDA boss_map_lo,X
        STA boss_mapp
        LDA boss_map_hi,X
        STA boss_mapp+1
        LDA boss_cram_lo,X
        STA boss_cramp
        LDA boss_cram_hi,X
        STA boss_cramp+1
        ; it comes in two columns after what is drawn already
        LDA world_col
        CLC
        ADC #2
        STA boss_col
        LDA world_col+1
        ADC #0
        STA boss_col+1
        ; stops with its right edge at column 38: target_x = 312 - boss_w * 8
        LDA boss_col
        STA t0
        LDA boss_col+1
        STA t1
        ASL t0
        ROL t1
        ASL t0
        ROL t1
        ASL t0
        ROL t1
        LDA t0
        CLC
        ADC #7
        STA t0
        BCC lb_t
        INC t1
lb_t:
        LDA boss_w
        ASL
        ASL
        ASL
        STA t2
        LDA #56             ; 312 - 256: subtracting boss_w*8 wraps to 312 - boss_w*8 (192..200)
        SEC
        SBC t2
        STA t2
        LDA t0
        SEC
        SBC t2
        STA boss_stop
        LDA t1
        SBC #0
        STA boss_stop+1
        LDA #1
        STA boss_draw       ; drawn when the scroll reaches it
        LDA #0
        STA boss_phase
        STA boss_step_dx
        STA boss_step_dy
        RTS

; The warning is over: the boss comes in, scrolling with the arena.
boss_enter:
        LDX boss_k
        LDA boss_rows,X
        STA band_rows
        LDA boss_row
        STA band_top
        LDA #39
        STA band_x0
        LDA #40
        STA band_x1
        LDA #255
        STA band_hold
        LDA #BP_ENTER
        STA boss_phase
        LDA boss_hp_max
        STA boss_hp
        LDA boss_hp_max+1
        STA boss_hp+1
        LDA #0
        STA boss_t
        STA boss_t+1
        STA boss_flash
        STA boss_eye
        STA boss_pattern
        STA boss_turn
        STA boss_anim
        STA boss_walk_i
        STA boss_step_dx
        STA boss_step_dy
        STA atk_n
        STA atk_n+1
        STA boss_dying
        LDA #40
        STA bar_fill
        LDA #1
        STA scrolling
        RTS

update_boss:
        LDA boss_phase
        BNE ubo_on
        RTS
ubo_on:
        INC boss_t
        BNE ubo_t
        INC boss_t+1
ubo_t:
        LDA boss_flash
        BEQ ubo_f
        DEC boss_flash
ubo_f:
        JSR boss_place
        LDA boss_phase
        CMP #BP_ENTER
        BNE ubo_fight
        JSR boss_anim_tick
        ; in place?
        LDA scroll_x+1
        CMP boss_stop+1
        BCC ubo_draw_j
        BNE ubo_stop
        LDA scroll_x
        CMP boss_stop
        BCS ubo_stop
ubo_draw_j:
        JMP ubo_draw
ubo_stop:
        LDA #0
        STA scrolling
        STA boss_t
        STA boss_t+1
        STA boss_c
        STA boss_c+1
        STA boss_walk_i
        STA boss_step_dx
        STA boss_step_dy
        LDA #BP_FIGHT
        STA boss_phase
        STA card_dirty      ; its chip code, bar, and backdrop assembly
        JSR boss_core
        LDA b_x0
        STA eye_x
        LDA b_y0
        STA eye_y
        JMP ubo_draw
ubo_fight:
        CMP #BP_FIGHT
        BEQ ubo_eye
        CMP #BP_DYING
        BNE ubo_gone
        JMP boss_dying_frame
ubo_gone:
        RTS
ubo_eye:
        JSR boss_anim_tick
        ; step the chip around the arena every 32 frames while fighting (not over GAME OVER)
        LDA state
        CMP #ST_BOSS
        BNE ubo_nowalk
        LDA boss_t
        AND #31
        BNE ubo_nowalk
        LDX boss_walk_i
        LDA boss_walk_dx,X
        STA boss_step_dx
        LDA boss_walk_dy,X
        STA boss_step_dy
        INX
        CPX #12
        BCC ubo_wi
        LDX #0
ubo_wi:
        STX boss_walk_i
ubo_nowalk:
        ; the eye: shut, opening, open, closing
        JSR boss_cycle      ; t0/t1 = the frame in the cycle
        LDY boss_k
        LDA t1
        BNE ubo_half        ; 256 on: closing
        LDA t0
        CMP eye_shut,Y
        BCC ubo_shut
        SBC eye_shut,Y
        CMP eye_opening,Y
        BCC ubo_half
        SBC eye_opening,Y
        STA t2              ; frames since it opened
        BNE ubo_mid
        JSR boss_attack     ; the moment it opens
        JMP ubo_isopen
ubo_mid:
        ; from the third stage on, again half way through
        LDY boss_k
        LDA eye_open,Y
        LSR
        CMP t2
        BNE ubo_isopen
        LDA stage_index
        CMP #2
        BCC ubo_isopen
        JSR boss_attack
ubo_isopen:
        LDY boss_k
        LDA t2
        CMP eye_open,Y
        BCS ubo_half
        LDA #2
        BNE ubo_set
ubo_half:
        LDA #1
        BNE ubo_set
ubo_shut:
        LDA #0
ubo_set:
        STA boss_eye
        JSR run_attacks
ubo_draw:
        JMP boss_sprites

; t0/t1 = the frame in the eye's cycle (276 frames; 110 for the C64): a
; counter that goes round once a frame.
boss_cycle:
        LDY boss_k
        INC boss_c
        BNE bc_hi
        INC boss_c+1
bc_hi:
        LDA boss_c+1
        CMP eye_cycle_hi,Y
        BNE bc_done
        LDA boss_c
        CMP eye_cycle,Y
        BNE bc_done
        LDA #0
        STA boss_c
        STA boss_c+1
bc_done:
        LDA boss_c
        STA t0
        LDA boss_c+1
        STA t1
        RTS

; boss_sx (9 bits) and boss_sy: its top left on screen, in pixels.
boss_place:
        LDA boss_col
        STA t0
        LDA boss_col+1
        STA t1
        ASL t0
        ROL t1
        ASL t0
        ROL t1
        ASL t0
        ROL t1
        LDA t0
        CLC
        ADC #7
        STA t0
        BCC bp_t
        INC t1
bp_t:
        LDA t0
        SEC
        SBC scroll_x
        STA boss_sx
        LDA t1
        SBC scroll_x+1
        STA boss_sxh
        LDA boss_row
        ASL
        ASL
        ASL
        STA boss_sy
        ; its left edge in units, for a quick test against shots
        LDA boss_sx
        CLC
        ADC #64
        STA t8
        LDA boss_sxh
        ADC #0
        BMI bp_left
        CMP #2
        BCS bp_right
        LSR
        LDA t8
        ROR
        STA boss_ux
        RTS
bp_left:
        LDA #0
        STA boss_ux
        RTS
bp_right:
        LDA #255
        STA boss_ux
        RTS

; The eye's middle, as an object position: bx0 (units), by0 (pixels+32).
boss_core:
        LDY boss_k
        LDA boss_core_w,Y
        LSR
        CLC
        ADC boss_core_x,Y
        CLC
        ADC boss_sx
        STA t8
        LDA boss_sxh
        ADC #0
        STA t9
        LDA t8
        CLC
        ADC #64
        STA t8
        LDA t9
        ADC #0
        LSR
        LDA t8
        ROR
        STA b_x0
        LDA boss_core_h,Y
        LSR
        CLC
        ADC boss_core_y,Y
        CLC
        ADC boss_sy
        CLC
        ADC #32
        STA b_y0
        RTS

; Gun A's position as an object position: b_x0, b_y0.
boss_gun:
        LDY boss_k
        AND #1
        BNE bg_1
        LDA boss_gun0_x,Y
        STA t8
        LDA boss_gun0_y,Y
        JMP bg_xy
bg_1:
        LDA boss_gun1_x,Y
        STA t8
        LDA boss_gun1_y,Y
bg_xy:
        CLC
        ADC boss_sy
        ADC #32
        STA b_y0
        LDA t8
        CLC
        ADC boss_sx
        STA t8
        LDA boss_sxh
        ADC #0
        STA t9
        LDA t8
        CLC
        ADC #64
        STA t8
        LDA t9
        ADC #0
        LSR
        LDA t8
        ROR
        STA b_x0
        RTS

; ---------------------------------------------------------------------------
; Attacks: the next of this boss's four, its shots spread over a second or two
; ---------------------------------------------------------------------------
boss_attack:
        LDY boss_k
        LDA boss_pattern
        AND #3
        CLC
        ADC pattern_base,Y
        TAY
        LDA patterns,Y      ; FAN, RING, GUNS, SPIRAL or SPAWN
        INC boss_pattern
        ; a free slot
        LDX #0
        LDY atk_n
        BEQ ba_slot
        INX
ba_slot:
        STA atk_kind,X
        TAY
        LDA atk_count,Y
        STA atk_n,X
        CPY #ATK_RING
        BNE ba_n
        LDA stage_index
        CMP #3
        BCC ba_n
        INC atk_n,X         ; three rings from the fourth stage
ba_n:
        CPY #ATK_SPIRAL
        BNE ba_n2
        LDA stage_index
        CMP #2
        BCC ba_s
        LDA #2
ba_s:
        ASL
        ASL
        CLC
        ADC atk_n,X
        STA atk_n,X
ba_n2:
        LDA #0
        STA atk_t,X
        STA atk_i,X
        RTS

run_attacks:
        LDX #1
ra_loop:
        LDA atk_n,X
        BEQ ra_next
        DEC atk_t,X
        BPL ra_next
        LDY atk_kind,X
        LDA atk_every,Y
        STA atk_t,X
        STX ra_x
        LDA atk_lo,Y
        STA t0
        LDA atk_hi,Y
        STA t1
        JSR ra_call
        LDX ra_x
        INC atk_i,X
        DEC atk_n,X
ra_next:
        DEX
        BPL ra_loop
        RTS
ra_call:
        JMP (t0)

boss_bullet_kind:
        LDA #BK_ORB
        STA b_kind
        LDX ra_x
        RTS

; at the ship
boss_aim_angle:
        LDA p_x
        CLC
        ADC #8
        SEC
        SBC b_x0
        STA atan_dx
        LDA #0
        SBC #0
        STA atan_dx+1
        ASL atan_dx
        ROL atan_dx+1
        LDA p_y
        CLC
        ADC #7
        SEC
        SBC b_y0
        STA atan_dy
        LDA #0
        SBC #0
        STA atan_dy+1
        JMP atan2

at_fan:
        JSR boss_core
        JSR boss_aim_angle
        SEC
        SBC #16             ; five, 0.2 radians apart
        STA b_ang
        LDA #8
        STA b_mul
        LDA #5
        STA t6
af_one:
        JSR boss_bullet_kind
        JSR shoot
        LDA b_ang
        CLC
        ADC #8
        STA b_ang
        DEC t6
        BNE af_one
        LDA #SFX_ENEMY
        JMP sfx_play

at_ring:
        JSR boss_core
        LDA boss_turn
        CLC
        ADC #5
        STA boss_turn
        STA b_ang
        LDA #6              ; 0.8 of the speed (6.4 eighths)
        STA b_mul
        LDA stage_index
        CMP #3
        BCC ar_n
        LDA #3
ar_n:
        ASL
        ADC #10
        STA t6              ; 10-16 bullets
        TAY
        LDA ring_step,Y
        STA t8
ar_one:
        JSR boss_bullet_kind
        JSR shoot
        LDA b_ang
        CLC
        ADC t8
        STA b_ang
        DEC t6
        BNE ar_one
        LDA #SFX_ENEMY
        JMP sfx_play

at_guns:
        LDX ra_x
        LDA atk_i,X
        JSR boss_gun
        JSR boss_aim_angle
        STA b_ang
        LDA #9              ; 1.15 of the speed
        STA b_mul
        JSR boss_bullet_kind
        JSR shoot
        LDA #SFX_ENEMY
        JMP sfx_play

at_spiral:
        JSR boss_core
        LDA boss_turn
        CLC
        ADC #12             ; 0.3 radians a shot
        STA boss_turn
        STA b_ang
        LDA #6
        STA b_mul
        JSR boss_bullet_kind
        JSR shoot
        LDA b_ang
        EOR #$80
        STA b_ang
        JSR boss_bullet_kind
        JMP shoot

at_spawn:
        LDX ra_x
        LDA atk_i,X
        JSR boss_gun
        LDA #K_DRIFTER
        JSR new_enemy
        BCS as_none
        LDA b_x0
        STA e_x,X
        LDA b_y0
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -1.3 pixels a frame
        STA e_vx,X
        LDA #$5D
        STA e_vxf,X
        LDA #14
        STA e_amp,X
as_none:
        LDX ra_x
        RTS

; ---------------------------------------------------------------------------
; The boss's eye sprite, centipede leg animation, and walking step
; ---------------------------------------------------------------------------
boss_sprites:
        LDA boss_phase
        CMP #BP_DYING+1
        BCC bs_on
        RTS
bs_on:
        JSR boss_core
        ; anticipate a queued walking step so the eye sprite and chip characters move together
        LDA boss_step_dx
        ASL
        ASL
        CLC
        ADC b_x0
        STA b_x0
        LDA boss_step_dy
        ASL
        ASL
        ASL
        CLC
        ADC b_y0
        STA b_y0
        LDA boss_sxh
        BMI bs_done
        LDA b_x0
        CMP #200
        BCS bs_done         ; not on screen yet
        LDA boss_eye
        LDY boss_phase
        CPY #BP_DYING
        BNE bs_e0
        LDA #0
bs_e0:
        PHA
        LDA col_eye
        LDY boss_flash
        BEQ bs_ec
        LDA #WHITE
bs_ec:
        STA spr_col
        LDA #0
        STA spr_flags
        PLA
        CLC
        ADC #P_EYE0
        PHA
        LDA b_x0
        LDY b_y0
        JSR centred_xy
        PLA
        JMP add_sprite
bs_done:
        RTS

; Advances the 4-frame centipede leg wave in CHARSET every 4 frames.
boss_anim_tick:
        LDA boss_t
        AND #3
        BNE bat_done
        LDA boss_anim
        CLC
        ADC #1
        AND #3
        STA boss_anim
        LDA boss_k
        ASL
        ASL
        ORA boss_anim
        TAX
        LDA boss_anim_lo,X
        STA src
        LDA boss_anim_hi,X
        STA src+1
        LDX boss_k
        LDY boss_anim_bytes,X
        BEQ bat_done
bat_copy:
        DEY
        LDA (src),Y
        STA CHARSET+C_BOSS_FIRST*8,Y
        TYA
        BNE bat_copy
bat_done:
        RTS

; Moves the boss's character block on FRONT and COLORS by (boss_step_dx, boss_step_dy),
; called from SCREEN_WORK right after ERASE_OBJECTS while no shots/bullets/stars are drawn.
boss_apply_step:
        LDA boss_step_dx
        ORA boss_step_dy
        BNE bas_go
        RTS
bas_go:
        LDA state
        CMP #ST_BOSS
        BNE bas_cancel
        LDA boss_w
        BEQ bas_cancel
        LDA boss_phase
        CMP #BP_DYING+1
        BCC bas_run
bas_cancel:
        LDA #0
        STA boss_step_dx
        STA boss_step_dy
        RTS
bas_run:
        ; 1. Erase old boss cells on FRONT (rows boss_row .. boss_row + boss_h - 1)
        LDX boss_row
        LDA boss_h
        STA t4
bas_erow:
        LDA scr_lo,X
        STA ptr
        STA cptr
        LDA scr_hi,X
        CLC
        ADC front
        STA ptr+1
        LDA scr_hi,X
        ORA #>COLORS
        STA cptr+1
        LDY #39
bas_ecell:
        LDA (ptr),Y
        CMP #C_BOSS_FIRST
        BCC bas_ekeep
        LDA #C_SKY
        STA (ptr),Y
        LDA play_cram
        STA (cptr),Y
bas_ekeep:
        DEY
        BPL bas_ecell
        INX
        DEC t4
        BNE bas_erow
        ; 2. Apply signed dx to 16-bit boss_col and signed dy to boss_row
        LDA boss_step_dx
        BEQ bas_dy
        BPL bas_dxp
        LDA boss_col
        BNE bas_dxd
        DEC boss_col+1
bas_dxd:
        DEC boss_col
        JMP bas_dy
bas_dxp:
        INC boss_col
        BNE bas_dy
        INC boss_col+1
bas_dy:
        LDA boss_row
        CLC
        ADC boss_step_dy
        STA boss_row
        LDA #0
        STA boss_step_dx
        STA boss_step_dy
        ; 3. Compute screen_col = boss_col - (scroll_x >> 3) into t6
        LDA scroll_x
        STA t0
        LDA scroll_x+1
        STA t1
        LSR t1
        ROR t0
        LSR t1
        ROR t0
        LSR t1
        ROR t0
        LDA boss_col
        SEC
        SBC t0
        STA t6
        ; 4. Stamp boss_map and boss_cram at (t6, boss_row) on FRONT and COLORS
        LDX boss_k
        LDA boss_map_lo,X
        STA src
        LDA boss_map_hi,X
        STA src+1
        LDA boss_cram_lo,X
        STA ptr2
        LDA boss_cram_hi,X
        STA ptr2+1
        LDX boss_row
        LDA boss_h
        STA t4
bas_drow:
        LDA scr_lo,X
        CLC
        ADC t6
        STA ptr
        STA cptr
        LDA scr_hi,X
        ADC front
        STA ptr+1
        SEC
        SBC front
        ORA #>COLORS
        STA cptr+1
        LDY #0
bas_dcell:
        LDA (src),Y
        CMP #C_SKY
        BEQ bas_dskip
        STA (ptr),Y
        LDA (ptr2),Y
        STA (cptr),Y
bas_dskip:
        INY
        CPY boss_w
        BNE bas_dcell
        LDA src
        CLC
        ADC boss_w
        STA src
        BCC bas_ns
        INC src+1
bas_ns:
        LDA ptr2
        CLC
        ADC boss_w
        STA ptr2
        BCC bas_nc
        INC ptr2+1
bas_nc:
        INX
        DEC t4
        BNE bas_drow
        ; 5. Refresh boss_sx/sy/ux and eye_x/eye_y immediately
        JSR boss_place
        JSR boss_core
        LDA b_x0
        STA eye_x
        LDA b_y0
        STA eye_y
        RTS

; ---------------------------------------------------------------------------
; Hits on the boss
; ---------------------------------------------------------------------------
; Shot X near the boss: through the open surface eye it hurts.
boss_shot:
        LDA boss_phase
        CMP #BP_DYING
        BCS bsh_no
        LDA s_x,X           ; left of all of it: nothing to hit
        CMP boss_ux
        BCC bsh_no
        LDY boss_k
        SEC
        SBC eye_x           ; (COLLIDE has found the eye)
        BCS bsh_x
        EOR #$FF
        ADC #1
bsh_x:
        STA t0
        LDA boss_core_w,Y
        LSR
        LSR
        ADC #1
        CMP t0
        BCC bsh_no
        LDA s_y,X
        SEC
        SBC eye_y
        BCS bsh_y
        EOR #$FF
        ADC #1
bsh_y:
        STA t0
        LDA boss_core_h,Y
        LSR
        CMP t0
        BCC bsh_no
        ; at the eye
        LDA #0
        STA s_kind,X
        LDA boss_eye
        CMP #2
        BNE bsh_glance
        LDA #1
        JMP boss_hurt
bsh_glance:
        JMP boss_glance
bsh_no:
        RTS

; The beam X hurts the open eye once as it passes.
boss_beam_hit:
        LDA boss_phase
        CMP #BP_FIGHT
        BNE bbh_no
        LDA boss_eye
        CMP #2
        BNE bbh_no
        LDA boss_beam,X
        BNE bbh_no
        JSR boss_core
        LDA bm_x,X
        CMP b_x0
        BCC bbh_no
        LDA bm_len,X
        LSR
        STA t0
        LDA bm_x,X
        SEC
        SBC t0
        CMP b_x0
        BCS bbh_no
        LDA bm_y,X
        SEC
        SBC b_y0
        BCS bbh_y
        EOR #$FF
        ADC #1
bbh_y:
        STA t0
        LDA bm_h,X
        LSR
        CLC
        ADC #8
        CMP t0
        BCC bbh_no
        LDA #1
        STA boss_beam,X
        LDA bm_dmg,X
        JMP boss_hurt
bbh_no:
        RTS

boss_glance:
        LDA #SFX_TINK
        JMP sfx_play

; A = damage
boss_hurt:
        STA t0
        LDA #3
        STA boss_flash
        LDA boss_hp
        SEC
        SBC t0
        STA boss_hp
        LDA boss_hp+1
        SBC #0
        STA boss_hp+1
        BCC bh_dead
        ORA boss_hp
        BEQ bh_dead
        JSR boss_bar
        LDA #SFX_HIT
        JMP sfx_play
bh_dead:
        LDA #0
        STA boss_hp
        STA boss_hp+1
        STA bar_fill
        STA atk_n
        STA atk_n+1
        LDA #BP_DYING
        STA boss_phase
        LDA #0
        STA boss_dying
        JSR clear_bullets
        LDA #SFX_BOOM
        JMP sfx_play

; The bar's length: 40 steps of 4 pixels for what is left.
boss_bar:
        ; bar_fill = hp * 40 / max
        LDA boss_hp
        STA dv_n
        LDA boss_hp+1
        STA dv_n+1
        LDY #40
        JSR mul16x8         ; dv_n = hp * 40 (fits: 785 * 40)
        LDA boss_hp_max
        STA dv_d
        LDA boss_hp_max+1
        STA dv_d+1
        JSR div16
        LDA dv_q
        STA bar_fill
        RTS

boss_dying_frame:
        INC boss_dying
        LDA boss_dying
        CMP #150
        BCS bd_end
        ; an explosion every 5 frames somewhere on it, a big one every 15
        LDX #5
        JSR mod_x
        BNE bd_sprites
        JSR boss_point
        LDA boss_dying
        LDX #15
        JSR mod_x
        BEQ bd_big
        LDA #SFX_POP
        JSR sfx_play
        LDA #0
        BEQ bd_ex
bd_big:
        LDA #SFX_BOOM
        JSR sfx_play
        LDA #2
bd_ex:
        LDX b_x0
        LDY b_y0
        JSR explode
bd_sprites:
        JMP boss_sprites
bd_end:
        ; the last of it
        LDA #6
        STA t6
bd_six:
        JSR boss_point
        LDA #2
        LDX b_x0
        LDY b_y0
        JSR explode
        DEC t6
        BNE bd_six
        LDA #SFX_BOOM
        JSR sfx_play
        ; 10000 x the stage x the loop
        LDA stage5
        CLC
        ADC #1
        STA t6
        LDA loop
        CLC
        ADC #1
        STA t7
        LDA #0
        STA t4
bd_mul:
        LDA t4
        SED
        CLC
        ADC t6
        CLD
        STA t4
        DEC t7
        BNE bd_mul
        JSR boss_core
        LDA b_x0
        STA t0
        LDA b_y0
        STA t1
        LDA #0
        TAX
        LDY t4
        JSR add_score_pop
        LDA #1
        STA erase_req       ; SCREEN_WORK takes its characters off
        LDA #0
        STA boss_step_dx
        STA boss_step_dy
        LDA #BP_GONE
        STA boss_phase
        RTS

; b_x0/b_y0 = a random point on the boss
boss_point:
        JSR rnd
        AND #127
        CMP #110
        BCC bpo_x
        SBC #40
bpo_x:
        CLC
        ADC boss_sx
        STA t8
        LDA boss_sxh
        ADC #0
        STA t9
        LDA t8
        CLC
        ADC #64
        STA t8
        LDA t9
        ADC #0
        LSR
        LDA t8
        ROR
        STA b_x0
        JSR rnd
        AND #63
        CLC
        ADC #8
        ADC boss_sy
        ADC #32
        STA b_y0
        RTS

; The boss's characters off the screen, and its colours back to the
; playfield's.
erase_boss:
        LDX #0
eb_row:
        STX t0
        LDA scr_lo,X
        STA ptr
        STA cptr
        LDA scr_hi,X
        CLC
        ADC front
        STA ptr+1
        LDA scr_hi,X
        ORA #>COLORS
        STA cptr+1
        LDY #39
eb_cell:
        LDA (ptr),Y
        CMP #C_BOSS_FIRST
        BCC eb_keep
        LDA #C_SKY
        STA (ptr),Y
eb_keep:
        LDA play_cram
        STA (cptr),Y
        DEY
        BPL eb_cell
        LDX t0
        INX
        CPX #21
        BNE eb_row
        LDA #0
        STA band_rows
        RTS

; A mod X: A = remainder (0 if exact)
mod_x:
        STX t9
mx_loop:
        CMP t9
        BCC mx_done
        SBC t9
        BCS mx_loop
mx_done:
        CMP #0
        RTS

; A (BCD) -> Y = its high digit, A = its low digit, as characters
two_digits:
        PHA
        LSR
        LSR
        LSR
        LSR
        ORA #'0'
        TAY
        PLA
        AND #$0F
        ORA #'0'
        RTS
mod_14:
; ---- centipede leg animation frames & tables (Part 3)
boss4_anim1:   ; 80286-10 frame 1 (16 chars)
        BYTE $00,$00,$00,$00,$2C,$2C,$2C,$2C,$00,$B0,$B0,$B0,$B0,$BC,$2C,$2C
        BYTE $00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$0A,$0B,$0B,$0B,$0B,$2C,$2C
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$2C,$2C,$0B,$0B,$0B,$0B,$0A,$00
        BYTE $2C,$2C,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$BC,$B0,$B0,$B0,$B0,$00
boss4_anim2:   ; 80286-10 frame 2 (16 chars)
        BYTE $00,$B0,$B0,$B0,$B0,$BC,$2C,$2C,$00,$2C,$2C,$2C,$2C,$2C,$2C,$2C
        BYTE $00,$0A,$0B,$0B,$0B,$0B,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$2C,$2C
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $2C,$2C,$0B,$0B,$0B,$0B,$0A,$00,$2C,$2C,$2C,$2C,$00,$00,$00,$00
        BYTE $2C,$2C,$BC,$B0,$B0,$B0,$B0,$00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00
boss4_anim3:   ; 80286-10 frame 3 (16 chars)
        BYTE $00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$0A,$0B,$0B,$0B,$0B,$2C,$2C
        BYTE $00,$00,$00,$00,$2C,$2C,$2C,$2C,$00,$B0,$B0,$B0,$B0,$BC,$2C,$2C
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $2C,$2C,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$BC,$B0,$B0,$B0,$B0,$00
        BYTE $2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$2C,$2C,$0B,$0B,$0B,$0B,$0A,$00
boss_anim_bytes: BYTE 64,64,64,64,128
boss_anim_lo: BYTE <boss0_chars,<boss0_anim1,<boss0_anim2,<boss0_anim3,<boss1_chars,<boss1_anim1,<boss1_anim2,<boss1_anim3,<boss2_chars,<boss2_anim1,<boss2_anim2,<boss2_anim3,<boss3_chars,<boss3_anim1,<boss3_anim2,<boss3_anim3,<boss4_chars,<boss4_anim1,<boss4_anim2,<boss4_anim3
boss_anim_hi: BYTE >boss0_chars,>boss0_anim1,>boss0_anim2,>boss0_anim3,>boss1_chars,>boss1_anim1,>boss1_anim2,>boss1_anim3,>boss2_chars,>boss2_anim1,>boss2_anim2,>boss2_anim3,>boss3_chars,>boss3_anim1,>boss3_anim2,>boss3_anim3,>boss4_chars,>boss4_anim1,>boss4_anim2,>boss4_anim3
; ---- packed hardware prop & CPU-intro data (Part 3 free space)
prop3_chars:   ; amstrad: 19/31 chars, 7x6
        BYTE $01,$01,$01,$01,$01,$01,$01,$01,$00,$55,$AA,$AA,$AA,$AA,$55,$00
        BYTE $5A,$6A,$FF,$FF,$FF,$FF,$FF,$FF,$95,$A5,$F5,$F5,$F5,$F5,$F5,$F5
        BYTE $7F,$7F,$7F,$7F,$7F,$5A,$80,$AA,$FF,$FF,$FF,$FF,$FF,$AA,$00,$AA
        BYTE $F5,$F5,$F5,$F5,$F5,$95,$09,$A9,$00,$00,$00,$00,$00,$00,$55,$A9
        BYTE $55,$5D,$55,$54,$00,$00,$55,$AA,$6A,$6A,$6A,$6A,$69,$7D,$BD,$BD
        BYTE $EA,$EA,$AA,$AA,$55,$5A,$5A,$55,$AA,$AA,$AA,$AA,$55,$A9,$AA,$55
        BYTE $AA,$AA,$AA,$AF,$0B,$5F,$AF,$5F,$9A,$AA,$55,$AA,$AA,$55,$55,$55
        BYTE $9A,$AA,$00,$AA,$AA,$9A,$6A,$7F,$A4,$A4,$14,$D4,$94,$94,$98,$98
        BYTE $BF,$BF,$AE,$AA,$AA,$55,$55,$55,$00,$FE,$AA,$00,$A5,$A5,$55,$55
        BYTE $18,$A8,$E8,$18,$98,$54,$54,$54
prop3_map:
        BYTE $20,$C0,$C1,$C1,$C1,$20,$20
        BYTE $20,$C0,$C2,$C2,$C3,$20,$20
        BYTE $20,$C0,$C4,$C5,$C6,$20,$20
        BYTE $C7,$C7,$C8,$C8,$C8,$C7,$C7
        BYTE $C9,$CA,$CB,$CC,$CD,$CE,$CF
        BYTE $D0,$CD,$CD,$D0,$D0,$D1,$D2
prop3_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$0D,$0D,$0D,$08,$08
        BYTE $08,$08,$0D,$0D,$0D,$08,$08
        BYTE $08,$08,$0F,$08,$0D,$08,$08
        BYTE $0D,$0F,$08,$0B,$0D,$0F,$0B
        BYTE $0D,$08,$08,$0D,$0E,$0D,$0F
prop3_tops:
        BYTE $00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00
prop14_chars:   ; modem: 12/13 chars, 5x3
        BYTE $00,$00,$00,$00,$00,$00,$01,$01,$00,$00,$00,$00,$00,$55,$55,$00
        BYTE $00,$00,$00,$00,$00,$54,$55,$05,$01,$01,$00,$0F,$1A,$1A,$15,$10
        BYTE $00,$00,$00,$FF,$AA,$AA,$55,$00,$01,$01,$00,$FF,$AA,$AA,$55,$00
        BYTE $00,$00,$00,$C0,$90,$90,$50,$10,$11,$11,$10,$15,$1A,$05,$00,$00
        BYTE $F3,$F3,$00,$55,$AA,$55,$00,$00,$CF,$CF,$00,$55,$AA,$55,$00,$00
        BYTE $14,$14,$00,$55,$AA,$55,$00,$00,$10,$10,$10,$50,$80,$40,$00,$00
prop14_map:
        BYTE $C0,$C1,$C1,$C2,$20
        BYTE $C3,$C4,$C4,$C5,$C6
        BYTE $C7,$C8,$C9,$CA,$CB
prop14_cram:
        BYTE $08,$08,$08,$08,$08
        BYTE $09,$09,$09,$09,$09
        BYTE $08,$0A,$0A,$08,$08
prop14_tops:
        BYTE $05,$04,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00
code3_end:
