mod_0:
; ===========================================================================
;                                   ZZ
; ===========================================================================
; The shooter from zacwalk.com, on the Commodore 64: five stages back
; through the history of computing, from THE CLOUD to the COMMODORE 64,
; each with its boss, its waves of enemies and its own dark synth tune.
; Written in 6502 assembly; everything is in this one file.
;
; HOW TO PLAY
;   Joystick in port 2 (on this page: arrow keys, and Space for fire).
;   Fly in any direction. Hold fire to shoot; keep holding to charge the
;   BEAM gauge, then let go to fire a beam that cuts through everything in
;   its path. Shoot the carriers for power-ups: S speed, W weapon, B a pod
;   that orbits the ship and soaks up bullets. Don't touch the terrain, the
;   enemies or their bullets. Each boss can only be hurt through its eye,
;   and only while the eye is open.
;
; WHAT TO LOOK FOR
;   - The stages, enemies, bosses and old computers are the web game's: a
;     converter drew them with zacwalk.com's own code and fitted them to
;     the C64's characters and sprites. The music is turbo-sid's ZacWalk
;     soundtrack, built for $A000.
;   - Two screens: one is shown while the next is made from it, two rows a
;     frame, and $D016 slides it. The terrain is stored as runs of column
;     heights; each column is drawn from tiles as it scrolls in.
;   - A sprite multiplexer: everything that moves is sorted top to bottom
;     each frame (starting from last frame's order), and raster interrupts
;     reuse the eight sprites down the screen.
;   - Bullets and shots are characters, drawn into the screen each frame
;     and taken out again before it scrolls.
;   - The music runs on the CIA's timer, 50 times a second, separately from
;     the game's main loop, so it keeps its tempo when the game slows down.
;
; MEMORY MAP
;   $0400-$07FF  screen A (and the HUD)
;   $0810-$1FFF  the program
;   $2000-$27FF  characters (the boss and old computers take some over)
;   $2800-$3BFF  sprites (pointers $A0-$EF)
;   $3C00-$3FFF  screen B
;   $4000-$9FFF  the program and its data
;   $A000-$C400  the music, in the RAM under BASIC
;   $C410-$CFFF  the rest of the program (the bosses)
;   $E000-$FCFF  variables and tables, in the RAM under the KERNAL (switched
;                out: the interrupts come straight through $FFFE)
;
; THINGS TO TRY
;   - More ships: change START_LIVES.
;   - Start at a later stage: change FIRST_STAGE (0-4).
;   - A longer GET READY: change READY_TIME.
; ===========================================================================

; ---------------------------------------------------------------------------
; Settings
; ---------------------------------------------------------------------------
START_LIVES  = 2
FIRST_STAGE  = 0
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
HUD_LINE    = 219           ; IRQ_HUD: row 21, under the playfield
MIN_SPR_Y   = 30            ; sprites above or below these are not shown
MAX_SPR_Y   = 214
MAX_VSPR    = 32            ; sprites a frame, before multiplexing
DL_HALF     = 32            ; the display list has two halves of 32
F_HIRES     = 1             ; sprite flags
F_XE        = 2
F_YE        = 4
MAX_OBJ     = 255           ; characters drawn into the screen a frame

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
MAX_SHOTS   = 16
MAX_PICKUPS = 4
MAX_BOOMS   = 12
MAX_POPUPS  = 4
MAX_SKULLS  = 4
MAX_GROUPS  = 4
MAX_LIMB    = 12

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
cx          = $43           ; a screen point (cx 9 bits)
cx_hi       = $44
cy          = $45
obj_n       = $46
obj_air     = $47
obj_colour  = $48
pc_char     = $49
world_col   = $4A           ; the stage column drawn next (2 bytes)
run_left    = $4C
run_len     = $4D
run_pos     = $4E
cf4         = $4F           ; the column's floor and ceiling, half-rows
cc4         = $50
ckind       = $51
panel_left  = $52
panel_p0    = $53
panel_p1    = $54
trnd_seed   = $55
new_floor   = $56
new_ceil    = $57
band_top    = $58           ; rows of colour RAM that move with the screen
band_rows   = $59
band_left   = $5A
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
limb_n      = $D8
limb_px     = $D9
limb_pxh    = $DA
limb_py     = $DB
erase_req   = $DC
ux          = $DD
uy          = $DE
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
s_kind      = $E360         ; shots, MAX_SHOTS each
s_x         = $E370
s_xf        = $E380
s_y         = $E390
s_yf        = $E3A0
s_vx        = $E3B0
s_vxf       = $E3C0
s_vy        = $E3D0
s_vyf       = $E3E0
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
limb_x      = $E4C4         ; MAX_LIMB each
limb_y      = $E4D0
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
limb_sx     = $F6C0         ; the limb balls' sprites as worked out: x, x high,
limb_sxh    = $F6D0         ; ... and y (MAX_LIMB of each)
limb_sy     = $F6E0
limb_bx0    = $F6BB         ; the box the limb balls are in (units): left,
limb_bx1    = $F6BC         ; ... right (past it), top, bottom (past it)
limb_by0    = $F6BD
limb_by1    = $F6BE
eye_x       = $F6BF         ; the boss's eye this frame (units)
eye_y       = $F6F0
frow_front  = $F6F1         ; the screen FROW_HI is for
db_c1       = $F6F3         ; this frame's colours for orbs and plasma
db_c2       = $F6F4
e_top       = $F6F5         ; past the highest enemy there: loops start below it
s_top       = $F6F6         ; ... and shot
limb_sn     = $F6F7         ; the limbs' sprites (LIMB_S*), of balls in pairs
pend_on     = $F6F8         ; a ball waiting for the next to make a pair:
pend_sx     = $F6F9         ; ... its sprite's x, x high and y
pend_sxh    = $F6FA
pend_sy     = $F6FB
limb_sp     = $EE70         ; the limbs' sprites' pictures (MAX_LIMB)
frow_hi     = $ED80         ; the shown screen's rows: high bytes
crow_hi     = $EDA0         ; ... and their colours'
y_c5        = $EDC0         ; 5 * an orb's step down at each pixel row (168)
limb_dx     = $F700         ; a limb's step at each angle: cos * 7, sin * 7
limb_dy     = $F800
sq_lo       = $F900         ; quarter squares for SMUL, 512 of them
sq_hi       = $FB00
mod_1:
C_HUD_LINE      = $1E
C_LIFE          = $1F
C_GAUGE         = $22
C_LOGO          = $70
C_SURF_F        = $80
C_CSURF_F       = $81
C_SURF_H        = $82
C_CSURF_H       = $83
C_BODY0         = $84
C_FTOP0         = $85
C_CBOT0         = $86
C_BODY0E        = $87
C_FTOP0E        = $88
C_CBOT0E        = $89
C_BODY1         = $8A
C_FTOP1         = $8B
C_CBOT1         = $8C
C_BODY1E        = $8D
C_FTOP1E        = $8E
C_CBOT1E        = $8F
C_BODY2         = $90
C_FTOP2         = $91
C_CBOT2         = $92
C_BODY2E        = $93
C_FTOP2E        = $94
C_CBOT2E        = $95
C_BODY3         = $96
C_FTOP3         = $97
C_CBOT3         = $98
C_BODY3E        = $99
C_FTOP3E        = $9A
C_CBOT3E        = $9B
C_BODY4         = $9C
C_FTOP4         = $9D
C_CBOT4         = $9E
C_BODY4E        = $9F
C_FTOP4E        = $A0
C_CBOT4E        = $A1
C_BODY5         = $A2
C_FTOP5         = $A3
C_CBOT5         = $A4
C_BODY5E        = $A5
C_FTOP5E        = $A6
C_CBOT5E        = $A7
C_DEEP          = $A8
C_DEEP_BLACK    = $A9
C_TANK1         = $AA
C_TANKL         = $AB
C_TANKR         = $AC
C_TERRAIN_END   = $AD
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
P_LIMB          = $D4
P_LIMB2_0       = $D5
P_LIMB2_1       = $D6
P_LIMB2_2       = $D7
P_LIMB2_3       = $D8
P_LIMB2_4       = $D9
P_LIMB2_5       = $DA
P_LIMB2_6       = $DB
P_LIMB2_7       = $DC
P_LIMB2_8       = $DD
P_LIMB2_9       = $DE
P_LIMB2_10      = $DF
P_LIMB2_11      = $E0
P_LIMB2_12      = $E1
P_LIMB2_13      = $E2
P_LIMB2_14      = $E3
P_LIMB2_15      = $E4
P_CURSOR        = $E5
ROBOT_MUZZLE_X  = $04
ROBOT_MUZZLE_Y  = $0D
; ===========================================================================
; START
; ===========================================================================
        ORG $0810           ; SYS 2064
mod_2:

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

; ===========================================================================
; INTERRUPTS
; The raster interrupt runs three kinds of handler down the screen: IRQ_TOP
; in the top border sets the playfield up and the first eight sprites; the
; multiplexer's handlers reuse sprites further down; IRQ_HUD at line 219 sets
; the HUD up and starts the next frame. The CIA's timer interrupts 50 times a
; second for the music, and lets the raster interrupt in while it plays.
; ===========================================================================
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
        BMI ic_play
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

wait_frame:
        LDA frame_flag
        BEQ wait_frame
        LDA #0
        STA frame_flag
        RTS

; ===========================================================================
; SPRITES
; Everything that moves adds its sprites to a list with ADD_SPRITE: this
; frame's half of the VS_ tables, while the interrupts show last frame's.
; Once a frame the list is sorted top to bottom (starting from last frame's
; order, which is nearly right) into the display list the interrupts use
; next frame: entry n takes hardware sprite n AND 7, the first eight at the
; top of the screen, each later one once the sprite before it in that
; hardware sprite has been drawn. One that cannot be free in time is left
; out this frame.
; ===========================================================================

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


; ===========================================================================
; THE SCREEN
; There are two screens. One is shown while the next is made from it, three
; rows a frame, each row moved one character left; then the column coming in
; on the right is drawn from the stage's terrain. When the fine scroll has
; gone through all eight pixels, the screens swap. Bullets, shots and text
; are drawn into the screen shown each frame, saving what was under them, and
; put back before the screen is touched again.
; ===========================================================================
screen_work:
        LDA new_dl_base     ; this frame's sprites
        STA dl_base
        LDA new_dl_count
        STA dl_count
        JSR erase_objects
        JSR erase_card_maybe
        LDA flip_now
        BEQ sw_same
        JSR flip
sw_same:
        LDA front
        CMP frow_front
        BEQ sw_rows
        JSR front_tables
sw_rows:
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
        JSR copy_step
        JMP draw_objects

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
        DEC band_left
        BNE fl_noband
        LDA #0
        STA band_rows
fl_noband:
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
        LDA #0
        STA copy_row
        RTS

; Moves the colour RAM of the band of rows holding an old computer or a boss
; one character left, and puts the new column's colours in on the right.
shift_band:
        LDX band_top
        LDA #0
        STA t0
sb_row:
        LDA scr_hi,X
        ORA #>COLORS
        STA sb_s0+2
        STA sb_s1+2
        STA sb_s2+2
        STA sb_d0+2
        STA sb_d1+2
        STA sb_d2+2
        STA sb_new+2
        LDA scr_lo,X        ; (no row starts within 3 of a page's end)
        STA sb_d0+1
        CLC
        ADC #1
        STA sb_s0+1
        STA sb_d1+1
        ADC #1
        STA sb_s1+1
        STA sb_d2+1
        ADC #1
        STA sb_s2+1
        ADC #36
        STA sb_new+1
        BCC sb_go
        INC sb_new+2
sb_go:
        LDY #0
sb_copy:
sb_s0:
        LDA COLORS+1,Y
sb_d0:
        STA COLORS,Y
sb_s1:
        LDA COLORS+2,Y
sb_d1:
        STA COLORS+1,Y
sb_s2:
        LDA COLORS+3,Y
sb_d2:
        STA COLORS+2,Y
        INY
        INY
        INY
        CPY #39
        BNE sb_copy
        LDY t0
        LDA band_new,Y
sb_new:
        STA COLORS+39
        INX
        INC t0
        LDA t0
        CMP band_rows
        BNE sb_row
        RTS
; Two rows of the shown screen, moved left, into the other one, each frame
; (11 frames of the 16 between swaps); then the new column.
copy_step:
        LDX copy_row
        CPX #21
        BCC cs_rows
        BNE cs_done
        JSR render_column
        LDA #22
        STA copy_row
cs_done:
        RTS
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
; Fills a whole screen (the one at A, high byte) from the stage, as at the
; start of a stage: draws 40 columns into the other screen and copies them.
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
        LDA scr_hi,X
        ADC #>SCREEN_B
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

; The next column of the stage into COLBUF (and BAND_NEW, NEW_FLOOR).
render_column_data:
        JSR column_data
        ; sky, and a star
        LDX #20
        LDA #C_SKY
rd_sky:
        STA colbuf,X
        DEX
        BPL rd_sky
        JSR trnd
        AND #31
        CMP #21
        BCS rd_nostar
        TAX
        JSR trnd
        AND #7
        TAY
        LDA star_codes,Y
        STA colbuf,X
rd_nostar:
        ; machinery panels, one to three columns wide, each with a pattern a band
        LDA #0
        STA t1              ; 3 on a panel's first column: its edge
        LDA panel_left
        BNE rd_panel
        JSR trnd
        AND #3
        TAY
        LDA panel_widths,Y
        STA panel_left
        JSR trnd
        AND #7
        TAY
        LDA times6,Y
        STA panel_p0
        JSR trnd
        AND #7
        TAY
        LDA times6,Y
        STA panel_p1
        LDA #3
        STA t1
rd_panel:
        DEC panel_left
        LDA panel_p0
        CLC
        ADC #C_BODY0
        ADC t1
        STA t2              ; BODY of band 0; +1 its top, +2 its bottom
        LDA panel_p1
        CLC
        ADC #C_BODY0
        ADC t1
        STA t3              ; BODY of band 1
        ; the floor
        LDA cf4
        ASL
        ASL
        STA t0
        LDA #168
        SEC
        SBC t0
        STA t0              ; its surface, in pixels from the top
        CLC
        ADC #32
        STA new_floor
        LDA cc4
        ASL
        ASL
        ADC #32
        STA new_ceil
        LDA t0
        LSR
        LSR
        LSR
        TAX
        LDA ckind
        CMP #1
        BNE rd_floor
        JSR tank_tile
rd_ftank:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_ftank
        BCS rd_ceiling
rd_floor:
        LDA t0
        AND #4
        BNE rd_fhalf
        LDA #C_SURF_F
        STA seq
        LDA t2
        STA seq+1
        LDA t3
        STA seq+3
        CLC
        ADC #1
        STA seq+2
        LDA #C_DEEP
        STA seq+4
        STA seq+5
        BNE rd_fput
rd_fhalf:
        LDA #C_SURF_H
        STA seq
        LDA t2
        STA seq+2
        CLC
        ADC #1
        STA seq+1
        LDA t3
        STA seq+4
        CLC
        ADC #1
        STA seq+3
        LDA #C_DEEP
        STA seq+5
rd_fput:
        LDY #0
rd_fl:
        LDA seq,Y
        STA colbuf,X
        CPY #5
        BCS rd_fdeep
        INY
rd_fdeep:
        INX
        CPX #21
        BCC rd_fl
        ; the ceiling
rd_ceiling:
        LDA cc4
        BEQ rd_over
        SEC
        SBC #1
        LSR
        TAX                 ; the row of its surface
        LDA ckind
        CMP #2
        BNE rd_ceil
        JSR tank_tile
rd_ctank:
        STA colbuf,X
        DEX
        BPL rd_ctank
        BMI rd_over
rd_ceil:
        LDA cc4
        AND #1
        BNE rd_chalf
        LDA #C_CSURF_F
        STA seq
        LDA t2
        STA seq+1
        LDA t3
        STA seq+3
        CLC
        ADC #2
        STA seq+2
        LDA #C_DEEP
        STA seq+4
        STA seq+5
        BNE rd_cput
rd_chalf:
        LDA #C_CSURF_H
        STA seq
        LDA t2
        STA seq+2
        CLC
        ADC #2
        STA seq+1
        LDA t3
        STA seq+4
        CLC
        ADC #2
        STA seq+3
        LDA #C_DEEP
        STA seq+5
rd_cput:
        LDY #0
rd_cl:
        LDA seq,Y
        STA colbuf,X
        CPY #5
        BCS rd_cdeep
        INY
rd_cdeep:
        DEX
        BPL rd_cl
rd_over:
        ; the colours of the band, if one is moving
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

; A tank or pillar: its left, right or only column.
tank_tile:
        LDA run_len
        CMP #1
        BEQ tt_one
        LDA run_pos
        BEQ tt_left
        LDA #C_TANKR
        RTS
tt_left:
        LDA #C_TANKL
        RTS
tt_one:
        LDA #C_TANK1
        RTS

; The next column's heights from the stage's runs: CF4 (floor), CC4
; (ceiling), both in half-rows, and CKIND (1 a tank, 2 a pillar from above).
column_data:
        LDA run_left
        BNE cd_same
        LDY #0
        LDA (run_ptr),Y
        CMP #$FF
        BEQ cd_end          ; past the end: the arena goes on
        TAX
        AND #63
        STA cf4
        TXA
        ASL
        ROL
        ROL
        AND #3
        STA ckind
        INY
        LDA (run_ptr),Y
        STA cc4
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
        LDA #0
        STA ckind
        RTS

; A small random number generator just for the terrain, so a stage always
; looks the same.
trnd:
        LDA trnd_seed
        ASL
        BCC tr_done
        EOR #$1D
tr_done:
        STA trnd_seed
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
        CLC
eo_d:
        ADC #>(COLORS-SCREEN_A) ; to its colour (FRONT_TABLES sets it)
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

; For drawing into the screen shown: its rows (FROW_HI), and how far its
; characters are from their colours (for ERASE_OBJECTS).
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
        LDA #>COLORS
        SEC
        SBC front
        STA eo_d+1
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
mod_3:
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
; screen: entry n is hardware sprite n.
set_eight:
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_0
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_1
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_2
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_3
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_4
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_5
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_6
        INX
        CPX it_end
        BEQ se_done
        LDY dl_idx,X
        JSR ss_7
        INX
se_done:
        RTS
mod_4:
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
        LDA state_t
        ORA state_t+1
        CMP #30
        BCC tt_wait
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
        STA stage_index
        STA new_entry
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
        TXA
        ASL
        ASL
        ASL
        ADC #$5A
        STA trnd_seed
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
        STA panel_left
        STA prop_on
        STA band_rows
        STA boss_draw
        STA scroll_x
        STA scroll_x+1
        STA scroll_sub
        STA flip_now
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

; Puts back the terrain's characters, which the boss and the C64's hi-res
; arena borrow.
restore_terrain:
        LDX #0
rt_loop:
        LDA terrain_chars,X
        STA CHARSET+$80*8,X
        LDA terrain_chars+$100,X
        STA CHARSET+$80*8+$100,X
        INX
        BNE rt_loop
        ; and which of their rows are solid
        LDX #$80
rt_solid:
        LDA solid_lo_init,X
        STA solid_lo,X
        LDA solid_hi_init,X
        STA solid_hi,X
        INX
        BNE rt_solid
        RTS

; ---------------------------------------------------------------------------
; The states of a stage
; ---------------------------------------------------------------------------
do_ready:
        JSR update_world
        LDA state_t
        CMP #READY_TIME
        BCC sr_wait
        LDA #1
        STA scrolling
        LDA #ST_PLAY
        JMP enter_state
sr_wait:
        RTS

do_play:
        JSR update_world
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
        BNE sc_cmp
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
        BNE sc_waves
        LDA #1
        STA flip_now
sc_waves:
        JMP spawn_waves
sc_still:
        RTS
mod_5:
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
        LDX #6
it_stars:
        LDY star_codes,X
        STA air,Y
        DEX
        BPL it_stars
        LDX #C_BULLET0
it_bul:
        STA air,X
        INX
        CPX #C_SHOT0+4
        BNE it_bul
        ; solid rows of each character, which the boss and old computers change
        LDX #0
it_solid:
        LDA solid_lo_init,X
        STA solid_lo,X
        LDA solid_hi_init,X
        STA solid_hi,X
        INX
        BNE it_solid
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
        JSR init_limb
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
        LDA #$FF
        STA frow_front
        LDA #$FF            ; no sprite's flags set yet
        LDX #7
it_hw:
        STA hw_attr,X
        DEX
        BPL it_hw
        JMP init_big

; A limb's step at each angle: 7 pixels across (cos) and down (sin)
init_limb:
        LDX #0
il_loop:
        TXA
        CLC
        ADC #64
        TAY
        LDA sin_tab,Y
        LDY #7
        JSR smul
        STA limb_dx,X
        LDA sin_tab,X
        LDY #7
        JSR smul
        STA limb_dy,X
        INX
        BNE il_loop
        RTS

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

; A = sin * Y / 128, sin signed (-127..127), Y 0-255. Keeps X.
; By quarter squares: a * b = f(a + b) - f(|a - b|), f(n) = n * n / 4.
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

; The stage's bullet velocities at 64 angles: x in units, y in pixels, 8.8.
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
        DEX
        BPL mv_angle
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

; The old computer coming in: its characters into the pool, its band of
; colours, where it stands.
start_prop:
        LDY #2
        LDA (props_ptr),Y
        TAX                 ; which
        INY
        LDA (props_ptr),Y   ; the floor under it, in half-rows
        ASL
        ASL
        STA t0
        LDA #168
        SEC
        SBC t0
        LSR
        LSR
        LSR                 ; the row of the floor's surface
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
        ; its colours move with it while it is on screen
        LDA prop_row
        STA band_top
        LDA prop_h
        STA band_rows
        LDA prop_w
        CLC
        ADC #41
        STA band_left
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
code1_end:
; ---- characters ($2000): font, sky, HUD, big text, bullets, terrain
        ORG $2000
mod_6:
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
        BYTE $7E,$06,$0C,$18,$30,$60,$7E,$00,$00,$00,$10,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$03,$00,$00,$00,$08,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$FF,$00,$70,$FE,$FE,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$18,$18,$18,$18,$18,$00,$18,$00
        BYTE $00,$FC,$FC,$FC,$FC,$FC,$FC,$00,$00,$00,$00,$00,$00,$00,$40,$00
        BYTE $00,$00,$00,$00,$0C,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$10
        BYTE $00,$00,$00,$02,$00,$00,$00,$00,$18,$18,$30,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$7E,$3C,$7E,$3C,$7E,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$38,$18,$30,$00,$00,$00,$00,$3C,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$38,$38,$00,$00,$00,$00,$00,$00,$00,$00,$00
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
        BYTE $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $FF,$EA,$EA,$EA,$EA,$E9,$E5,$D5,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $FF,$FF,$AA,$00,$00,$FF,$AA,$AA,$AA,$AA,$FF,$00,$55,$00,$55,$AA
        BYTE $00,$00,$00,$00,$FF,$FF,$AA,$00,$55,$00,$55,$AA,$00,$00,$00,$00
        BYTE $55,$00,$FF,$AA,$55,$00,$FF,$AA,$00,$FF,$FF,$AA,$55,$00,$FF,$AA
        BYTE $AA,$FF,$00,$55,$AA,$FF,$FF,$00,$15,$00,$3F,$2A,$15,$00,$3F,$2A
        BYTE $00,$3F,$3F,$2A,$15,$00,$3F,$2A,$2A,$3F,$00,$15,$2A,$3F,$3F,$00
        BYTE $3A,$3A,$35,$35,$30,$30,$3F,$3F,$00,$FF,$3F,$3F,$3A,$3A,$35,$35
        BYTE $35,$35,$3A,$3A,$3F,$3F,$FF,$00,$3A,$3A,$35,$35,$30,$30,$3F,$3F
        BYTE $00,$3F,$3F,$3F,$3A,$3A,$35,$35,$35,$35,$3A,$3A,$3F,$3F,$3F,$00
        BYTE $E7,$E7,$E7,$E7,$E7,$E7,$E7,$E7,$00,$FF,$E7,$E7,$E7,$E7,$E7,$E7
        BYTE $E7,$E7,$E7,$E7,$E7,$E7,$FF,$00,$27,$27,$27,$27,$27,$27,$27,$27
        BYTE $00,$3F,$27,$27,$27,$27,$27,$27,$27,$27,$27,$27,$27,$27,$3F,$00
        BYTE $44,$11,$44,$11,$44,$11,$44,$11,$00,$FF,$44,$11,$44,$11,$44,$11
        BYTE $11,$44,$11,$44,$11,$44,$FF,$00,$04,$11,$04,$11,$04,$11,$04,$11
        BYTE $00,$3F,$04,$11,$04,$11,$04,$11,$11,$04,$11,$04,$11,$04,$3F,$00
        BYTE $AA,$AA,$BA,$AA,$AA,$BA,$AA,$AA,$00,$FF,$AA,$BA,$AA,$AA,$BA,$AA
        BYTE $AA,$BA,$AA,$AA,$BA,$AA,$FF,$00,$2A,$2A,$3A,$2A,$2A,$3A,$2A,$2A
        BYTE $00,$3F,$2A,$3A,$2A,$2A,$3A,$2A,$2A,$3A,$2A,$2A,$3A,$2A,$3F,$00
        BYTE $96,$82,$96,$82,$96,$AA,$AA,$AA,$00,$FF,$AA,$82,$96,$82,$96,$82
        BYTE $82,$96,$82,$96,$82,$AA,$FF,$00,$16,$02,$16,$02,$16,$2A,$2A,$2A
        BYTE $00,$3F,$2A,$02,$16,$02,$16,$02,$02,$16,$02,$16,$02,$2A,$3F,$00
        BYTE $44,$11,$44,$11,$44,$11,$44,$11,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$3C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$2F,$1B,$1B,$1B,$1B,$1B,$1B
        BYTE $00,$F8,$E4,$E4,$E4,$E4,$E4,$E4,$00,$00,$00,$00,$00,$00,$00,$00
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
mod_7:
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
        BYTE $00,$00,$00,$00,$20,$00,$00,$28,$00,$00,$28,$00,$00,$08,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$A8,$00,$00,$AA,$00,$00,$2E,$00,$00,$BE,$00,$00,$BE,$00,$00,$AA,$00,$00,$AA,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$00,$00,$15,$00
        BYTE $01,$69,$00,$01,$69,$00,$00,$7A,$00,$00,$BE,$40,$00,$BA,$40,$00,$AA,$00,$00,$69,$00
        BYTE $00,$15,$00,$00,$10,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom3
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$00,$00,$54,$00,$00,$59,$00,$01,$A9,$00
        BYTE $01,$AA,$40,$02,$A2,$80,$01,$82,$80,$06,$82,$80,$01,$82,$40,$01,$82,$50,$01,$AA,$40
        BYTE $00,$AA,$40,$00,$55,$00,$00,$14,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; boom4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$10,$00,$01,$01,$00,$01,$45,$40,$04,$00,$50
        BYTE $04,$40,$50,$05,$01,$10,$01,$00,$10,$04,$00,$00,$00,$00,$40,$00,$00,$00,$00,$41,$00
        BYTE $00,$01,$50,$00,$44,$40,$00,$15,$40,$00,$14,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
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
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$55,$00,$00,$55,$00,$01,$55,$40,$01,$55,$40
        BYTE $05,$55,$50,$05,$55,$50,$00,$00,$00,$00,$00,$00,$05,$55,$50,$05,$55,$50,$01,$55,$40
        BYTE $01,$55,$40,$00,$55,$00,$00,$55,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; eye1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$55,$00,$00,$55,$00,$01,$55,$40,$00,$00,$00
        BYTE $0F,$AA,$A0,$0F,$AA,$A0,$0F,$82,$A0,$0F,$82,$A0,$0F,$AA,$A0,$0B,$AA,$A0,$00,$00,$00
        BYTE $01,$55,$40,$00,$55,$00,$00,$55,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; eye2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FE,$00,$00,$FF,$00,$03,$FF,$80,$03,$EA,$80
        BYTE $0F,$AA,$A0,$0F,$AA,$A0,$0F,$82,$A0,$0F,$82,$A0,$0F,$AA,$A0,$0B,$AA,$A0,$02,$AA,$80
        BYTE $02,$AA,$80,$00,$AA,$00,$00,$AA,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$38,$00,$00,$BA,$00
        BYTE $00,$FA,$00,$02,$FA,$40,$02,$AA,$40,$02,$AA,$40,$02,$A9,$40,$00,$A9,$00,$00,$65,$00
        BYTE $00,$14,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_0
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$83,$80,$0B,$AB,$A0
        BYTE $0F,$AF,$A0,$2F,$A7,$A4,$2A,$A6,$A4,$2A,$A6,$A4,$2A,$96,$94,$0A,$9A,$90,$06,$56,$50
        BYTE $01,$41,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_1
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$80,$00,$0B,$A0,$00,$0F,$A3,$80
        BYTE $2F,$A7,$A0,$2A,$A7,$A0,$2A,$A7,$A4,$2A,$96,$A4,$0A,$9A,$A4,$06,$5A,$94,$01,$4A,$90
        BYTE $00,$06,$50,$00,$01,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_2
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$E0,$00,$02,$E8,$00,$03,$E8,$00,$0B,$E9,$00
        BYTE $0A,$A9,$00,$0A,$A9,$80,$0A,$A5,$80,$02,$A6,$90,$01,$96,$90,$00,$5A,$90,$00,$AA,$50
        BYTE $00,$2A,$40,$00,$19,$40,$00,$05,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_3
        BYTE $00,$00,$00,$00,$00,$00,$00,$E0,$00,$02,$E8,$00,$03,$E8,$00,$0B,$E9,$00,$0A,$A9,$00
        BYTE $0A,$A9,$00,$0A,$A5,$00,$02,$A6,$80,$01,$96,$80,$00,$5E,$90,$00,$AA,$90,$00,$AA,$90
        BYTE $00,$AA,$50,$00,$2A,$40,$00,$19,$40,$00,$05,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_4
        BYTE $00,$00,$00,$00,$00,$00,$00,$38,$00,$00,$BA,$00,$00,$FA,$00,$02,$FA,$40,$02,$AA,$40
        BYTE $02,$AA,$40,$02,$A9,$40,$00,$A9,$00,$00,$65,$00,$00,$D6,$00,$02,$FA,$40,$02,$AA,$40
        BYTE $02,$AA,$40,$02,$A9,$40,$00,$A9,$00,$00,$65,$00,$00,$14,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_5
        BYTE $00,$00,$00,$00,$00,$00,$00,$0E,$00,$00,$2E,$80,$00,$3E,$80,$00,$BE,$90,$00,$AA,$90
        BYTE $00,$AA,$90,$00,$AA,$50,$02,$EA,$40,$03,$D9,$40,$0B,$E5,$00,$0A,$A9,$00,$0A,$A9,$00
        BYTE $0A,$A5,$00,$02,$A4,$00,$01,$94,$00,$00,$50,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_6
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0E,$00,$00,$2E,$80,$00,$3E,$80,$00,$BE,$90
        BYTE $00,$AA,$90,$02,$AA,$90,$03,$AA,$50,$0B,$EA,$40,$0A,$99,$40,$0A,$A5,$00,$0A,$A5,$00
        BYTE $02,$A4,$00,$01,$94,$00,$00,$50,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_7
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$80,$00,$0B,$A0,$03,$8F,$A0
        BYTE $0B,$AF,$A4,$0F,$AA,$A4,$2F,$AA,$A4,$2A,$AA,$94,$2A,$AA,$90,$2A,$96,$50,$0A,$91,$40
        BYTE $06,$50,$00,$01,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_8
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$83,$80,$0B,$AB,$A0
        BYTE $0F,$AF,$A0,$2F,$AF,$A4,$2A,$AA,$A4,$2A,$AA,$A4,$2A,$AA,$94,$0A,$9A,$90,$06,$56,$50
        BYTE $01,$41,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_9
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$80,$00,$0B,$A0,$00,$0F,$A3,$80
        BYTE $2F,$AB,$A0,$2A,$AF,$A0,$2A,$AF,$A4,$2A,$AA,$A4,$0A,$AA,$A4,$06,$6A,$94,$01,$4A,$90
        BYTE $00,$06,$50,$00,$01,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_10
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$E0,$00,$02,$E8,$00,$03,$E8,$00,$0B,$E9,$00
        BYTE $0A,$AE,$00,$0A,$AE,$80,$0A,$BE,$80,$02,$BE,$90,$01,$AA,$90,$00,$AA,$90,$00,$AA,$50
        BYTE $00,$2A,$40,$00,$19,$40,$00,$05,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_11
        BYTE $00,$00,$00,$00,$00,$00,$00,$E0,$00,$02,$E8,$00,$03,$E8,$00,$0B,$E9,$00,$0A,$A9,$00
        BYTE $0A,$A9,$00,$0A,$AE,$00,$02,$AE,$80,$01,$BE,$80,$00,$BE,$90,$00,$AA,$90,$00,$AA,$90
        BYTE $00,$AA,$50,$00,$2A,$40,$00,$19,$40,$00,$05,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_12
        BYTE $00,$00,$00,$00,$00,$00,$00,$38,$00,$00,$BA,$00,$00,$FA,$00,$02,$FA,$40,$02,$AA,$40
        BYTE $02,$AA,$40,$02,$A9,$40,$00,$B9,$00,$00,$BA,$00,$00,$FA,$00,$02,$FA,$40,$02,$AA,$40
        BYTE $02,$AA,$40,$02,$A9,$40,$00,$A9,$00,$00,$65,$00,$00,$14,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_13
        BYTE $00,$00,$00,$00,$00,$00,$00,$0E,$00,$00,$2E,$80,$00,$3E,$80,$00,$BE,$90,$00,$AA,$90
        BYTE $00,$AA,$90,$00,$EA,$50,$02,$EA,$40,$03,$E9,$40,$0B,$E9,$00,$0A,$A9,$00,$0A,$A9,$00
        BYTE $0A,$A5,$00,$02,$A4,$00,$01,$94,$00,$00,$50,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_14
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0E,$00,$00,$2E,$80,$00,$3E,$80,$00,$BE,$90
        BYTE $00,$EA,$90,$02,$EA,$90,$03,$EA,$50,$0B,$E9,$40,$0A,$A9,$40,$0A,$A9,$00,$0A,$A5,$00
        BYTE $02,$A4,$00,$01,$94,$00,$00,$50,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; limb2_15
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$03,$80,$00,$0B,$A0,$03,$8F,$A0
        BYTE $0B,$AF,$A4,$0F,$AA,$A4,$2F,$A6,$A4,$2A,$A6,$94,$2A,$A6,$90,$2A,$96,$50,$0A,$91,$40
        BYTE $06,$50,$00,$01,$40,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; cursor
        BYTE $00,$00,$00,$3F,$FC,$00,$3F,$FC,$00,$3F,$FC,$00,$3F,$FC,$00,$3F,$FC,$00,$3F,$FC,$00
        BYTE $3F,$FC,$00,$3F,$FC,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE 0
; ---- more of the program, and its data
        ORG $4000
code2:
mod_8:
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
        BPL us_cooling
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
        DEC p_cool
        BPL us_c
        LDA #$FF
        STA p_cool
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
        LDA #SFX_SHOT
        JSR sfx_play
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
        LDY #$04            ; +40000, or +60000 once past 60000
        LDA next_life+1
        CMP #$06
        BCC asc_40
        LDY #$06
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
        LDA p_x
        CLC
        ADC #8
        STA t0
        LDA p_y
        STA t1
        LDA #<txt_1up
        LDX #>txt_1up
        JMP popup_text
asc_done:
        RTS

; ---------------------------------------------------------------------------
; The HUD, rows 21-24 of screen A
; ---------------------------------------------------------------------------
draw_hud:
        LDX #39
dh_clear:
        LDA #C_HUD_LINE
        STA SCREEN_A+21*40,X
        LDA #BLUE
        STA COLORS+21*40,X
        LDA #C_SKY
        STA SCREEN_A+22*40,X
        STA SCREEN_A+23*40,X
        STA SCREEN_A+24*40,X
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
mod_9:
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
        BEQ wsp_one         ; one more than the count, as in the web game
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
        BCS ue_by0
        STA box_x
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
        CMP #$FE            ; no faster than -3.2 pixels a frame (-1.6 units)
        BCS md_go
        LDA e_vxf,X
        CMP #$66
        BCS md_go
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
        LDA #1              ; 1.1 pixels a frame, away from the middle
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
        LDA #$FF            ; the head has gone: swim on after it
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
        ; turn at most 1.6 units a frame towards it, between 6 and 122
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
        SEC
        SBC e_x,X
        EOR e_aux,X
        BMI mr_step         ; behind it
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
        ; velocity from the stage's table at 64 angles, scaled by b_mul/8
        LDA b_ang
        LSR
        LSR
        TAX
        LDA vel_x,X
        STA t2
        LDA vel_xh,X
        STA t3
        LDA vel_y,X
        STA t4
        LDA vel_yh,X
        STA t5
        LDA b_mul
        CMP #8
        BEQ sh_set
        ; scale: v * b_mul / 8, b_mul 5-10
        STY t9
        LDX #t2
        JSR scale8
        LDX #t4
        JSR scale8
        LDY t9
sh_set:
        LDA t2
        STA bl_vxf,Y
        LDA t3
        STA bl_vx,Y
        LDA t4
        STA bl_vyf,Y
        LDA t5
        STA bl_vy,Y
        LDX sh_x
        RTS

; The 16-bit signed value at zero page X, times b_mul/8.
scale8:
        LDA 0,X
        STA t6
        LDA 1,X
        STA t7
        ; t6/t7 = v/8
        LDY #3
sc8_sh:
        LDA t7
        CMP #$80
        ROR t7
        ROR t6
        DEY
        BNE sc8_sh
        ; v * (b_mul - 8) / 8 added to v
        LDA b_mul
        SEC
        SBC #8
        BEQ sc8_done
        BMI sc8_less
        TAY
sc8_add:
        LDA 0,X
        CLC
        ADC t6
        STA 0,X
        LDA 1,X
        ADC t7
        STA 1,X
        DEY
        BNE sc8_add
        RTS
sc8_less:
        EOR #$FF
        ADC #1
        TAY
sc8_sub:
        LDA 0,X
        SEC
        SBC t6
        STA 0,X
        LDA 1,X
        SBC t7
        STA 1,X
        DEY
        BNE sc8_sub
sc8_done:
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
        LDA e_aux,X         ; thrown back, the way it faced
        EOR #$FE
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
        ; shots against enemies: those in the list UPDATE_ENEMIES made
        LDX s_top
        JMP cl_snext
cl_shot:
        LDA s_kind,X
        BEQ cl_snext
        STX cl_s
        LDA s_x,X           ; outside the box they are all in: none hit
        CMP box_x
        BCC cl_boss
        BEQ cl_boss
        STA t7
        LDA s_y,X
        CMP box_y0
        BCC cl_boss
        BEQ cl_boss
        CMP box_y1
        BCS cl_boss
        STA t6
        LDY act_n
cl_en:
        DEY
        BMI cl_boss
        LDA t6
        SEC
        SBC act_y,Y
        BCS cl_dy
        EOR #$FF
        ADC #1
cl_dy:
        CMP act_hh,Y        ; half height + 2 (0: can't be hit)
        BCS cl_en
        LDA t7
        SEC
        SBC act_x,Y
        BCS cl_dx
        EOR #$FF
        ADC #1
cl_dx:
        CMP act_hw,Y        ; (half width + 3) in units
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
        BMI cl_shot_j2177
        JMP cl_shot
cl_shot_j2177:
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
        ; the boss's body
        LDA boss_phase
        BEQ cl_done
        JMP boss_touch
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
        ; the floor under it
        LDA sk_x,X
        SEC
        SBC #32
        BCC uf_skdraw
        ASL
        BCS uf_skdraw
        SEC
        SBC disp_xscroll
        BCC uf_skdraw
        LSR
        LSR
        LSR
        TAY
        LDA col_floor,Y
        SEC
        SBC #4
        CMP sk_y,X
        BCS uf_skdraw
        ; landed: bounce at 0.45, slower each time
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
mod_10:
; ===========================================================================
; DRAWN INTO THE SCREEN EACH FRAME
; Shots, bullets and popups are characters, put into the shown screen after
; the last frame's have been taken out (see PUT_CELL). The card (the text of
; GET READY, WARNING and so on) is drawn the same way, under them, but only
; when it changes; its blinking line blinks by changing its colour.
; ===========================================================================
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
        ; its row, and its picture: the shot at one of four heights in it
        LDA s_y,X
        SEC
        SBC #32
        CMP #168
        BCS ds_next
        TAY
        LSR
        AND #3
        ORA #C_SHOT0
        STA pc_char
        TYA
        LSR
        LSR
        LSR
        TAY
        LDA scr_lo,Y
        STA ptr
        STA cptr
        LDA frow_hi,Y
        STA ptr+1
        LDA crow_hi,Y
        STA cptr+1
        ; its column (allowing for the fine scroll)
        LDA s_x,X
        SEC
        SBC xs_base
        BCC ds_next
        CMP #160
        BCS ds_next
        LSR
        LSR
        TAY
        STX t7
        LDA pc_char
        JSR put_here
        LDX t7
        BCC ds_next
        ; something there: into the terrain, if solid at the shot's row
        TAY
        LDA s_y,X
        AND #7              ; (32 is a multiple of 8)
        STA t9
        CMP solid_lo,Y
        BCC ds_next
        LDA solid_hi,Y
        CMP t9
        BCC ds_next
        LDA #0
        STA s_kind,X
        CPY #C_BOSS_FIRST   ; off the boss's armour, with a tink
        BCC ds_next
        LDA boss_phase
        BEQ ds_next
        JSR boss_glance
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
        ; its row, and 5 * its step down in it (of three)
        LDA bl_y,X
        SEC
        SBC #32
        CMP #168
        BCS db_next
        TAY
        LDA y_c5,Y
        STA t8
        TYA
        LSR
        LSR
        LSR
        TAY
        LDA scr_lo,Y
        STA ptr
        STA cptr
        LDA frow_hi,Y
        STA ptr+1
        LDA crow_hi,Y
        STA cptr+1
        ; its column, and its step across
        LDA bl_x,X
        SEC
        SBC xs_base
        BCC db_next
        CMP #160
        BCS db_next
        TAY
        AND #3
        STA t5
        TYA
        LSR
        LSR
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
        ; across two cells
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
        JMP db_n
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
        BEQ ph_no
        TXA
        LDX obj_n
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
        ; ZZ in big bevelled blocks: a block for each pixel of the font
        LDA #MULTI+YELLOW
        STA obj_colour
        LDA #0
        STA obj_air
        STA big_i
        LDA #14             ; the blocks of ZZ fill columns 14-24
        STA big_col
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
        ; STAGE n
        LDA stage5
        CLC
        ADC #'1'
        STA txt_stage_n+6
        LDA #<txt_stage_n
        LDX #>txt_stage_n
        LDY #3
        JSR print_big
        LDA #YELLOW
        STA obj_colour
        LDX stage5
        LDA stage_name_lo,X
        PHA
        LDA stage_name_hi,X
        TAX
        PLA
        LDY #8
        JSR print_centre
        LDA loop
        BEQ cr_noloop
        CLC
        ADC #'1'
        STA txt_loop+5
        LDA #RED
        STA obj_colour
        LDA #<txt_loop
        LDX #>txt_loop
        LDY #10
        JSR print_centre
cr_noloop:
        LDA #CYAN
        STA obj_colour
        LDA #16
        JSR blink_start
        LDA #<txt_ready
        LDX #>txt_ready
        LDY #12
        JSR print_centre
        JSR blink_end
        LDA stage_index
        BNE cr_done
        LDA #WHITE
        STA obj_colour
        LDA #<txt_help1
        LDX #>txt_help1
        LDY #15
        JSR print_centre
        LDA #<txt_help2
        LDX #>txt_help2
        LDY #16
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
        ; "<BOSS> FIXED"
        LDX stage5
        LDA boss_name_lo,X
        STA src
        LDA boss_name_hi,X
        STA src+1
        JSR strlen
        CLC
        ADC #6
        STA t0
        LDA #40
        SEC
        SBC t0
        LSR
        STA t1
        TAY
        LDX #8
        JSR print_here
        LDA #<txt_fixed
        STA src
        LDA #>txt_fixed
        STA src+1
        LDA t1
        CLC
        ADC t0
        SEC
        SBC #6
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
        CLC
        ADC #'0'
        STA txt_line+21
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
        BNE pt_line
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
mod_11:
; ===========================================================================
; DATA
; ===========================================================================

; ---- sprites and the multiplexer
on_mask:    BYTE 0,1,3,7,15,31,63,127,255
sprite_bit: BYTE 1,2,4,8,16,32,64,128
not_bit:    BYTE $FE,$FD,$FB,$F7,$EF,$DF,$BF,$7F

; ---- the terrain
star_codes:   BYTE $1B,$1C,$1D,$23,$24,$25,$26,$1C
panel_widths: BYTE 1,2,3,2
times6:       BYTE 0,6,12,18,24,30,0,18

; ---- the ship: speed (S 0-3) in units of two pixels, and in pixels, 8.8
ship_spd_lo:  BYTE 160,205,250,38
ship_spd_hi:  BYTE 0,0,0,1
ship_vspd_lo: BYTE 64,154,243,77
ship_vspd_hi: BYTE 1,1,1,2
; where it hits the terrain, in pixels from its top left
hull_x:       BYTE 28,10,12,3
hull_y:       BYTE 7,3,10,7
; its weapons: each shot's offset from the gun (pixels) and speed (units
; and pixels, 8.8), for weapons 1-4
volley_n:     BYTE 1,2,4,5
volley_first: BYTE 0,1,3,7
volley_dx:    BYTE 0, 0,0, 0,0,$FC,$FC, 0,0,0,$FC,$FC
volley_dy:    BYTE 0, $FD,3, $FD,3,0,0, 0,$FB,5,0,0
volley_vx:    BYTE 3, 3,3, 3,3,2,2, 3,3,3,2,2
volley_vxf:   BYTE 0, 0,0, 0,0,$CD,$CD, $40,$40,$40,$E6,$E6
volley_vy:    BYTE 0, 0,0, 0,0,$FE,1, 0,0,0,$FE,1
volley_vyf:   BYTE 0, 0,0, 0,0,$66,$9A, 0,0,0,$33,$CD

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

; ---- the bosses: head, disc, wing, head, C64
eye_shut:     BYTE 100,100,100,100,40
eye_opening:  BYTE 8,8,8,8,0
eye_open:     BYTE 160,160,160,160,70
eye_cycle:    BYTE 20,20,20,20,110       ; 276 = 256 + 20
eye_cycle_hi: BYTE 1,1,1,1,0
pattern_base: BYTE 0,4,8,0,12
patterns:     BYTE ATK_FAN,ATK_RING,ATK_GUNS,ATK_SPIRAL
              BYTE ATK_RING,ATK_SPAWN,ATK_FAN,ATK_SPIRAL
              BYTE ATK_GUNS,ATK_FAN,ATK_SPIRAL,ATK_RING
              BYTE ATK_FAN,ATK_SPIRAL,ATK_RING,ATK_GUNS
atk_count:    BYTE 3,2,8,18,4
atk_every:    BYTE 20,28,10,4,18
atk_lo:       BYTE <at_fan,<at_ring,<at_guns,<at_spiral,<at_spawn
atk_hi:       BYTE >at_fan,>at_ring,>at_guns,>at_spiral,>at_spawn
limb_len0:    BYTE 8,6,0,8,0
limb_len1:    BYTE 0,6,0,0,0
limb_sway:    BYTE 12,14,16,18,20,21,23,25,27,29,31,33
syntax_letters:
        BYTE $80+$3F,$80+19,$80+25,$80+14,$80+20,$80+1
        BYTE $80+24,$80+5,$80+18,$80+18,$80+15,$80+18
; the arena's floor and ceiling for the C64's hi-res screen
arena_hires:
        BYTE $FF,$00,$FF,$AA,$55,$AA,$55,$AA
        BYTE $55,$AA,$55,$AA,$55,$FF,$00,$FF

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
name_s1:      ASCIIZ "THE CLOUD"
name_s2:      ASCIIZ "ELECTRON"
name_s3:      ASCIIZ "WALL STREET"
name_s4:      ASCIIZ "SHAREWARE"
name_s5:      ASCIIZ "COMMODORE 64"
name_b1:      ASCIIZ "THE HALLUCINATION"
name_b2:      ASCIIZ "THE MEMORY HOG"
name_b3:      ASCIIZ "THE BLACK SWAN"
name_b4:      ASCIIZ "THE BLUE SCREEN"
name_b5:      ASCIIZ "?SYNTAX ERROR"

logo_text:    ASCIIZ "ZZ"
txt_how1:     ASCIIZ "JOYSTICK IN PORT 2"
txt_how2:     ASCIIZ "HOLD FIRE TO SHOOT AND CHARGE"
txt_how3:     ASCIIZ "LET GO TO FIRE THE BEAM"
txt_press:    ASCIIZ "PRESS FIRE TO PLAY"
txt_stage_n:  ASCIIZ "STAGE 1"
txt_loop:     ASCIIZ "LOOP 2"
txt_ready:    ASCIIZ "GET READY"
txt_help1:    ASCIIZ "JOYSTICK TO FLY"
txt_help2:    ASCIIZ "HOLD FIRE TO CHARGE, LET GO TO BLAST"
txt_warning:  ASCIIZ "WARNING"
txt_huge:     ASCIIZ "A HUGE BUG IS APPROACHING FAST"
txt_clear:    ASCIIZ "STAGE CLEAR"
txt_fixed:    ASCIIZ " FIXED"
txt_bonus:    ASCIIZ "NO MISS BONUS 5000"
txt_began:    ASCIIZ "BACK WHERE IT ALL BEGAN"
txt_readyc:   ASCIIZ "READY."
txt_over:     ASCIIZ "GAME OVER"
txt_score:    ASCIIZ "SCORE 0000000"
txt_newhigh:  ASCIIZ "NEW HIGH SCORE"
txt_enter:    ASCIIZ "ENTER YOUR INITIALS"
txt_updown:   ASCIIZ "UP AND DOWN TO CHANGE, FIRE FOR NEXT"
txt_pilots:   ASCIIZ "TOP PILOTS"
txt_again:    ASCIIZ "PRESS FIRE TO PLAY AGAIN"
txt_line:     ASCIIZ "1. ZAC 0050000 STAGE 5"
txt_1up:      ASCIIZ "1UP"
txt_warn:     ASCIIZ "<!"
txt_speed:    ASCIIZ "SPEED UP"
txt_weapon:   ASCIIZ "WEAPON UP"
txt_pod:      ASCIIZ "POD"

; ---- big text: the 3x4 cells of a letter, and their tables (INIT_BIG)
qb_lo:      BYTE <(qb_cells),<(qb_cells+64),<(qb_cells+128),<(qb_cells+192)
            BYTE <(qb_cells+256),<(qb_cells+320),<(qb_cells+384),<(qb_cells+448)
            BYTE <(qb_cells+512),<(qb_cells+576),<(qb_cells+640),<(qb_cells+704)
qb_hi:      BYTE >(qb_cells),>(qb_cells+64),>(qb_cells+128),>(qb_cells+192)
            BYTE >(qb_cells+256),>(qb_cells+320),>(qb_cells+384),>(qb_cells+448)
            BYTE >(qb_cells+512),>(qb_cells+576),>(qb_cells+640),>(qb_cells+704)
qb_down:    BYTE 0,0,0,1,1,1,2,2,2,3,3,3
qb_across:  BYTE 0,1,2,0,1,2,0,1,2,0,1,2
mod_12:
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
mod_13:
; ---- which pixel rows of each character are solid: first row, last row (8 = none)
solid_lo_init:
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $00,$00,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
solid_hi_init:
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $07,$07,$07,$03,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
; ---- the terrain characters, to put back after a boss has borrowed them
terrain_chars:
        BYTE $FF,$FF,$AA,$00,$00,$FF,$AA,$AA,$AA,$AA,$FF,$00,$55,$00,$55,$AA
        BYTE $00,$00,$00,$00,$FF,$FF,$AA,$00,$55,$00,$55,$AA,$00,$00,$00,$00
        BYTE $55,$00,$FF,$AA,$55,$00,$FF,$AA,$00,$FF,$FF,$AA,$55,$00,$FF,$AA
        BYTE $AA,$FF,$00,$55,$AA,$FF,$FF,$00,$15,$00,$3F,$2A,$15,$00,$3F,$2A
        BYTE $00,$3F,$3F,$2A,$15,$00,$3F,$2A,$2A,$3F,$00,$15,$2A,$3F,$3F,$00
        BYTE $3A,$3A,$35,$35,$30,$30,$3F,$3F,$00,$FF,$3F,$3F,$3A,$3A,$35,$35
        BYTE $35,$35,$3A,$3A,$3F,$3F,$FF,$00,$3A,$3A,$35,$35,$30,$30,$3F,$3F
        BYTE $00,$3F,$3F,$3F,$3A,$3A,$35,$35,$35,$35,$3A,$3A,$3F,$3F,$3F,$00
        BYTE $E7,$E7,$E7,$E7,$E7,$E7,$E7,$E7,$00,$FF,$E7,$E7,$E7,$E7,$E7,$E7
        BYTE $E7,$E7,$E7,$E7,$E7,$E7,$FF,$00,$27,$27,$27,$27,$27,$27,$27,$27
        BYTE $00,$3F,$27,$27,$27,$27,$27,$27,$27,$27,$27,$27,$27,$27,$3F,$00
        BYTE $44,$11,$44,$11,$44,$11,$44,$11,$00,$FF,$44,$11,$44,$11,$44,$11
        BYTE $11,$44,$11,$44,$11,$44,$FF,$00,$04,$11,$04,$11,$04,$11,$04,$11
        BYTE $00,$3F,$04,$11,$04,$11,$04,$11,$11,$04,$11,$04,$11,$04,$3F,$00
        BYTE $AA,$AA,$BA,$AA,$AA,$BA,$AA,$AA,$00,$FF,$AA,$BA,$AA,$AA,$BA,$AA
        BYTE $AA,$BA,$AA,$AA,$BA,$AA,$FF,$00,$2A,$2A,$3A,$2A,$2A,$3A,$2A,$2A
        BYTE $00,$3F,$2A,$3A,$2A,$2A,$3A,$2A,$2A,$3A,$2A,$2A,$3A,$2A,$3F,$00
        BYTE $96,$82,$96,$82,$96,$AA,$AA,$AA,$00,$FF,$AA,$82,$96,$82,$96,$82
        BYTE $82,$96,$82,$96,$82,$AA,$FF,$00,$16,$02,$16,$02,$16,$2A,$2A,$2A
        BYTE $00,$3F,$2A,$02,$16,$02,$16,$02,$02,$16,$02,$16,$02,$2A,$3F,$00
        BYTE $44,$11,$44,$11,$44,$11,$44,$11,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$3C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$2F,$1B,$1B,$1B,$1B,$1B,$1B
        BYTE $00,$F8,$E4,$E4,$E4,$E4,$E4,$E4,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
; ---- the 5x7 font for big text: seven rows, each a table by screen code
big_font0:
        BYTE $00,$0E,$1E,$0E,$1E,$1F,$1F,$0E,$11,$0E,$07,$11,$10,$11,$11,$0E
        BYTE $1E,$0E,$1E,$0F,$1F,$11,$11,$11,$11,$11,$1F,$00,$00,$00,$00,$00
        BYTE $00,$04,$00,$00,$00,$00,$00,$04,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $0E,$04,$0E,$1F,$02,$1F,$06,$1F,$0E,$0E,$00,$00,$02,$00,$08,$0E
big_font1:
        BYTE $00,$11,$11,$11,$11,$10,$10,$11,$11,$04,$02,$12,$10,$1B,$19,$11
        BYTE $11,$11,$11,$10,$04,$11,$11,$11,$11,$11,$01,$00,$00,$00,$00,$00
        BYTE $00,$04,$00,$00,$00,$00,$00,$04,$00,$00,$15,$00,$00,$00,$00,$00
        BYTE $11,$0C,$11,$02,$06,$10,$08,$01,$11,$11,$0C,$00,$04,$00,$04,$11
big_font2:
        BYTE $00,$11,$11,$10,$11,$10,$10,$10,$11,$04,$02,$14,$10,$15,$15,$11
        BYTE $11,$11,$11,$10,$04,$11,$11,$11,$0A,$0A,$02,$00,$00,$00,$00,$00
        BYTE $00,$04,$00,$00,$00,$00,$00,$08,$00,$00,$0E,$00,$00,$00,$00,$00
        BYTE $13,$04,$01,$04,$0A,$1E,$10,$02,$11,$11,$0C,$00,$08,$00,$02,$01
big_font3:
        BYTE $00,$1F,$1E,$10,$11,$1E,$1E,$17,$1F,$04,$02,$18,$10,$15,$13,$11
        BYTE $1E,$11,$1E,$0E,$04,$11,$11,$15,$04,$04,$04,$00,$00,$00,$00,$00
        BYTE $00,$04,$00,$00,$00,$00,$00,$00,$00,$00,$1F,$00,$00,$0E,$00,$00
        BYTE $15,$04,$02,$02,$12,$01,$1E,$04,$0E,$0F,$00,$00,$10,$00,$01,$02
big_font4:
        BYTE $00,$11,$11,$10,$11,$10,$10,$11,$11,$04,$02,$14,$10,$11,$11,$11
        BYTE $10,$15,$14,$01,$04,$11,$11,$15,$0A,$04,$08,$00,$00,$00,$00,$00
        BYTE $00,$04,$00,$00,$00,$00,$00,$00,$00,$00,$0E,$00,$0C,$00,$00,$00
        BYTE $19,$04,$04,$01,$1F,$01,$11,$08,$11,$01,$0C,$00,$08,$00,$02,$04
big_font5:
        BYTE $00,$11,$11,$11,$11,$10,$10,$11,$11,$04,$12,$12,$10,$11,$11,$11
        BYTE $10,$12,$12,$01,$04,$11,$0A,$1B,$11,$04,$10,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$15,$00,$04,$00,$0C,$00
        BYTE $11,$04,$08,$11,$02,$11,$11,$08,$11,$02,$0C,$00,$04,$00,$04,$00
big_font6:
        BYTE $00,$11,$1E,$0E,$1E,$1F,$10,$0F,$11,$0E,$0C,$11,$1F,$11,$11,$0E
        BYTE $10,$0D,$11,$1E,$04,$0E,$04,$11,$11,$04,$1F,$00,$00,$00,$00,$00
        BYTE $00,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$08,$00,$0C,$00
        BYTE $0E,$0E,$1F,$0E,$02,$0E,$0E,$08,$0E,$0C,$00,$00,$02,$00,$08,$04
big_rows_lo: BYTE <big_font0,<big_font1,<big_font2,<big_font3,<big_font4,<big_font5,<big_font6
big_rows_hi: BYTE >big_font0,>big_font1,>big_font2,>big_font3,>big_font4,>big_font5,>big_font6
; ---- the old computers: size, characters, map, colours, solid tops
prop0_chars:   ; ibm: 26 characters, 10x5
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF
        BYTE $00,$00,$00,$00,$00,$00,$00,$F0,$D5,$D4,$D0,$D0,$D0,$D0,$D0,$D0
        BYTE $55,$00,$00,$00,$00,$00,$00,$00,$55,$01,$00,$00,$00,$00,$00,$00
        BYTE $50,$50,$50,$50,$50,$50,$50,$50,$D0,$D0,$D0,$D0,$D0,$D0,$D4,$D5
        BYTE $00,$00,$00,$00,$00,$00,$00,$55,$00,$00,$00,$00,$00,$00,$01,$55
        BYTE $00,$00,$00,$00,$3F,$3A,$3A,$3A,$EA,$EA,$55,$00,$FF,$AA,$AA,$AA
        BYTE $AA,$AA,$55,$00,$FF,$AA,$AA,$AA,$AA,$AA,$55,$00,$FF,$00,$2A,$03
        BYTE $AA,$A6,$55,$00,$FF,$00,$A8,$C0,$90,$50,$50,$00,$FF,$80,$8A,$80
        BYTE $00,$00,$00,$00,$FF,$00,$AA,$F0,$00,$00,$00,$00,$FC,$24,$25,$25
        BYTE $00,$00,$00,$3F,$36,$39,$15,$00,$3A,$3A,$00,$FF,$66,$99,$55,$00
        BYTE $AA,$AA,$00,$FF,$66,$99,$55,$00,$15,$15,$00,$FF,$66,$99,$55,$00
        BYTE $50,$50,$00,$F0,$52,$92,$51,$00,$85,$85,$80,$80,$AA,$AA,$55,$00
        BYTE $54,$54,$00,$00,$AA,$AA,$55,$00,$24,$24,$24,$24,$A4,$A4,$54,$00
prop0_map:
        BYTE $20,$C0,$C1,$C1,$C1,$C1,$C1,$C2,$20,$20
        BYTE $20,$C0,$C3,$C4,$C4,$C4,$C5,$C6,$20,$20
        BYTE $20,$C0,$C7,$C8,$C8,$C8,$C9,$C6,$20,$20
        BYTE $20,$CA,$CB,$CC,$CC,$CD,$CE,$CF,$D0,$D1
        BYTE $D2,$D3,$D4,$D4,$D4,$D5,$D6,$D7,$D8,$D9
prop0_cram:
        BYTE $09,$09,$09,$09,$09,$09,$09,$09,$09,$09
        BYTE $09,$09,$0B,$09,$09,$09,$09,$09,$09,$09
        BYTE $09,$09,$0B,$09,$09,$09,$09,$09,$09,$09
        BYTE $09,$09,$09,$09,$09,$09,$09,$09,$09,$09
        BYTE $09,$09,$09,$09,$09,$09,$09,$09,$09,$09
prop0_tops:
        BYTE $06,$06,$06,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $03,$03,$02,$00,$00,$00,$00,$00,$00,$00
prop1_chars:   ; c64: 22 characters, 14x4
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF,$95,$96
        BYTE $00,$00,$00,$00,$00,$FF,$55,$AA,$00,$00,$00,$00,$00,$FF,$55,$95
        BYTE $9A,$9A,$9A,$9A,$9A,$9A,$9A,$9A,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$9A,$9A,$9A,$96,$95,$95,$55,$00
        BYTE $AA,$AA,$AA,$AA,$55,$55,$55,$00,$A5,$A5,$A5,$95,$55,$55,$55,$00
        BYTE $00,$00,$00,$00,$01,$01,$02,$02,$00,$3F,$25,$25,$25,$25,$15,$00
        BYTE $00,$FF,$55,$55,$55,$55,$55,$00,$00,$F7,$7D,$55,$7D,$55,$55,$00
        BYTE $00,$C0,$40,$40,$40,$40,$40,$00,$FF,$EA,$E0,$EA,$EA,$EA,$55,$00
        BYTE $FF,$AA,$00,$AA,$AA,$6A,$55,$00,$FF,$AA,$3C,$AA,$AA,$AA,$55,$00
        BYTE $FF,$AA,$00,$AA,$AA,$AA,$55,$00,$FF,$A9,$09,$A9,$A9,$A9,$55,$00
        BYTE $02,$02,$02,$02,$00,$03,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00
prop1_map:
        BYTE $20,$20,$20,$20,$20,$20,$C0,$C1,$C2,$C2,$C2,$C3,$C0,$20
        BYTE $20,$20,$20,$20,$20,$20,$C0,$C4,$C5,$C5,$C5,$C6,$C0,$20
        BYTE $20,$20,$20,$20,$20,$20,$C0,$C7,$C8,$C8,$C8,$C9,$CA,$20
        BYTE $CB,$CC,$CC,$CC,$CC,$CD,$CE,$CF,$D0,$D1,$D2,$D3,$D4,$D5
prop1_cram:
        BYTE $09,$09,$09,$09,$09,$09,$09,$0B,$0B,$0B,$0B,$0B,$09,$09
        BYTE $09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09
        BYTE $09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09,$09
        BYTE $0B,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$09,$09,$09,$09,$0B,$09
prop1_tops:
        BYTE $04,$04,$04,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$04
prop2_chars:   ; zx81: 22 characters, 10x4
        BYTE $00,$00,$00,$00,$00,$00,$0C,$0C,$00,$00,$00,$0A,$08,$08,$08,$08
        BYTE $00,$00,$00,$AA,$00,$3F,$FF,$FF,$00,$00,$00,$AA,$00,$FF,$FF,$FF
        BYTE $00,$00,$00,$AA,$01,$C1,$F1,$F1,$0C,$0C,$00,$AA,$55,$55,$55,$55
        BYTE $00,$00,$00,$80,$40,$40,$40,$40,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $F1,$F1,$F1,$F1,$F1,$F1,$F1,$F1,$55,$55,$55,$55,$55,$55,$75,$55
        BYTE $40,$40,$40,$40,$40,$40,$40,$40,$00,$00,$00,$00,$37,$25,$00,$00
        BYTE $00,$00,$00,$00,$77,$55,$00,$00,$0F,$08,$00,$00,$77,$54,$00,$00
        BYTE $08,$08,$08,$08,$09,$09,$05,$00,$FF,$3F,$00,$00,$55,$55,$55,$00
        BYTE $FF,$FF,$00,$00,$55,$55,$55,$00,$F1,$C1,$01,$01,$55,$55,$55,$00
        BYTE $55,$75,$55,$55,$55,$55,$55,$00,$40,$40,$40,$40,$40,$40,$40,$00
prop2_map:
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$C0,$20
        BYTE $20,$20,$20,$C1,$C2,$C3,$C3,$C4,$C5,$C6
        BYTE $20,$20,$C7,$C8,$C9,$C9,$C9,$CA,$CB,$CC
        BYTE $CD,$CE,$CF,$D0,$D1,$D2,$D2,$D3,$D4,$D5
prop2_cram:
        BYTE $09,$09,$09,$09,$09,$09,$09,$09,$09,$09
        BYTE $09,$09,$09,$09,$0B,$0B,$0B,$0B,$0B,$09
        BYTE $09,$09,$09,$09,$0B,$0B,$0B,$0B,$0B,$09
        BYTE $0B,$09,$0B,$09,$0B,$0B,$0B,$0B,$0B,$09
prop2_tops:
        BYTE $06,$02,$02,$02,$02,$00,$02,$07,$00,$00,$00,$00,$00,$03,$03,$00
        BYTE $00,$00,$00,$00,$00,$00
prop_cols:   BYTE 10,14,10
prop_rows:   BYTE 5,4,4
prop_nchars: BYTE 26,22,22
prop_chars_lo: BYTE <prop0_chars,<prop1_chars,<prop2_chars
prop_chars_hi: BYTE >prop0_chars,>prop1_chars,>prop2_chars
prop_map_lo: BYTE <prop0_map,<prop1_map,<prop2_map
prop_map_hi: BYTE >prop0_map,>prop1_map,>prop2_map
prop_cram_lo: BYTE <prop0_cram,<prop1_cram,<prop2_cram
prop_cram_hi: BYTE >prop0_cram,>prop1_cram,>prop2_cram
prop_tops_lo: BYTE <prop0_tops,<prop1_tops,<prop2_tops
prop_tops_hi: BYTE >prop0_tops,>prop1_tops,>prop2_tops
; ---- the bosses: characters, map, colour RAM, colours and where their eye is
boss0_chars:   ; THE HALLUCINATION: 87 characters (87 before merging), 14x10
        BYTE $00,$00,$00,$00,$00,$00,$02,$0C,$00,$00,$00,$00,$00,$00,$03,$02
        BYTE $00,$00,$00,$00,$03,$02,$0E,$08,$00,$00,$00,$00,$00,$00,$03,$0E
        BYTE $00,$00,$00,$03,$02,$0E,$3A,$EF,$08,$38,$E8,$A8,$AB,$BF,$FF,$FF
        BYTE $0E,$3A,$2A,$AA,$FF,$FF,$FF,$EA,$00,$00,$00,$FF,$FE,$FF,$FF,$FF
        BYTE $38,$28,$E8,$AA,$AA,$AA,$AA,$AA,$0A,$38,$E8,$A8,$A8,$AA,$AA,$AA
        BYTE $00,$00,$00,$00,$00,$80,$E0,$A8,$00,$00,$00,$00,$03,$0D,$05,$35
        BYTE $00,$02,$32,$D2,$5A,$5B,$57,$57,$AF,$BE,$AA,$AF,$FF,$FF,$FF,$FF
        BYTE $EA,$AA,$FF,$FF,$FF,$FF,$FA,$AB,$AA,$AA,$FE,$FF,$FF,$FF,$AA,$FF
        BYTE $AA,$AA,$AA,$AA,$EA,$EA,$AA,$FA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AA,$EA,$BB,$AF,$AB,$AA,$AA,$AA,$AB,$AA,$AA,$AA,$EB,$EB,$BF
        BYTE $00,$80,$C0,$C0,$E0,$F0,$F0,$E0,$00,$00,$00,$00,$00,$03,$01,$0D
        BYTE $00,$03,$0D,$35,$D5,$55,$55,$55,$D5,$55,$55,$55,$55,$55,$55,$55
        BYTE $57,$57,$57,$57,$56,$56,$55,$55,$FE,$FB,$EF,$BF,$FF,$FF,$FF,$FF
        BYTE $BF,$FF,$FF,$FF,$FE,$EA,$AF,$BF,$FF,$FF,$FF,$FF,$AA,$FF,$FE,$FE
        BYTE $FA,$EA,$EA,$EA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AB,$AB
        BYTE $BF,$AF,$AA,$AA,$AA,$AA,$AA,$AA,$A8,$A8,$AA,$AB,$AA,$AA,$AA,$AA
        BYTE $00,$00,$00,$00,$00,$00,$00,$80,$00,$00,$01,$00,$00,$00,$00,$00
        BYTE $35,$D5,$5C,$00,$00,$00,$00,$00,$55,$40,$C3,$00,$00,$00,$00,$00
        BYTE $55,$00,$30,$00,$00,$00,$00,$00,$55,$15,$CD,$00,$00,$00,$00,$00
        BYTE $FE,$FA,$FB,$FB,$2E,$2A,$2A,$0A,$FF,$FF,$FF,$FA,$AA,$AA,$AA,$AA
        BYTE $FA,$EA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$EA,$EA,$EA
        BYTE $EA,$EA,$EA,$BA,$BA,$BA,$BA,$BA,$AA,$AA,$AA,$AB,$AB,$AB,$AB,$AB
        BYTE $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$00,$00,$00,$00,$03,$00,$00,$00
        BYTE $00,$00,$00,$00,$58,$FF,$3F,$0F,$00,$00,$00,$00,$C3,$40,$55,$55
        BYTE $00,$00,$00,$00,$20,$00,$FF,$FF,$00,$00,$00,$00,$CD,$15,$55,$55
        BYTE $2A,$2A,$2A,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AB,$AB,$AF,$AE,$BA
        BYTE $EA,$EA,$EA,$AA,$AA,$AA,$AB,$AB,$BA,$BA,$BA,$BA,$FE,$FE,$FF,$FF
        BYTE $AB,$AF,$AF,$AF,$BF,$BF,$FF,$FF,$03,$03,$00,$00,$00,$00,$00,$00
        BYTE $FF,$FF,$FF,$3F,$0F,$03,$00,$00,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$3F
        BYTE $FF,$FF,$FF,$FE,$FE,$FE,$FE,$FE,$AA,$AA,$AA,$EA,$BA,$AE,$AB,$AA
        BYTE $AA,$BF,$AB,$AA,$AA,$AA,$EA,$FE,$AA,$AA,$FF,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AF,$FE,$AA,$AA,$AA,$AF,$FF,$FA,$EA,$AA,$AB,$BF,$FF,$FF,$FF
        BYTE $AF,$BF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FE,$FE,$FB
        BYTE $FF,$FF,$FF,$FF,$FF,$FC,$FC,$F0,$0F,$0F,$03,$00,$00,$00,$00,$00
        BYTE $57,$5F,$5F,$D3,$33,$03,$00,$00,$AA,$FF,$FF,$FF,$BF,$EB,$EA,$FA
        BYTE $AF,$FF,$FF,$FF,$FF,$FF,$BF,$AA,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$BF
        BYTE $FF,$FF,$FF,$FF,$FF,$FF,$FF,$AA,$FF,$FF,$FF,$FF,$FF,$FE,$EB,$FF
        BYTE $FF,$FF,$FF,$FB,$EF,$BF,$FF,$FF,$EB,$EF,$BF,$FF,$FF,$FF,$FF,$FC
        BYTE $F0,$F0,$F0,$C0,$C0,$C0,$00,$00,$3F,$0F,$02,$03,$00,$00,$00,$00
        BYTE $AA,$FF,$BF,$A8,$E8,$38,$08,$0C,$AA,$FF,$FF,$FF,$2A,$3A,$0E,$02
        BYTE $AB,$FF,$FF,$FF,$00,$00,$00,$00,$FF,$FF,$FF,$FF,$E8,$28,$38,$08
        BYTE $FF,$FF,$FC,$A8,$E8,$38,$0A,$0E,$F0,$C0,$00,$00,$00,$00,$00,$00
        BYTE $02,$00,$00,$00,$00,$00,$00,$00,$03,$00,$00,$00,$00,$00,$00,$00
        BYTE $0E,$02,$03,$00,$00,$00,$00,$00
boss0_map:
        BYTE $20,$20,$20,$20,$20,$20,$82,$83,$20,$84,$85,$20,$20,$20
        BYTE $20,$20,$20,$20,$20,$86,$87,$88,$89,$8A,$8B,$8C,$20,$20
        BYTE $20,$20,$20,$8D,$8E,$8F,$90,$91,$92,$93,$94,$95,$96,$20
        BYTE $20,$97,$98,$99,$9A,$9B,$9C,$9D,$9E,$93,$9F,$A0,$A1,$20
        BYTE $A3,$A4,$A5,$A6,$A7,$A8,$A9,$AA,$93,$93,$AB,$AC,$AD,$AE
        BYTE $AF,$B0,$B1,$B2,$B3,$B4,$93,$93,$93,$B5,$B6,$B7,$B8,$AE
        BYTE $20,$B9,$BA,$BB,$BC,$BD,$BE,$BF,$C0,$C1,$C2,$C3,$C4,$20
        BYTE $20,$20,$20,$C5,$C6,$C7,$C8,$C9,$CA,$CB,$CC,$CD,$CE,$20
        BYTE $20,$20,$20,$20,$20,$CF,$D0,$D1,$D2,$D3,$D4,$D5,$20,$20
        BYTE $20,$20,$20,$20,$20,$20,$D6,$D7,$20,$D8,$D7,$20,$20,$20
boss0_cram:
        BYTE $08,$08,$08,$08,$08,$08,$09,$09,$08,$09,$09,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$09,$09,$09,$09,$09,$09,$0E,$08,$08
        BYTE $08,$08,$08,$09,$09,$09,$09,$09,$09,$08,$0E,$0E,$0E,$08
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$09,$08,$0E,$0E,$0E,$08
        BYTE $08,$09,$09,$09,$09,$09,$09,$09,$08,$08,$0E,$0E,$0E,$0E
        BYTE $0A,$0A,$09,$0A,$09,$08,$08,$08,$08,$0E,$0E,$0E,$0E,$0E
        BYTE $08,$0A,$0A,$0A,$0A,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08
        BYTE $08,$08,$08,$0A,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08
        BYTE $08,$08,$08,$08,$08,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$0E,$08,$0E,$0E,$08,$08,$08
boss0_solid_lo:
        BYTE $06,$06,$04,$06,$03,$00,$00,$03,$00,$00,$05,$04,$01,$00,$00,$00
        BYTE $00,$00,$00,$00,$01,$05,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $07,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$04,$04,$04
        BYTE $04,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00
boss0_solid_hi:
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$02,$02,$02,$02,$02,$07,$07,$07,$07,$07,$07,$07,$04,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$01,$05,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$02,$05,$07,$07,$07,$07,$07,$07,$07,$05,$03,$07,$07
        BYTE $03,$07,$07,$01,$00,$00,$02
boss1_chars:   ; THE MEMORY HOG: 79 characters (79 before merging), 14x10
        BYTE $00,$00,$00,$00,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$A0
        BYTE $00,$00,$00,$00,$00,$00,$00,$0A,$00,$00,$00,$02,$0F,$3F,$BE,$6A
        BYTE $00,$0A,$AB,$7F,$E7,$E9,$99,$A9,$AF,$5F,$EE,$EA,$EA,$E9,$D5,$65
        BYTE $EE,$E9,$E9,$A5,$A5,$95,$55,$55,$A0,$BA,$AA,$6A,$6A,$AA,$EA,$FE
        BYTE $00,$00,$B0,$BC,$AB,$AA,$AA,$AA,$00,$00,$00,$00,$00,$C0,$F0,$BC
        BYTE $00,$00,$00,$00,$00,$00,$02,$03,$3F,$3F,$BE,$FB,$BE,$AA,$AA,$A6
        BYTE $A6,$AE,$E9,$BD,$BF,$AD,$9D,$DD,$A5,$95,$55,$55,$57,$BB,$9A,$9A
        BYTE $65,$7B,$F9,$99,$E5,$A5,$A9,$A5,$56,$FF,$FF,$FF,$AB,$A9,$FE,$FE
        BYTE $AF,$AA,$AA,$AA,$AA,$EA,$BE,$AF,$AA,$FA,$BE,$AE,$AB,$AA,$AA,$AA
        BYTE $95,$95,$A5,$A7,$AF,$5E,$E9,$FA,$00,$00,$C0,$80,$A0,$E0,$BC,$B4
        BYTE $0A,$0E,$0E,$0A,$2A,$3A,$3A,$38,$55,$55,$D5,$F5,$BB,$BF,$00,$00
        BYTE $55,$56,$55,$55,$D5,$F5,$FB,$3F,$96,$55,$5D,$5D,$5F,$FF,$FE,$FA
        BYTE $95,$55,$55,$56,$57,$BF,$FF,$FE,$FE,$FA,$FA,$A5,$E9,$AA,$AA,$AA
        BYTE $AB,$AA,$AA,$AA,$EA,$BA,$AE,$AF,$6F,$5F,$9E,$A9,$A9,$A9,$9A,$95
        BYTE $FA,$96,$EA,$A9,$A9,$A5,$95,$55,$77,$FD,$DD,$DD,$FD,$7D,$7D,$7D
        BYTE $00,$00,$00,$00,$C0,$40,$40,$40,$20,$A0,$E0,$C0,$C0,$C0,$C0,$C0
        BYTE $0F,$0F,$0F,$03,$02,$02,$02,$02,$FB,$FB,$EE,$9A,$9A,$9A,$AA,$AA
        BYTE $FA,$EA,$A5,$A6,$9A,$9A,$9A,$9A,$AA,$FA,$AF,$AB,$AA,$AA,$AA,$AA
        BYTE $AB,$AB,$AA,$AA,$EA,$EA,$EA,$EA,$AF,$A5,$E9,$EA,$EB,$EB,$AF,$AF
        BYTE $F5,$55,$57,$7F,$FF,$DF,$DF,$DF,$7D,$7D,$FD,$DD,$DD,$D5,$D5,$D5
        BYTE $40,$70,$50,$50,$50,$50,$50,$50,$C0,$40,$40,$40,$60,$70,$30,$1C
        BYTE $02,$02,$02,$02,$0A,$0A,$0A,$2A,$AA,$BA,$BA,$BA,$BA,$AE,$AE,$AF
        BYTE $BA,$BA,$BA,$AE,$AF,$AA,$AA,$AA,$AA,$AA,$AA,$AB,$AF,$FA,$AA,$AB
        BYTE $EA,$EA,$EA,$AB,$AF,$BD,$FD,$F5,$BF,$7F,$7F,$7F,$7F,$FE,$FA,$FA
        BYTE $DF,$DF,$FF,$7F,$AF,$AB,$AA,$AA,$D5,$D5,$D5,$D5,$55,$55,$55,$D5
        BYTE $50,$50,$50,$50,$50,$50,$40,$40,$1F,$1F,$1F,$0F,$07,$07,$07,$01
        BYTE $00,$AA,$56,$5A,$6F,$7F,$FE,$BB,$A6,$A5,$AF,$5F,$A6,$AA,$69,$95
        BYTE $A9,$AA,$9A,$9B,$57,$97,$57,$5B,$AA,$6A,$E5,$F9,$F9,$99,$E5,$A5
        BYTE $AF,$BF,$FD,$55,$FF,$FF,$FF,$FF,$F7,$DF,$7F,$FF,$FF,$FF,$FD,$F5
        BYTE $FA,$EA,$EB,$EB,$DB,$5E,$7F,$D7,$AE,$AB,$AB,$AF,$AF,$55,$FD,$D5
        BYTE $D5,$D5,$D5,$75,$65,$65,$75,$B4,$40,$40,$40,$00,$00,$00,$00,$00
        BYTE $01,$00,$00,$00,$00,$00,$00,$00,$AA,$AA,$AA,$EE,$7D,$3F,$15,$05
        BYTE $BF,$AD,$9D,$D5,$75,$56,$56,$6E,$5A,$7A,$B6,$A9,$AB,$AB,$A7,$BD
        BYTE $AB,$A7,$B5,$5D,$F5,$57,$56,$5A,$FF,$55,$57,$FF,$FD,$D5,$A5,$A9
        BYTE $D7,$7D,$F5,$55,$55,$55,$55,$55,$55,$55,$55,$55,$55,$55,$55,$55
        BYTE $55,$5D,$5F,$55,$55,$55,$55,$54,$F4,$50,$50,$40,$40,$00,$00,$00
        BYTE $6B,$1F,$05,$01,$00,$00,$00,$00,$DD,$F5,$55,$55,$55,$05,$00,$00
        BYTE $5F,$6E,$6A,$6A,$59,$55,$55,$01,$AB,$AB,$AF,$A7,$FD,$F5,$55,$50
        BYTE $55,$55,$55,$55,$55,$55,$50,$00,$55,$55,$55,$54,$50,$00,$00,$00
        BYTE $50,$40,$00,$00,$00,$00,$00,$00
boss1_map:
        BYTE $20,$20,$20,$20,$20,$20,$82,$83,$20,$20,$20,$20,$20,$20
        BYTE $20,$20,$20,$84,$85,$86,$87,$88,$89,$8A,$8B,$20,$20,$20
        BYTE $20,$20,$8C,$8D,$8E,$8F,$90,$91,$92,$93,$94,$95,$20,$20
        BYTE $20,$20,$96,$97,$98,$99,$9A,$9B,$9C,$9D,$9E,$9F,$A0,$20
        BYTE $20,$20,$A1,$20,$20,$A3,$A4,$A5,$A6,$A7,$A8,$A9,$AA,$20
        BYTE $20,$20,$AB,$20,$AC,$AD,$AE,$AF,$B0,$B1,$B2,$B3,$B4,$20
        BYTE $20,$20,$B5,$B6,$B7,$B8,$B9,$BA,$BB,$BC,$BD,$BE,$BF,$20
        BYTE $20,$20,$C0,$C1,$C2,$C3,$C4,$C5,$C6,$C7,$C8,$C9,$20,$20
        BYTE $20,$20,$20,$20,$CA,$CB,$CC,$CD,$CE,$CF,$D0,$20,$20,$20
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
boss1_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$09,$09,$09,$09,$0D,$0D,$0D,$08,$08,$08
        BYTE $08,$08,$0D,$09,$0D,$09,$09,$09,$0D,$0D,$09,$0D,$08,$08
        BYTE $08,$08,$0D,$09,$09,$09,$09,$09,$0D,$09,$09,$0D,$0D,$08
        BYTE $08,$08,$0D,$08,$09,$09,$09,$0D,$0D,$0D,$0D,$0D,$0D,$08
        BYTE $08,$08,$0D,$08,$08,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$08,$08
        BYTE $08,$08,$0D,$09,$09,$09,$09,$0D,$0D,$0D,$0D,$0D,$08,$08
        BYTE $08,$08,$08,$0D,$0D,$0D,$0D,$0D,$0D,$08,$0D,$0D,$08,$08
        BYTE $08,$08,$08,$08,$0D,$0D,$09,$0D,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
boss1_solid_lo:
        BYTE $07,$07,$07,$03,$01,$00,$00,$00,$02,$05,$06,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$04,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
boss1_solid_hi:
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$05,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$02,$00,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$04,$03,$05,$07,$07,$06,$04,$01
boss2_chars:   ; THE BLACK SWAN: 62 characters (62 before merging), 14x10
        BYTE $00,$00,$00,$00,$00,$00,$02,$09,$00,$00,$00,$02,$29,$97,$54,$5C
        BYTE $04,$20,$B0,$40,$C0,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$02
        BYTE $00,$00,$00,$00,$02,$09,$25,$95,$00,$02,$09,$A5,$55,$55,$55,$55
        BYTE $A5,$55,$55,$55,$55,$57,$5C,$50,$50,$50,$40,$40,$00,$00,$0F,$FA
        BYTE $00,$00,$00,$00,$00,$38,$D0,$40,$00,$00,$00,$00,$80,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$03,$00,$00,$00,$00,$00,$00,$FF,$FA
        BYTE $00,$00,$00,$00,$00,$00,$00,$C0,$00,$00,$00,$00,$00,$00,$0A,$26
        BYTE $00,$00,$02,$09,$25,$9B,$BF,$FF,$09,$25,$95,$55,$5A,$FF,$FF,$FF
        BYTE $55,$55,$56,$6A,$A5,$EA,$EA,$FA,$55,$5A,$AA,$AA,$6A,$9E,$AB,$AA
        BYTE $6A,$AA,$AA,$A9,$A4,$90,$C0,$D0,$A9,$A4,$50,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$03,$0F,$3F,$0A,$0A,$2A,$3A,$FA,$FA,$FA,$FA
        BYTE $FE,$FE,$FE,$FA,$FA,$EA,$AA,$AA,$A0,$90,$9B,$97,$97,$97,$97,$55
        BYTE $00,$00,$FF,$FE,$FA,$FA,$EA,$AA,$1B,$1F,$AF,$9F,$9F,$97,$95,$55
        BYTE $FF,$FA,$EF,$AF,$BF,$BF,$AA,$AA,$AF,$FF,$FF,$FF,$EA,$AA,$6A,$6A
        BYTE $F5,$EA,$EA,$AA,$96,$A9,$A9,$A9,$AA,$5A,$A6,$A5,$AB,$AB,$A5,$95
        BYTE $74,$5C,$55,$57,$57,$57,$D7,$D7,$00,$00,$00,$00,$40,$C0,$C0,$C0
        BYTE $07,$01,$00,$00,$00,$00,$00,$00,$FA,$FA,$7A,$36,$15,$05,$05,$01
        BYTE $AA,$A9,$A5,$55,$55,$57,$5F,$FF,$5E,$5E,$7D,$7D,$FF,$F0,$F0,$C0
        BYTE $A9,$A5,$55,$5F,$FF,$00,$00,$00,$5D,$7E,$FA,$FA,$D5,$35,$3D,$3F
        BYTE $AA,$6A,$6A,$5A,$75,$5F,$55,$55,$6A,$6A,$96,$A9,$55,$55,$F5,$55
        BYTE $A9,$AB,$BD,$55,$55,$55,$5F,$7F,$55,$57,$57,$5F,$5F,$FF,$FF,$FF
        BYTE $DF,$7F,$FF,$FF,$FF,$FC,$FC,$F0,$C0,$C0,$C0,$00,$00,$00,$00,$00
        BYTE $FF,$00,$00,$00,$00,$00,$00,$00,$0F,$00,$00,$00,$00,$00,$00,$00
        BYTE $FF,$FF,$3F,$0F,$03,$00,$00,$00,$FF,$FF,$FF,$FF,$FF,$3F,$0F,$03
        BYTE $FF,$FF,$FF,$D5,$FD,$FF,$FF,$FF,$FF,$FD,$D5,$55,$55,$F5,$FF,$FF
        BYTE $C0,$60,$58,$56,$55,$55,$DF,$F0,$00,$00,$00,$00,$A0,$58,$56,$F5
        BYTE $00,$00,$00,$00,$00,$00,$00,$80,$3F,$0F,$03,$00,$00,$00,$00,$00
        BYTE $FF,$FF,$FF,$FF,$0F,$03,$00,$00,$F4,$FD,$FF,$FF,$FF,$FF,$FF,$0F
        BYTE $0F,$00,$00,$40,$C0,$D0,$F0,$F4,$E0,$34,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$40,$00,$00,$00,$00,$00,$03,$00,$00,$00,$00,$00,$00,$00
        BYTE $FC,$FD,$3F,$03,$00,$00,$00,$00,$00,$00,$40,$C0,$D0,$30,$0C,$00
boss2_map:
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$82,$83,$84,$20
        BYTE $20,$20,$20,$20,$20,$20,$20,$85,$86,$87,$88,$89,$8A,$8B
        BYTE $20,$8C,$8D,$8E,$20,$8F,$90,$91,$92,$93,$94,$95,$20,$20
        BYTE $96,$97,$98,$99,$9A,$9B,$9C,$9D,$9E,$9F,$A0,$A1,$20,$20
        BYTE $20,$A3,$A4,$A5,$A6,$A7,$A8,$A9,$AA,$AB,$AC,$AD,$20,$20
        BYTE $20,$20,$AE,$20,$20,$AF,$B0,$B1,$B2,$B3,$B4,$B5,$B6,$20
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$B7,$B8,$B9,$BA,$BB,$BC
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$BD,$BE,$BF,$20
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
boss2_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0E,$0E,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0E,$0B,$0B,$08
        BYTE $08,$0B,$0B,$0B,$08,$08,$0B,$0B,$0B,$0E,$0E,$08,$08,$08
        BYTE $0F,$0F,$0B,$0B,$0B,$0B,$0B,$0B,$0B,$0E,$0E,$0E,$08,$08
        BYTE $0F,$0F,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08,$08
        BYTE $08,$08,$0E,$08,$08,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$0E,$0E,$0E,$0E,$0E,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0E,$0E,$0E,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
boss2_solid_lo:
        BYTE $06,$03,$00,$07,$04,$01,$00,$00,$05,$04,$07,$06,$07,$06,$02,$00
        BYTE $00,$00,$00,$00,$05,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$04
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$04,$07,$00,$00,$00,$00,$00,$02,$00,$00,$02
boss2_solid_hi:
        BYTE $07,$07,$04,$07,$07,$07,$07,$07,$07,$04,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$02,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $01,$07,$07,$07,$04,$07,$07,$07,$07,$07,$07,$02,$00,$00,$04,$07
        BYTE $07,$07,$07,$07,$07,$02,$05,$07,$07,$01,$02,$00,$03,$06
boss3_chars:   ; THE BLUE SCREEN: 85 characters (85 before merging), 14x10
        BYTE $00,$00,$00,$00,$00,$00,$00,$04,$00,$00,$00,$00,$00,$00,$01,$06
        BYTE $00,$00,$00,$00,$80,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01
        BYTE $00,$00,$00,$00,$01,$06,$0A,$25,$08,$18,$68,$A8,$A9,$95,$55,$55
        BYTE $00,$00,$00,$A9,$55,$55,$55,$6A,$0A,$1A,$2A,$6A,$56,$55,$55,$55
        BYTE $00,$00,$00,$6A,$AA,$AA,$AA,$AA,$06,$1A,$28,$68,$AC,$AA,$AA,$AA
        BYTE $00,$00,$00,$00,$00,$80,$E0,$A8,$00,$00,$00,$00,$01,$07,$0F,$1F
        BYTE $00,$02,$12,$72,$FA,$F9,$FD,$FD,$A5,$96,$AA,$A5,$55,$55,$55,$55
        BYTE $6A,$AA,$55,$55,$55,$55,$5A,$A9,$AA,$AA,$56,$55,$55,$55,$AA,$55
        BYTE $AA,$AA,$AA,$AA,$6A,$6A,$AA,$5A,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AA,$EA,$BB,$AF,$AB,$AA,$AA,$AA,$AB,$AA,$AA,$AA,$EB,$EB,$BF
        BYTE $00,$80,$C0,$C0,$E0,$F0,$F0,$E0,$00,$00,$00,$00,$00,$01,$03,$07
        BYTE $00,$01,$07,$1F,$7F,$FF,$FF,$FF,$7F,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $FD,$FD,$FD,$FD,$FE,$FE,$FF,$FF,$56,$59,$65,$95,$55,$55,$55,$55
        BYTE $95,$55,$55,$55,$56,$6A,$A5,$95,$55,$55,$55,$55,$AA,$55,$56,$56
        BYTE $5A,$6A,$6A,$6A,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AB,$AB
        BYTE $BF,$AF,$AA,$AA,$AA,$AA,$AA,$AA,$A8,$A8,$AA,$AB,$AA,$AA,$AA,$AA
        BYTE $00,$00,$00,$00,$00,$00,$00,$80,$00,$00,$03,$00,$00,$00,$00,$00
        BYTE $1F,$7F,$04,$00,$00,$00,$00,$00,$FF,$C0,$41,$00,$00,$00,$00,$00
        BYTE $FF,$00,$10,$00,$00,$00,$00,$00,$FF,$3F,$47,$00,$00,$00,$00,$00
        BYTE $56,$5A,$59,$59,$26,$2A,$2A,$0A,$55,$55,$55,$5A,$AA,$AA,$AA,$AA
        BYTE $5A,$6A,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$EA,$EA,$EA
        BYTE $EA,$EA,$EA,$BA,$BA,$BA,$BA,$BA,$AA,$AA,$AA,$AB,$AB,$AB,$AB,$AB
        BYTE $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$00,$00,$00,$00,$03,$00,$00,$00
        BYTE $00,$00,$00,$00,$A4,$FF,$3F,$0F,$00,$00,$00,$00,$41,$C0,$FF,$FF
        BYTE $00,$00,$00,$00,$10,$00,$FF,$FF,$00,$00,$00,$00,$47,$3F,$FF,$FF
        BYTE $2A,$2A,$2A,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AA,$AB,$AB,$AF,$AE,$BA
        BYTE $EA,$EA,$EA,$AA,$AA,$AA,$AB,$AB,$BA,$BA,$BA,$BA,$FE,$FE,$FF,$FF
        BYTE $AB,$AF,$AF,$AF,$BF,$BF,$FF,$FF,$03,$03,$00,$00,$00,$00,$00,$00
        BYTE $FF,$FF,$FF,$3F,$0F,$03,$00,$00,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$3F
        BYTE $FF,$FF,$FF,$FE,$FE,$FE,$FE,$FE,$AA,$AA,$AA,$EA,$BA,$AE,$AB,$AA
        BYTE $AA,$BF,$AB,$AA,$AA,$AA,$EA,$FE,$AA,$AA,$FF,$AA,$AA,$AA,$AA,$AA
        BYTE $AA,$AF,$FE,$AA,$AA,$AA,$AF,$FF,$FA,$EA,$AA,$AB,$BF,$FF,$FF,$FF
        BYTE $AF,$BF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FE,$FE,$FB
        BYTE $FF,$FF,$FF,$FF,$FF,$FC,$FC,$F0,$0F,$0F,$03,$00,$00,$00,$00,$00
        BYTE $FF,$FF,$FF,$F3,$33,$03,$00,$00,$AA,$FF,$FF,$FF,$BF,$EB,$EA,$3A
        BYTE $AF,$FF,$FF,$FF,$FF,$FF,$BF,$AA,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$BF
        BYTE $FF,$FF,$FF,$FF,$FF,$FF,$FF,$AA,$FF,$FF,$FF,$FF,$FF,$FE,$EB,$FF
        BYTE $FF,$FF,$FF,$FB,$EF,$BF,$FF,$FF,$EB,$EF,$BF,$FF,$FF,$FF,$FF,$FC
        BYTE $F0,$F0,$F0,$C0,$C0,$C0,$00,$00,$AA,$FF,$BF,$A8,$E8,$38,$08,$0C
        BYTE $AA,$FF,$FF,$FF,$00,$00,$00,$00,$AB,$FF,$FF,$FF,$2A,$3A,$0A,$0E
        BYTE $FF,$FF,$FF,$FF,$00,$00,$00,$00,$FF,$FF,$FC,$E8,$28,$3A,$0E,$03
        BYTE $F0,$C0,$00,$00,$00,$00,$00,$00,$03,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$80,$00,$00,$00,$00,$00
boss3_map:
        BYTE $20,$20,$20,$20,$20,$20,$82,$20,$83,$84,$85,$20,$20,$20
        BYTE $20,$20,$20,$20,$20,$86,$87,$88,$89,$8A,$8B,$8C,$20,$20
        BYTE $20,$20,$20,$8D,$8E,$8F,$90,$91,$92,$93,$94,$95,$96,$20
        BYTE $20,$97,$98,$99,$9A,$9B,$9C,$9D,$9E,$93,$9F,$A0,$A1,$20
        BYTE $A3,$A4,$A5,$A6,$A7,$A8,$A9,$AA,$93,$93,$AB,$AC,$AD,$AE
        BYTE $AF,$B0,$B1,$B2,$B3,$B4,$93,$93,$93,$B5,$B6,$B7,$B8,$AE
        BYTE $20,$B9,$BA,$BB,$BC,$BD,$BE,$BF,$C0,$C1,$C2,$C3,$C4,$20
        BYTE $20,$20,$20,$C5,$C6,$C7,$C8,$C9,$CA,$CB,$CC,$CD,$CE,$20
        BYTE $20,$20,$20,$20,$20,$C5,$CF,$D0,$D1,$D2,$D3,$D4,$20,$20
        BYTE $20,$20,$20,$20,$20,$20,$20,$20,$D5,$D6,$20,$20,$20,$20
boss3_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$08,$08,$0E,$0E,$08,$08
        BYTE $08,$08,$08,$0F,$0F,$08,$08,$08,$08,$08,$0E,$0E,$0E,$08
        BYTE $08,$0F,$0F,$0F,$0F,$08,$08,$08,$08,$08,$0E,$0E,$0E,$08
        BYTE $0F,$0F,$0F,$0F,$0F,$08,$08,$08,$08,$08,$0E,$0E,$0E,$0E
        BYTE $0A,$0A,$0A,$0A,$0A,$08,$08,$08,$08,$0E,$0E,$0E,$0E,$0E
        BYTE $08,$0A,$0A,$0A,$0A,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08
        BYTE $08,$08,$08,$0A,$0A,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08
        BYTE $08,$08,$08,$08,$08,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$08,$08
        BYTE $08,$08,$08,$08,$08,$08,$08,$08,$0E,$08,$08,$08,$08,$08
boss3_solid_lo:
        BYTE $07,$06,$04,$07,$04,$00,$03,$00,$03,$00,$05,$04,$01,$00,$00,$00
        BYTE $00,$00,$00,$00,$01,$05,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $07,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$04,$04,$04
        BYTE $04,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$02
boss3_solid_hi:
        BYTE $07,$07,$04,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$02,$02,$02,$02,$02,$07,$07,$07,$07,$07,$07,$07,$04,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$01,$05,$07,$07,$07,$07,$07,$07,$07
        BYTE $07,$07,$07,$02,$05,$07,$07,$07,$07,$07,$07,$07,$05,$07,$03,$07
        BYTE $03,$07,$01,$00,$02
boss4_chars:   ; ?SYNTAX ERROR: 101 characters (101 before merging), 15x12
        BYTE $00,$00,$00,$00,$00,$03,$0F,$1F,$00,$00,$00,$00,$C0,$30,$09,$0E
        BYTE $00,$00,$00,$00,$00,$3C,$FE,$FC,$00,$00,$00,$00,$00,$00,$C0,$E0
        BYTE $00,$00,$00,$00,$18,$24,$42,$42,$00,$00,$00,$00,$00,$01,$02,$04
        BYTE $00,$00,$00,$00,$00,$E0,$10,$09,$00,$00,$00,$00,$18,$24,$42,$83
        BYTE $00,$00,$00,$00,$00,$00,$00,$80,$00,$00,$00,$00,$00,$00,$03,$04
        BYTE $00,$00,$00,$00,$00,$00,$C0,$20,$1F,$1F,$0E,$00,$00,$00,$00,$00
        BYTE $C1,$81,$00,$06,$0F,$3F,$7F,$7F,$FC,$F8,$E0,$00,$00,$C3,$FF,$FF
        BYTE $00,$00,$1F,$3F,$FF,$FF,$FF,$FF,$00,$00,$FF,$FF,$FF,$FF,$FF,$FF
        BYTE $38,$30,$A1,$81,$C3,$E7,$FF,$FF,$07,$07,$F8,$FC,$FE,$FF,$FF,$FF
        BYTE $E1,$81,$06,$0F,$1F,$FF,$FF,$FF,$78,$70,$20,$81,$C3,$E7,$FF,$FF
        BYTE $00,$00,$7F,$FF,$FF,$FF,$FF,$FF,$04,$0B,$E7,$EF,$EF,$EF,$E6,$F0
        BYTE $D0,$38,$18,$18,$18,$18,$38,$F0,$7F,$7F,$7F,$7F,$7F,$7F,$BF,$9F
        BYTE $FF,$FF,$80,$80,$80,$80,$80,$8E,$FF,$FF,$00,$00,$00,$00,$00,$3D
        BYTE $FF,$FF,$00,$00,$00,$00,$00,$14,$FF,$FF,$00,$00,$00,$00,$00,$5F
        BYTE $FF,$FF,$00,$00,$00,$00,$00,$39,$FF,$FF,$00,$00,$00,$00,$00,$10
        BYTE $FF,$FF,$00,$00,$00,$00,$00,$00,$FF,$FF,$00,$00,$00,$00,$00,$7D
        BYTE $FF,$FF,$00,$00,$00,$00,$00,$E7,$FF,$FF,$00,$00,$00,$00,$00,$8E
        BYTE $FF,$FF,$01,$01,$01,$01,$01,$79,$F8,$FC,$FE,$FE,$FE,$FE,$FE,$FE
        BYTE $E0,$C0,$00,$00,$00,$00,$00,$00,$04,$1C,$24,$23,$1F,$07,$07,$08
        BYTE $9F,$07,$03,$03,$07,$1F,$1F,$CF,$91,$81,$82,$84,$80,$84,$80,$80
        BYTE $41,$40,$38,$04,$04,$78,$00,$00,$16,$A5,$44,$44,$44,$44,$00,$00
        BYTE $44,$44,$C4,$44,$44,$44,$00,$00,$45,$44,$7C,$44,$45,$45,$00,$00
        BYTE $10,$A0,$40,$A0,$10,$10,$00,$00,$41,$41,$79,$41,$41,$7D,$00,$00
        BYTE $14,$14,$E7,$45,$24,$14,$00,$00,$51,$51,$91,$11,$91,$4E,$00,$00
        BYTE $45,$45,$79,$51,$49,$45,$01,$01,$FE,$FE,$FE,$FE,$F8,$F7,$EF,$DF
        BYTE $00,$00,$00,$00,$00,$C0,$E0,$C0,$0F,$0F,$00,$03,$07,$07,$07,$00
        BYTE $C7,$07,$0F,$9F,$CF,$8F,$0F,$0F,$80,$80,$80,$9E,$91,$91,$9E,$94
        BYTE $00,$00,$00,$7C,$41,$41,$79,$41,$00,$00,$00,$E7,$14,$14,$F4,$14
        BYTE $00,$00,$00,$91,$51,$4A,$44,$44,$01,$01,$01,$01,$01,$01,$01,$01
        BYTE $DF,$E0,$F0,$F8,$FE,$FE,$FE,$FE,$7C,$F8,$F0,$E0,$00,$00,$00,$00
        BYTE $07,$03,$01,$02,$04,$04,$04,$04,$1F,$3F,$7F,$BF,$9F,$9F,$9F,$1F
        BYTE $92,$91,$80,$80,$80,$80,$80,$80,$41,$7D,$00,$00,$00,$00,$00,$00
        BYTE $14,$17,$00,$00,$00,$00,$00,$00,$44,$84,$00,$00,$00,$00,$00,$00
        BYTE $30,$30,$00,$00,$00,$00,$00,$00,$FE,$FE,$FE,$FE,$FE,$FE,$FC,$FB
        BYTE $04,$04,$03,$01,$00,$00,$00,$00,$1F,$1F,$3F,$7F,$7F,$7F,$7F,$7F
        BYTE $80,$80,$80,$80,$80,$80,$80,$80,$F7,$F7,$F7,$F0,$F8,$FC,$FE,$FC
        BYTE $30,$30,$30,$70,$E0,$C0,$00,$C0,$7F,$7F,$7F,$7F,$7F,$7F,$7F,$7F
        BYTE $F3,$EF,$DF,$DF,$DF,$CE,$E0,$F0,$30,$18,$3C,$3C,$7C,$FC,$F8,$F0
        BYTE $FC,$FE,$FE,$FE,$FE,$FE,$FE,$FE,$C0,$00,$00,$00,$00,$00,$00,$00
        BYTE $80,$80,$80,$80,$80,$80,$FF,$FF,$00,$00,$00,$00,$00,$00,$FF,$FF
        BYTE $01,$01,$01,$01,$01,$01,$FF,$FF,$FE,$FE,$FC,$FB,$F7,$F7,$F7,$F0
        BYTE $00,$00,$C0,$20,$30,$30,$30,$70,$7F,$7F,$7F,$7F,$7F,$7E,$00,$00
        BYTE $FF,$FF,$CF,$B7,$7B,$F1,$F0,$E0,$FF,$FF,$FF,$FF,$FF,$FF,$00,$00
        BYTE $FF,$FF,$FF,$F8,$F7,$EF,$1F,$1F,$FF,$FF,$FF,$1F,$CF,$E7,$C0,$80
        BYTE $FF,$FF,$FC,$F3,$EF,$DF,$1F,$1F,$FF,$FF,$3F,$CF,$E7,$C3,$C0,$80
        BYTE $FF,$FF,$FF,$FC,$FB,$F7,$07,$06,$FF,$FF,$FF,$FF,$7F,$3F,$00,$00
        BYTE $F8,$FC,$FE,$FE,$FE,$FE,$00,$00,$01,$00,$00,$00,$00,$00,$00,$00
        BYTE $0E,$9C,$78,$30,$00,$00,$00,$00,$10,$0F,$07,$00,$00,$00,$00,$00
        BYTE $F8,$F0,$E0,$00,$00,$00,$00,$00,$20,$10,$0F,$03,$00,$00,$00,$00
        BYTE $FC,$F8,$F0,$C0,$00,$00,$00,$00,$08,$07,$03,$00,$00,$00,$00,$00
        BYTE $C0,$80,$00,$00,$00,$00,$00,$00
boss4_map:
        BYTE $82,$83,$84,$85,$20,$20,$20,$20,$86,$87,$88,$89,$8A,$8B,$8C
        BYTE $8D,$8E,$8F,$90,$91,$91,$91,$91,$92,$93,$94,$95,$96,$97,$98
        BYTE $87,$99,$9A,$9B,$9C,$9D,$9E,$9F,$A0,$A1,$A2,$A3,$A4,$A5,$A6
        BYTE $A7,$A8,$A9,$AA,$AB,$AC,$AD,$AE,$20,$AF,$B0,$B1,$B2,$B3,$B4
        BYTE $B5,$B6,$B7,$B8,$B9,$BA,$20,$20,$20,$20,$20,$20,$BB,$BC,$BD
        BYTE $BE,$BF,$C0,$C1,$C2,$C3,$C4,$20,$20,$20,$20,$20,$BB,$C5,$8C
        BYTE $C6,$C7,$C8,$20,$20,$20,$20,$20,$20,$20,$20,$20,$BB,$C9,$CA
        BYTE $20,$CB,$C8,$20,$20,$20,$20,$20,$20,$20,$20,$20,$BB,$CC,$CD
        BYTE $20,$CB,$C8,$20,$20,$20,$20,$20,$20,$20,$20,$20,$BB,$CE,$CF
        BYTE $20,$CB,$D0,$D1,$D1,$D1,$D1,$D1,$D1,$D1,$D1,$D1,$D2,$D3,$D4
        BYTE $20,$D5,$D6,$D7,$D8,$D9,$DA,$DB,$D7,$DC,$DD,$D7,$D7,$DE,$A6
        BYTE $20,$DF,$E0,$20,$E1,$E2,$E3,$E4,$20,$E5,$E6,$20,$20,$20,$20
boss4_cram:
        BYTE $01,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $07,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$00
        BYTE $00,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$00
        BYTE $00,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$00,$0E,$0E,$0E,$0E,$0E,$07
        BYTE $07,$0E,$0E,$0E,$0E,$0E,$00,$00,$00,$00,$00,$00,$0E,$0E,$09
        BYTE $00,$0E,$0E,$0E,$0E,$0E,$0E,$00,$00,$00,$00,$00,$0E,$0E,$00
        BYTE $00,$0E,$0E,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0E,$0E,$00
        BYTE $00,$0E,$0E,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0E,$0E,$09
        BYTE $00,$0E,$0E,$00,$00,$00,$00,$00,$00,$00,$00,$00,$0E,$0E,$00
        BYTE $00,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$00
        BYTE $00,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$00
        BYTE $00,$00,$00,$00,$00,$09,$00,$09,$00,$00,$00,$00,$00,$00,$00
boss4_solid_lo:
        BYTE $05,$04,$05,$06,$04,$05,$05,$04,$07,$06,$06,$00,$00,$00,$02,$02
        BYTE $00,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$05,$00,$00,$00,$03,$03,$03,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$06
        BYTE $00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00
boss4_solid_hi:
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$02,$07,$07,$07,$07
        BYTE $07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$01,$07
        BYTE $07,$07,$07,$07,$01,$07,$07,$07,$05,$05,$05,$05,$05,$05,$05,$05
        BYTE $07,$07,$07,$06,$07,$07,$07,$07,$07,$07,$07,$03,$07,$07,$07,$01
        BYTE $01,$01,$01,$07,$03,$07,$07,$07,$07,$07,$07,$07,$07,$00,$07,$07
        BYTE $07,$07,$07,$05,$07,$05,$07,$07,$07,$07,$07,$05,$05,$00,$03,$02
        BYTE $02,$03,$03,$02,$01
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
boss_nchars: BYTE 87,79,62,85,101
boss_cols:   BYTE 14,14,14,14,15
boss_rows:   BYTE 10,10,10,10,12
boss_d022:   BYTE 10,11,11,1,0
boss_d023:   BYTE 14,13,12,14,0
boss_core_x: BYTE 18,20,12,18,18   ; pixels from its top left
boss_core_y: BYTE 31,31,31,31,45
boss_core_w: BYTE 16,16,16,16,8
boss_core_h: BYTE 16,16,16,16,10
boss_gun0_x: BYTE 48,38,94,48,12
boss_gun0_y: BYTE 18,15,12,18,21
boss_gun1_x: BYTE 48,38,94,48,12
boss_gun1_y: BYTE 60,63,66,60,75
boss_limbs:  BYTE 1,2,0,1,0
boss_limb0_x: BYTE 66,60,0,66,0
boss_limb0_y: BYTE 63,8,0,63,0
boss_limb0_a: BYTE 81,158,0,81,0
boss_limb1_x: BYTE 0,60,0,0,0
boss_limb1_y: BYTE 0,70,0,0,0
boss_limb1_a: BYTE 0,98,0,0,0
; ---- the stages: terrain runs (floor | kind*64, ceiling, columns), in half-rows of 4 pixels
stage0_runs:   ; 186 runs, 379 columns, the arena from column 330
        BYTE $02,$00,$24,$04,$01,$01,$05,$01,$01,$07,$02,$01,$08,$02,$01,$08,$01,$01,$08,$00,$01,$0A,$00,$01
        BYTE $0C,$00,$03,$0B,$00,$01,$09,$00,$02,$0B,$00,$01,$0B,$01,$01,$0C,$02,$01,$0D,$02,$01,$0E,$02,$02
        BYTE $0C,$05,$01,$0A,$07,$01,$07,$09,$01,$05,$09,$01,$05,$08,$01,$05,$09,$01,$05,$0A,$01,$07,$0B,$01
        BYTE $08,$0B,$01,$0A,$0A,$01,$0A,$09,$01,$0A,$08,$01,$0A,$06,$01,$09,$06,$01,$08,$06,$01,$06,$07,$01
        BYTE $05,$07,$01,$06,$08,$02,$07,$07,$01,$08,$07,$01,$07,$07,$01,$05,$07,$01,$04,$08,$05,$04,$07,$01
        BYTE $04,$05,$01,$04,$02,$01,$04,$01,$01,$04,$00,$03,$05,$00,$01,$08,$00,$01,$09,$00,$02,$0A,$00,$01
        BYTE $0A,$01,$01,$0D,$01,$01,$0F,$02,$03,$0B,$02,$01,$08,$01,$01,$06,$00,$01,$05,$00,$03,$04,$00,$03
        BYTE $03,$00,$04,$06,$00,$03,$04,$00,$01,$03,$00,$02,$02,$00,$04,$07,$00,$03,$06,$00,$01,$07,$00,$01
        BYTE $09,$00,$01,$09,$01,$02,$08,$02,$01,$05,$02,$01,$06,$01,$01,$08,$00,$01,$09,$00,$01,$0A,$00,$01
        BYTE $0B,$00,$01,$0C,$00,$02,$0D,$00,$05,$0E,$00,$03,$0D,$00,$01,$0C,$00,$01,$0B,$01,$01,$09,$01,$01
        BYTE $08,$02,$01,$09,$02,$03,$05,$02,$01,$05,$01,$02,$05,$00,$08,$05,$01,$01,$05,$02,$04,$04,$01,$02
        BYTE $04,$00,$05,$04,$01,$02,$04,$02,$05,$05,$02,$01,$07,$02,$01,$08,$02,$02,$09,$02,$02,$0A,$02,$01
        BYTE $0A,$01,$01,$0A,$02,$01,$0A,$04,$01,$0A,$06,$01,$0A,$07,$01,$0A,$08,$02,$08,$08,$01,$07,$07,$01
        BYTE $06,$07,$01,$05,$06,$02,$05,$07,$01,$05,$08,$04,$06,$05,$01,$07,$03,$01,$08,$01,$01,$0A,$00,$02
        BYTE $09,$00,$01,$08,$00,$01,$09,$01,$02,$0A,$02,$01,$0D,$02,$02,$0C,$02,$01,$0C,$01,$01,$0D,$00,$02
        BYTE $0C,$00,$01,$0B,$01,$01,$0B,$02,$01,$0A,$05,$01,$08,$07,$01,$08,$08,$01,$08,$09,$01,$08,$08,$01
        BYTE $09,$06,$01,$0A,$05,$01,$0B,$05,$01,$0D,$05,$01,$0E,$05,$02,$0E,$04,$02,$0D,$04,$01,$0B,$04,$01
        BYTE $09,$05,$01,$08,$05,$01,$05,$05,$01,$04,$05,$01,$04,$06,$01,$03,$06,$03,$04,$05,$03,$04,$04,$03
        BYTE $04,$05,$04,$04,$04,$01,$04,$03,$01,$04,$02,$04,$02,$02,$02,$4C,$02,$01,$02,$02,$04,$82,$0E,$02
        BYTE $02,$02,$06,$82,$0A,$02,$02,$02,$04,$03,$02,$01,$07,$02,$01,$07,$01,$01,$07,$02,$01,$06,$02,$01
        BYTE $04,$02,$02,$05,$02,$01,$07,$02,$01,$08,$02,$01,$0A,$02,$01,$0B,$02,$02,$0C,$01,$02,$0C,$00,$01
        BYTE $0D,$00,$01,$0E,$00,$01,$0D,$00,$01,$0B,$01,$01,$0B,$02,$03,$0C,$02,$03,$06,$02,$01,$08,$02,$01
        BYTE $09,$02,$02,$08,$02,$01,$05,$01,$01,$06,$00,$01,$0B,$00,$02,$0B,$01,$01,$0A,$01,$01,$08,$02,$03
        BYTE $07,$02,$01,$02,$02,$31
        BYTE $FF
stage0_props:   ; column (2 bytes), which, floor
        WORD 79
        BYTE 0,4
        WORD 175
        BYTE 2,4
        WORD 253
        BYTE 1,4
        WORD $FFFF
stage0_waves:   ; scroll position (2 bytes), kind, y, count, first spot
        WORD 300
        BYTE 4,62,1,0
        WORD 472
        BYTE 4,44,2,1
        WORD 520
        BYTE 7,100,1,0
        WORD 634
        BYTE 4,34,2,3
        WORD 813
        BYTE 1,61,4,0
        WORD 993
        BYTE 4,81,2,5
        WORD 1201
        BYTE 0,34,7,0
        WORD 1223
        BYTE 7,70,1,0
        WORD 1362
        BYTE 1,64,4,0
        WORD 1555
        BYTE 1,65,2,0
        WORD 1650
        BYTE 6,84,1,0
        WORD 1757
        BYTE 0,72,5,0
        WORD 1941
        BYTE 7,85,1,0
        WORD 1962
        BYTE 2,83,3,0
        WORD 2155
        BYTE 2,104,3,0
        WORD 2323
        BYTE 4,32,2,7
        WORD $FFFF
stage0_spots:   ; turret and robot places: world x (2 bytes), height
        WORD 736
        BYTE 36
        WORD 828
        BYTE 20
        WORD 856
        BYTE 16
        WORD 966
        BYTE 8
        WORD 994
        BYTE 28
        WORD 1325
        BYTE 20
        WORD 1353
        BYTE 20
        WORD 2655
        BYTE 8
        WORD 2683
        BYTE 8
stage1_runs:   ; 129 runs, 398 columns, the arena from column 349
        BYTE $02,$00,$24,$02,$01,$01,$02,$02,$06,$82,$10,$01,$02,$02,$04,$82,$0C,$02,$02,$02,$0D,$82,$10,$01
        BYTE $02,$02,$04,$03,$02,$02,$06,$01,$01,$07,$00,$03,$05,$00,$01,$04,$00,$04,$03,$00,$05,$04,$00,$06
        BYTE $04,$02,$01,$04,$04,$01,$04,$06,$01,$04,$08,$07,$05,$09,$01,$05,$0B,$01,$06,$0B,$01,$05,$0B,$05
        BYTE $05,$0A,$03,$06,$09,$01,$08,$08,$01,$09,$07,$01,$52,$06,$01,$52,$05,$01,$0A,$06,$01,$09,$06,$01
        BYTE $08,$06,$01,$07,$07,$01,$05,$08,$02,$05,$09,$01,$07,$09,$01,$08,$09,$01,$08,$08,$02,$08,$07,$02
        BYTE $07,$07,$01,$06,$08,$01,$05,$08,$03,$06,$07,$01,$07,$07,$02,$08,$08,$04,$09,$09,$01,$09,$08,$01
        BYTE $08,$06,$01,$07,$04,$01,$05,$02,$01,$04,$01,$01,$03,$01,$01,$03,$00,$02,$05,$00,$01,$06,$00,$02
        BYTE $05,$00,$01,$03,$00,$02,$04,$00,$02,$09,$00,$01,$0A,$01,$02,$09,$01,$01,$08,$01,$01,$06,$01,$01
        BYTE $06,$00,$01,$07,$00,$01,$08,$00,$06,$08,$01,$01,$05,$02,$01,$04,$02,$01,$02,$02,$16,$4C,$02,$02
        BYTE $02,$02,$09,$82,$08,$02,$02,$02,$06,$82,$10,$02,$02,$02,$11,$4E,$02,$02,$02,$02,$09,$03,$02,$01
        BYTE $04,$02,$01,$05,$01,$01,$06,$00,$01,$07,$00,$01,$08,$00,$01,$09,$01,$01,$0B,$01,$01,$0B,$02,$03
        BYTE $0C,$01,$01,$0C,$00,$02,$0F,$00,$01,$10,$00,$01,$10,$01,$02,$0F,$01,$01,$0B,$01,$01,$0B,$00,$01
        BYTE $08,$00,$01,$07,$00,$01,$05,$00,$01,$04,$00,$01,$03,$00,$02,$04,$00,$05,$04,$01,$02,$04,$02,$02
        BYTE $04,$01,$02,$04,$00,$03,$05,$00,$01,$03,$00,$01,$06,$00,$01,$07,$00,$03,$05,$00,$02,$07,$00,$01
        BYTE $08,$00,$03,$07,$00,$01,$03,$00,$05,$04,$00,$02,$05,$00,$02,$04,$00,$02,$05,$00,$03,$02,$00,$01
        BYTE $02,$01,$02,$02,$02,$03,$82,$0C,$02,$02,$0D,$01,$02,$02,$07,$82,$0C,$02,$02,$02,$09,$82,$0A,$02
        BYTE $02,$02,$37
        BYTE $FF
stage1_props:   ; column (2 bytes), which, floor
        WORD 85
        BYTE 1,4
        WORD 180
        BYTE 0,2
        WORD 274
        BYTE 2,4
        WORD $FFFF
stage1_waves:   ; scroll position (2 bytes), kind, y, count, first spot
        WORD 300
        BYTE 4,125,2,0
        WORD 452
        BYTE 4,58,3,2
        WORD 520
        BYTE 7,97,1,0
        WORD 604
        BYTE 1,46,3,0
        WORD 750
        BYTE 1,89,3,0
        WORD 891
        BYTE 3,119,4,0
        WORD 1072
        BYTE 8,64,2,0
        WORD 1095
        BYTE 7,120,1,0
        WORD 1223
        BYTE 1,44,3,0
        WORD 1416
        BYTE 0,109,6,0
        WORD 1620
        BYTE 6,84,1,0
        WORD 1623
        BYTE 0,53,5,0
        WORD 1787
        BYTE 8,34,2,0
        WORD 1794
        BYTE 7,55,1,0
        WORD 1968
        BYTE 8,97,2,0
        WORD 2143
        BYTE 0,36,6,0
        WORD 2331
        BYTE 1,87,4,0
        WORD 2464
        BYTE 7,58,1,0
        WORD 2502
        BYTE 5,81,1,5
        WORD $FFFF
stage1_spots:   ; turret and robot places: world x (2 bytes), height
        WORD 632
        BYTE 12
        WORD 660
        BYTE 12
        WORD 808
        BYTE 20
        WORD 836
        BYTE 20
        WORD 864
        BYTE 20
        WORD 2862
        BYTE 8
stage2_runs:   ; 190 runs, 416 columns, the arena from column 368
        BYTE $02,$00,$24,$06,$00,$01,$09,$00,$01,$0D,$00,$01,$0E,$01,$02,$0D,$02,$03,$0D,$01,$01,$0C,$01,$01
        BYTE $0C,$00,$02,$0D,$00,$01,$0E,$00,$01,$0D,$00,$01,$08,$00,$01,$07,$00,$01,$0A,$00,$01,$0B,$00,$02
        BYTE $0B,$01,$01,$09,$01,$01,$09,$02,$01,$08,$02,$01,$06,$02,$01,$04,$02,$01,$4E,$02,$02,$02,$02,$0E
        BYTE $82,$0A,$02,$02,$02,$16,$82,$0E,$03,$02,$02,$04,$04,$02,$01,$07,$02,$01,$0A,$01,$01,$0C,$00,$01
        BYTE $0D,$00,$01,$0E,$00,$04,$0D,$00,$01,$0C,$00,$01,$0B,$01,$01,$0A,$01,$01,$09,$02,$01,$08,$02,$02
        BYTE $0A,$01,$01,$0C,$00,$03,$0B,$00,$01,$08,$00,$01,$08,$02,$01,$08,$06,$01,$08,$0A,$01,$08,$0C,$03
        BYTE $08,$0B,$02,$08,$0A,$01,$08,$09,$01,$09,$09,$01,$0A,$08,$01,$0B,$08,$01,$0C,$07,$01,$0D,$05,$02
        BYTE $0D,$03,$02,$0C,$03,$01,$0B,$04,$01,$08,$05,$01,$07,$05,$01,$05,$06,$01,$05,$07,$01,$04,$07,$01
        BYTE $05,$07,$01,$06,$07,$01,$08,$06,$01,$09,$05,$01,$0B,$05,$01,$0B,$04,$01,$0C,$04,$02,$0B,$04,$03
        BYTE $0A,$04,$01,$09,$04,$02,$08,$05,$01,$09,$05,$01,$0A,$07,$01,$0B,$08,$01,$0C,$08,$01,$0D,$08,$01
        BYTE $0E,$08,$04,$0D,$08,$01,$09,$08,$01,$05,$08,$01,$06,$08,$09,$06,$07,$01,$06,$06,$01,$06,$05,$01
        BYTE $06,$04,$02,$06,$05,$01,$06,$08,$01,$07,$0A,$01,$09,$0B,$01,$09,$0D,$01,$09,$0E,$04,$08,$0D,$02
        BYTE $08,$0C,$01,$08,$0B,$01,$08,$0A,$01,$07,$08,$01,$06,$08,$01,$05,$08,$03,$06,$08,$02,$07,$08,$01
        BYTE $08,$07,$02,$08,$08,$01,$07,$08,$01,$87,$11,$01,$06,$11,$01,$06,$0B,$01,$07,$0B,$01,$08,$0B,$01
        BYTE $08,$0A,$01,$08,$08,$01,$06,$05,$01,$05,$02,$01,$06,$00,$01,$05,$00,$01,$03,$00,$01,$02,$00,$03
        BYTE $03,$00,$01,$04,$00,$02,$05,$00,$08,$04,$00,$03,$05,$00,$02,$05,$02,$01,$05,$05,$01,$05,$07,$01
        BYTE $06,$08,$01,$07,$07,$02,$08,$07,$02,$09,$07,$03,$08,$07,$02,$06,$06,$01,$05,$06,$04,$06,$06,$01
        BYTE $07,$07,$02,$08,$08,$04,$06,$07,$01,$05,$05,$01,$03,$02,$01,$82,$10,$02,$02,$02,$06,$06,$02,$0C
        BYTE $0D,$02,$01,$0E,$01,$01,$0E,$00,$01,$0C,$00,$01,$0B,$00,$02,$0C,$00,$01,$0D,$00,$03,$0C,$01,$01
        BYTE $08,$02,$02,$07,$02,$01,$09,$02,$01,$0B,$01,$01,$0B,$00,$02,$0A,$00,$01,$08,$02,$01,$08,$03,$01
        BYTE $06,$05,$01,$05,$06,$01,$05,$07,$01,$05,$08,$01,$06,$08,$01,$06,$07,$01,$07,$07,$01,$07,$06,$01
        BYTE $07,$05,$01,$06,$05,$01,$06,$07,$01,$06,$08,$02,$05,$08,$02,$05,$09,$01,$4E,$09,$01,$0E,$09,$01
        BYTE $06,$09,$01,$07,$08,$01,$08,$07,$01,$0A,$07,$01,$0B,$07,$01,$0B,$08,$02,$08,$06,$01,$05,$05,$01
        BYTE $03,$02,$01,$02,$02,$01,$82,$0C,$02,$02,$02,$06,$50,$02,$01,$02,$02,$37
        BYTE $FF
stage2_props:   ; column (2 bytes), which, floor
        WORD 90
        BYTE 2,2
        WORD 184
        BYTE 1,6
        WORD 291
        BYTE 0,6
        WORD $FFFF
stage2_waves:   ; scroll position (2 bytes), kind, y, count, first spot
        WORD 300
        BYTE 4,45,2,0
        WORD 468
        BYTE 4,46,2,2
        WORD 520
        BYTE 7,87,1,0
        WORD 606
        BYTE 1,29,4,0
        WORD 795
        BYTE 0,119,7,0
        WORD 952
        BYTE 4,113,4,4
        WORD 1137
        BYTE 0,111,6,0
        WORD 1177
        BYTE 7,77,1,0
        WORD 1296
        BYTE 3,88,3,0
        WORD 1462
        BYTE 2,72,3,0
        WORD 1580
        BYTE 6,80,1,0
        WORD 1646
        BYTE 3,116,3,0
        WORD 1816
        BYTE 1,70,2,0
        WORD 1867
        BYTE 7,61,1,0
        WORD 2005
        BYTE 2,113,4,0
        WORD 2156
        BYTE 5,57,2,8
        WORD 2329
        BYTE 0,108,7,0
        WORD 2522
        BYTE 3,34,3,0
        WORD 2585
        BYTE 7,53,1,0
        WORD 2708
        BYTE 1,38,2,0
        WORD $FFFF
stage2_spots:   ; turret and robot places: world x (2 bytes), height
        WORD 640
        BYTE 8
        WORD 668
        BYTE 8
        WORD 840
        BYTE 8
        WORD 908
        BYTE 52
        WORD 1292
        BYTE 44
        WORD 1320
        BYTE 44
        WORD 1348
        BYTE 36
        WORD 1376
        BYTE 40
        WORD 2504
        BYTE 8
        WORD 2524
        BYTE 8
stage3_runs:   ; 203 runs, 435 columns, the arena from column 386
        BYTE $02,$00,$24,$03,$02,$01,$04,$05,$01,$04,$07,$01,$05,$08,$04,$86,$12,$02,$06,$08,$01,$07,$07,$01
        BYTE $07,$08,$02,$07,$09,$01,$08,$09,$03,$4E,$08,$02,$0A,$08,$04,$0A,$09,$03,$0A,$0A,$01,$08,$08,$01
        BYTE $08,$05,$01,$07,$02,$01,$08,$01,$01,$08,$00,$01,$09,$00,$01,$09,$01,$02,$09,$02,$02,$08,$02,$01
        BYTE $0A,$02,$01,$0C,$02,$02,$0C,$01,$01,$0B,$01,$01,$08,$00,$01,$09,$00,$01,$0A,$00,$01,$0B,$00,$06
        BYTE $09,$00,$01,$08,$00,$01,$08,$02,$01,$08,$04,$01,$0A,$05,$02,$52,$06,$01,$51,$07,$01,$08,$08,$01
        BYTE $05,$08,$01,$06,$08,$02,$06,$07,$04,$06,$08,$06,$07,$09,$01,$09,$0A,$01,$0A,$0A,$01,$09,$0A,$02
        BYTE $88,$0E,$02,$08,$0A,$01,$09,$0A,$01,$0A,$09,$01,$0B,$08,$04,$0C,$09,$01,$0C,$0A,$02,$0C,$0B,$01
        BYTE $0D,$0B,$05,$0C,$0B,$02,$0B,$09,$01,$08,$05,$01,$05,$02,$01,$06,$00,$02,$05,$00,$01,$04,$00,$05
        BYTE $03,$00,$06,$04,$00,$04,$03,$01,$01,$03,$02,$01,$02,$02,$04,$82,$0A,$02,$02,$02,$05,$50,$02,$02
        BYTE $02,$02,$07,$4C,$02,$02,$02,$02,$06,$05,$02,$01,$88,$0E,$01,$8A,$0E,$01,$0B,$05,$01,$09,$05,$01
        BYTE $08,$06,$01,$06,$08,$01,$05,$09,$01,$05,$0A,$01,$07,$0B,$01,$08,$0B,$01,$09,$0B,$01,$0B,$0B,$01
        BYTE $0B,$0C,$02,$09,$0B,$01,$06,$0A,$01,$06,$08,$09,$06,$07,$01,$06,$05,$01,$06,$02,$01,$06,$01,$01
        BYTE $06,$00,$02,$06,$01,$01,$08,$01,$01,$08,$02,$02,$06,$01,$01,$05,$01,$01,$04,$00,$02,$05,$00,$01
        BYTE $06,$00,$01,$08,$00,$01,$0A,$00,$01,$0B,$00,$01,$0C,$00,$01,$0D,$00,$04,$0D,$01,$01,$0E,$02,$03
        BYTE $0C,$02,$01,$0D,$02,$01,$0E,$02,$01,$0D,$02,$01,$08,$02,$01,$07,$01,$01,$05,$01,$01,$05,$00,$01
        BYTE $06,$00,$01,$05,$00,$01,$04,$00,$01,$03,$00,$04,$05,$00,$02,$04,$00,$03,$05,$00,$03,$03,$00,$03
        BYTE $05,$00,$01,$06,$00,$02,$05,$00,$01,$03,$00,$01,$04,$00,$01,$04,$01,$01,$05,$01,$02,$04,$00,$02
        BYTE $03,$00,$04,$05,$00,$02,$04,$00,$01,$03,$00,$03,$04,$00,$01,$05,$00,$01,$06,$00,$01,$08,$00,$01
        BYTE $0A,$00,$01,$0D,$00,$01,$0E,$00,$02,$0D,$00,$01,$02,$00,$05,$04,$00,$0C,$03,$00,$02,$04,$00,$01
        BYTE $05,$00,$01,$06,$00,$01,$08,$00,$02,$0B,$01,$01,$0D,$01,$01,$0D,$02,$02,$0D,$01,$01,$0B,$01,$01
        BYTE $0B,$00,$04,$0C,$00,$02,$0D,$00,$01,$0E,$01,$01,$0F,$01,$01,$0E,$02,$01,$0B,$02,$01,$0B,$01,$01
        BYTE $0A,$00,$01,$09,$00,$02,$08,$01,$01,$09,$01,$01,$09,$02,$01,$0B,$02,$01,$0C,$02,$02,$0B,$02,$02
        BYTE $0C,$03,$01,$0C,$05,$01,$0D,$05,$01,$0E,$06,$01,$0E,$08,$01,$0E,$09,$01,$0E,$0A,$01,$0D,$0B,$01
        BYTE $0C,$0B,$02,$0C,$0C,$02,$0B,$0C,$01,$0A,$0B,$02,$09,$0B,$03,$0A,$0A,$02,$0A,$09,$01,$0B,$09,$02
        BYTE $0B,$08,$02,$0A,$07,$01,$0A,$06,$01,$09,$05,$03,$08,$05,$01,$08,$07,$01,$08,$08,$01,$07,$09,$01
        BYTE $07,$08,$02,$06,$07,$01,$02,$02,$31
        BYTE $FF
stage3_props:   ; column (2 bytes), which, floor
        WORD 99
        BYTE 0,6
        WORD 204
        BYTE 1,6
        WORD 302
        BYTE 2,4
        WORD $FFFF
stage3_waves:   ; scroll position (2 bytes), kind, y, count, first spot
        WORD 300
        BYTE 1,104,2,0
        WORD 415
        BYTE 4,71,0,0
        WORD 520
        BYTE 7,56,1,0
        WORD 536
        BYTE 3,86,2,0
        WORD 709
        BYTE 3,96,2,0
        WORD 844
        BYTE 0,108,6,0
        WORD 978
        BYTE 5,113,1,0
        WORD 1107
        BYTE 5,103,3,1
        WORD 1138
        BYTE 7,28,1,0
        WORD 1246
        BYTE 1,118,3,0
        WORD 1411
        BYTE 8,89,2,0
        WORD 1583
        BYTE 0,27,6,0
        WORD 1734
        BYTE 3,100,3,0
        WORD 1846
        BYTE 7,25,1,0
        WORD 1857
        BYTE 1,65,4,0
        WORD 1910
        BYTE 6,78,1,0
        WORD 1978
        BYTE 3,113,2,0
        WORD 2095
        BYTE 4,61,1,4
        WORD 2229
        BYTE 5,24,1,5
        WORD 2397
        BYTE 0,89,6,0
        WORD 2410
        BYTE 7,88,1,0
        WORD 2571
        BYTE 4,83,3,6
        WORD 2744
        BYTE 4,97,2,9
        WORD $FFFF
stage3_spots:   ; turret and robot places: world x (2 bytes), height
        WORD 1338
        BYTE 8
        WORD 1467
        BYTE 8
        WORD 1522
        BYTE 20
        WORD 1574
        BYTE 44
        WORD 2515
        BYTE 12
        WORD 2584
        BYTE 8
        WORD 2903
        BYTE 40
        WORD 2931
        BYTE 36
        WORD 2959
        BYTE 40
        WORD 3076
        BYTE 28
        WORD 3104
        BYTE 8
stage4_runs:   ; 223 runs, 454 columns, the arena from column 405
        BYTE $02,$00,$24,$02,$01,$01,$02,$02,$09,$82,$0C,$02,$02,$02,$08,$82,$0A,$02,$02,$0B,$01,$02,$02,$06
        BYTE $06,$02,$01,$09,$02,$01,$0C,$02,$01,$0F,$02,$01,$10,$01,$02,$0F,$00,$01,$0C,$00,$01,$0B,$00,$01
        BYTE $0B,$01,$01,$0A,$01,$01,$09,$02,$02,$0C,$02,$01,$0D,$02,$02,$0C,$02,$01,$0A,$01,$01,$0B,$01,$01
        BYTE $0B,$00,$01,$0C,$00,$01,$0D,$00,$02,$0C,$00,$01,$08,$00,$01,$07,$00,$01,$06,$00,$01,$05,$00,$02
        BYTE $04,$00,$01,$04,$01,$01,$04,$02,$04,$04,$01,$02,$04,$00,$05,$03,$00,$01,$06,$00,$01,$07,$00,$01
        BYTE $06,$00,$01,$05,$01,$01,$04,$02,$01,$03,$02,$01,$4C,$02,$02,$02,$02,$13,$82,$0C,$02,$02,$02,$04
        BYTE $04,$02,$01,$05,$03,$01,$07,$05,$01,$08,$06,$01,$07,$08,$01,$07,$09,$01,$07,$0B,$01,$08,$0B,$02
        BYTE $0A,$0A,$01,$0B,$08,$01,$0C,$07,$01,$0D,$05,$01,$0E,$05,$01,$0E,$04,$01,$0E,$05,$01,$0D,$05,$01
        BYTE $0D,$06,$01,$0C,$08,$01,$0B,$08,$05,$0C,$07,$02,$0A,$08,$01,$08,$0A,$01,$05,$0B,$02,$85,$12,$01
        BYTE $86,$12,$01,$08,$10,$01,$0A,$08,$01,$0B,$07,$01,$0B,$06,$01,$0B,$05,$02,$0B,$06,$01,$0B,$08,$01
        BYTE $0B,$0A,$01,$0B,$0B,$01,$0A,$0B,$01,$09,$0B,$01,$08,$0B,$03,$08,$0A,$01,$09,$08,$01,$0A,$08,$01
        BYTE $50,$07,$02,$0B,$08,$01,$0A,$08,$01,$08,$08,$01,$06,$08,$01,$05,$06,$01,$84,$0E,$01,$83,$0E,$01
        BYTE $82,$0E,$01,$02,$02,$03,$4A,$02,$02,$02,$02,$01,$04,$02,$0C,$05,$02,$01,$08,$02,$01,$0B,$02,$01
        BYTE $0C,$01,$01,$0B,$01,$01,$0A,$00,$02,$0B,$00,$01,$0B,$02,$01,$0A,$04,$01,$0A,$07,$01,$09,$0A,$01
        BYTE $08,$0A,$01,$08,$0B,$02,$07,$0B,$01,$06,$09,$01,$05,$08,$01,$06,$06,$01,$07,$05,$01,$08,$06,$01
        BYTE $0A,$07,$02,$0B,$08,$09,$0A,$08,$03,$09,$08,$02,$09,$09,$01,$08,$0A,$01,$08,$0B,$02,$89,$0E,$01
        BYTE $09,$08,$01,$0A,$07,$01,$0A,$06,$02,$0A,$07,$01,$0A,$08,$01,$4E,$08,$02,$0F,$08,$01,$09,$08,$01
        BYTE $09,$09,$01,$08,$09,$01,$08,$08,$04,$07,$08,$01,$06,$07,$01,$05,$07,$01,$05,$06,$04,$05,$05,$01
        BYTE $05,$06,$02,$07,$07,$01,$08,$07,$01,$09,$07,$01,$0A,$08,$01,$0B,$08,$02,$0A,$08,$01,$08,$07,$01
        BYTE $08,$05,$01,$07,$02,$01,$08,$00,$01,$0A,$00,$01,$0B,$00,$01,$0D,$00,$01,$0E,$00,$02,$0E,$01,$01
        BYTE $0D,$01,$01,$0C,$02,$01,$0B,$02,$01,$0A,$01,$01,$09,$01,$01,$08,$00,$02,$06,$00,$01,$05,$00,$01
        BYTE $04,$00,$0B,$04,$01,$02,$04,$02,$03,$06,$01,$01,$07,$00,$02,$06,$00,$01,$03,$00,$01,$04,$00,$01
        BYTE $05,$00,$01,$07,$00,$01,$08,$02,$01,$0B,$03,$01,$0B,$05,$01,$0C,$05,$01,$0D,$05,$03,$0D,$06,$01
        BYTE $0D,$07,$01,$0E,$08,$01,$0E,$09,$01,$0E,$0A,$01,$0D,$0B,$01,$0C,$0B,$04,$0C,$0A,$01,$0B,$08,$01
        BYTE $0B,$07,$01,$0B,$06,$04,$0B,$05,$05,$0A,$06,$01,$09,$07,$01,$07,$07,$01,$05,$08,$01,$04,$08,$01
        BYTE $03,$06,$01,$03,$04,$01,$04,$02,$01,$05,$02,$01,$06,$01,$01,$08,$01,$01,$08,$00,$01,$09,$00,$02
        BYTE $0A,$00,$03,$0B,$00,$02,$0C,$00,$01,$0D,$00,$02,$0B,$01,$02,$0B,$02,$04,$0B,$03,$01,$09,$05,$01
        BYTE $08,$07,$01,$07,$08,$01,$08,$07,$03,$08,$08,$01,$08,$09,$02,$07,$08,$01,$02,$02,$31
        BYTE $FF
stage4_props:   ; column (2 bytes), which, floor
        WORD 96
        BYTE 2,4
        WORD 208
        BYTE 0,4
        WORD 314
        BYTE 1,4
        WORD $FFFF
stage4_waves:   ; scroll position (2 bytes), kind, y, count, first spot
        WORD 300
        BYTE 3,82,2,0
        WORD 448
        BYTE 4,63,1,0
        WORD 520
        BYTE 7,113,1,0
        WORD 582
        BYTE 0,114,5,0
        WORD 721
        BYTE 1,127,4,0
        WORD 842
        BYTE 1,93,3,0
        WORD 947
        BYTE 2,55,2,0
        WORD 1105
        BYTE 0,83,6,0
        WORD 1129
        BYTE 7,64,1,0
        WORD 1207
        BYTE 4,46,2,1
        WORD 1331
        BYTE 5,71,2,3
        WORD 1487
        BYTE 1,108,3,0
        WORD 1604
        BYTE 0,65,6,0
        WORD 1660
        BYTE 6,80,1,0
        WORD 1749
        BYTE 0,72,5,0
        WORD 1793
        BYTE 7,98,1,0
        WORD 1917
        BYTE 2,85,3,0
        WORD 2030
        BYTE 1,99,3,0
        WORD 2163
        BYTE 1,56,4,0
        WORD 2288
        BYTE 3,123,2,0
        WORD 2417
        BYTE 4,44,3,5
        WORD 2511
        BYTE 7,65,1,0
        WORD 2565
        BYTE 4,63,2,8
        WORD 2728
        BYTE 1,42,2,0
        WORD 2889
        BYTE 1,64,2,0
        WORD $FFFF
stage4_spots:   ; turret and robot places: world x (2 bytes), height
        WORD 876
        BYTE 28
        WORD 1579
        BYTE 20
        WORD 1615
        BYTE 8
        WORD 1691
        BYTE 8
        WORD 1727
        BYTE 8
        WORD 2749
        BYTE 52
        WORD 2777
        BYTE 56
        WORD 2805
        BYTE 48
        WORD 2897
        BYTE 44
        WORD 2925
        BYTE 44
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
; ---- each stage's colours: sky, rock dark, rock mid, rock light, flesh, armour, eye
look_sky: BYTE 0,0,0,0,6
look_dark: BYTE 11,6,9,11,0
look_mid: BYTE 15,4,8,12,14
look_light: BYTE 1,1,7,3,1
look_flesh: BYTE 2,5,14,8,8
look_armour: BYTE 14,12,12,14,12
look_eye: BYTE 7,2,2,2,2
code2_end:
; ---- the music: turbo-sid's player with the ZacWalk tunes and effects
        ORG $A000
; The ZacWalk soundtrack and sound effects: turbo-sid's player and data, built for $A000
; with zero page $FB-$FE (python tools/mid2sid.py zacwalk --org $A000). Do not edit.
        BYTE $4C,$0C,$A0,$4C,$C8,$A0,$4C,$89,$A0,$4C,$9F,$A0,$D8,$A8,$A2,$81,$A9,$00,$9D,$7F,$C3,$CA,$D0,$FA
        BYTE $A2,$18,$9D,$00,$D4,$CA,$10,$FA,$A9,$0F,$8D,$F1,$C3,$8D,$F9,$C3,$A9,$FF,$8D,$FB,$C3,$B9,$09,$AD
        BYTE $8D,$F7,$C3,$B9,$0F,$AD,$8D,$F8,$C3,$B9,$15,$AD,$8D,$FA,$C3,$8C,$F6,$C3,$98,$0A,$6D,$F6,$C3,$A8
        BYTE $B9,$E5,$AC,$8D,$D4,$C3,$B9,$F7,$AC,$8D,$D5,$C3,$B9,$E6,$AC,$8D,$DB,$C3,$B9,$F8,$AC,$8D,$DC,$C3
        BYTE $B9,$E7,$AC,$8D,$E2,$C3,$B9,$F9,$AC,$8D,$E3,$C3,$A2,$00,$20,$78,$A0,$A2,$07,$20,$78,$A0,$A2,$0E
        BYTE $A9,$FE,$9D,$AA,$C3,$20,$96,$A4,$20,$00,$A4,$A9,$01,$9D,$80,$C3,$60,$C9,$0D,$B0,$11,$A8,$AE,$FB
        BYTE $C3,$30,$08,$B9,$35,$AD,$DD,$35,$AD,$90,$03,$8C,$FB,$C3,$60,$A9,$00,$8D,$F9,$C3,$A9,$0F,$8D,$F1
        BYTE $C3,$A2,$00,$20,$B5,$A0,$A2,$07,$20,$B5,$A0,$A2,$0E,$A9,$FE,$9D,$AA,$C3,$BD,$D6,$C3,$D0,$08,$BD
        BYTE $9B,$C3,$29,$FE,$9D,$04,$D4,$60,$D8,$AD,$F9,$C3,$F0,$0F,$A2,$00,$20,$76,$A1,$A2,$07,$20,$76,$A1
        BYTE $A2,$0E,$20,$76,$A1,$AD,$FC,$C3,$D0,$05,$AD,$FB,$C3,$30,$03,$20,$EA,$A4,$AC,$E9,$C3,$F0,$71,$AD
        BYTE $EA,$C3,$D0,$56,$B9,$01,$AB,$C9,$FF,$D0,$0B,$B9,$91,$AB,$8D,$E9,$C3,$A8,$D0,$F0,$F0,$5A,$C9,$80
        BYTE $90,$17,$29,$70,$8D,$EF,$C3,$AD,$F0,$C3,$29,$0F,$19,$91,$AB,$8D,$F0,$C3,$C8,$8C,$E9,$C3,$4C,$F4
        BYTE $A0,$C9,$00,$D0,$12,$B9,$91,$AB,$8D,$ED,$C3,$A9,$00,$8D,$EE,$C3,$C8,$8C,$E9,$C3,$4C,$60,$A1,$8D
        BYTE $EA,$C3,$B9,$91,$AB,$8D,$EB,$C3,$B9,$21,$AC,$8D,$EC,$C3,$C8,$8C,$E9,$C3,$18,$AD,$EE,$C3,$6D,$EB
        BYTE $C3,$8D,$EE,$C3,$AD,$ED,$C3,$6D,$EC,$C3,$8D,$ED,$C3,$CE,$EA,$C3,$AD,$ED,$C3,$8D,$16,$D4,$AD,$F0
        BYTE $C3,$8D,$17,$D4,$AD,$EF,$C3,$0D,$F1,$C3,$8D,$18,$D4,$60,$DE,$80,$C3,$BD,$80,$C3,$C9,$02,$D0,$39
        BYTE $20,$00,$A4,$BD,$86,$C3,$C9,$60,$B0,$37,$BC,$95,$C3,$B9,$A2,$A9,$30,$11,$29,$40,$D0,$2B,$98,$DD
        BYTE $98,$C3,$D0,$07,$A9,$FE,$9D,$AA,$C3,$D0,$1E,$A9,$FE,$9D,$AA,$C3,$BD,$D6,$C3,$D0,$14,$A9,$0F,$9D
        BYTE $05,$D4,$A9,$00,$9D,$06,$D4,$F0,$08,$BD,$80,$C3,$D0,$03,$20,$71,$A3,$BC,$9A,$C3,$F0,$39,$B9,$ED
        BYTE $A9,$C9,$FF,$D0,$0B,$B9,$2A,$AA,$9D,$9A,$C3,$A8,$D0,$F0,$F0,$27,$9D,$9B,$C3,$B9,$2A,$AA,$30,$0D
        BYTE $C9,$40,$90,$02,$09,$80,$18,$7D,$97,$C3,$4C,$EF,$A1,$29,$7F,$9D,$99,$C3,$C8,$98,$9D,$9A,$C3,$BD
        BYTE $B0,$C3,$D0,$03,$20,$3A,$A3,$BC,$99,$C3,$B9,$F2,$A5,$8D,$F2,$C3,$B9,$53,$A6,$8D,$F3,$C3,$BC,$98
        BYTE $C3,$B9,$0C,$A9,$F0,$23,$10,$12,$18,$6D,$F2,$C3,$8D,$F2,$C3,$AD,$F3,$C3,$69,$FF,$8D,$F3,$C3,$4C
        BYTE $39,$A2,$18,$6D,$F2,$C3,$8D,$F2,$C3,$AD,$F3,$C3,$69,$00,$8D,$F3,$C3,$B9,$76,$A8,$F0,$64,$BD,$B0
        BYTE $C3,$F0,$0B,$DE,$B0,$C3,$D0,$5A,$20,$3A,$A3,$4C,$A2,$A2,$BD,$C0,$C3,$D0,$16,$18,$BD,$C1,$C3,$7D
        BYTE $C3,$C3,$9D,$C1,$C3,$BD,$C2,$C3,$7D,$C4,$C3,$9D,$C2,$C3,$4C,$7C,$A2,$38,$BD,$C1,$C3,$FD,$C3,$C3
        BYTE $9D,$C1,$C3,$BD,$C2,$C3,$FD,$C4,$C3,$9D,$C2,$C3,$DE,$BF,$C3,$D0,$0E,$B9,$76,$A8,$9D,$BF,$C3,$BD
        BYTE $C0,$C3,$49,$01,$9D,$C0,$C3,$18,$AD,$F2,$C3,$7D,$C1,$C3,$8D,$F2,$C3,$AD,$F3,$C3,$7D,$C2,$C3,$8D
        BYTE $F3,$C3,$BC,$AB,$C3,$F0,$78,$BD,$AC,$C3,$D0,$37,$B9,$67,$AA,$C9,$FF,$D0,$0B,$B9,$B4,$AA,$9D,$AB
        BYTE $C3,$A8,$D0,$F0,$F0,$61,$C9,$80,$90,$13,$29,$0F,$9D,$AF,$C3,$B9,$B4,$AA,$9D,$AE,$C3,$C8,$98,$9D
        BYTE $AB,$C3,$4C,$0B,$A3,$9D,$AC,$C3,$B9,$B4,$AA,$9D,$AD,$C3,$C8,$98,$9D,$AB,$C3,$BD,$AD,$C3,$30,$0F
        BYTE $18,$7D,$AE,$C3,$9D,$AE,$C3,$BD,$AF,$C3,$69,$00,$4C,$03,$A3,$18,$7D,$AE,$C3,$9D,$AE,$C3,$BD,$AF
        BYTE $C3,$69,$FF,$29,$0F,$9D,$AF,$C3,$DE,$AC,$C3,$BD,$D6,$C3,$D0,$29,$BD,$AE,$C3,$9D,$02,$D4,$BD,$AF
        BYTE $C3,$9D,$03,$D4,$4C,$24,$A3,$BD,$D6,$C3,$D0,$15,$AD,$F2,$C3,$9D,$00,$D4,$AD,$F3,$C3,$9D,$01,$D4
        BYTE $BD,$9B,$C3,$3D,$AA,$C3,$9D,$04,$D4,$60,$BC,$98,$C3,$B9,$76,$A8,$F0,$2E,$B9,$C1,$A8,$8D,$F6,$C3
        BYTE $BC,$99,$C3,$B9,$F3,$A5,$38,$F9,$F2,$A5,$8D,$F4,$C3,$B9,$54,$A6,$F9,$53,$A6,$AC,$F6,$C3,$F0,$07
        BYTE $4A,$6E,$F4,$C3,$88,$D0,$F9,$9D,$C4,$C3,$AD,$F4,$C3,$9D,$C3,$C3,$60,$BD,$96,$C3,$9D,$80,$C3,$BD
        BYTE $86,$C3,$C9,$60,$F0,$7C,$B0,$79,$9D,$97,$C3,$9D,$99,$C3,$BC,$95,$C3,$98,$9D,$98,$C3,$BD,$D6,$C3
        BYTE $D0,$0C,$B9,$B4,$A6,$9D,$05,$D4,$B9,$FF,$A6,$9D,$06,$D4,$B9,$4A,$A7,$9D,$9A,$C3,$B9,$95,$A7,$F0
        BYTE $08,$9D,$AB,$C3,$A9,$00,$9D,$AC,$C3,$B9,$E0,$A7,$F0,$08,$8D,$E9,$C3,$A9,$00,$8D,$EA,$C3,$BD,$D6
        BYTE $C3,$D0,$17,$AD,$F0,$C3,$3D,$E3,$A5,$8D,$F0,$C3,$B9,$57,$A9,$F0,$09,$AD,$F0,$C3,$1D,$D4,$A5,$8D
        BYTE $F0,$C3,$B9,$2B,$A8,$9D,$B0,$C3,$B9,$76,$A8,$4A,$69,$00,$9D,$BF,$C3,$A9,$00,$9D,$C0,$C3,$9D,$C1
        BYTE $C3,$9D,$C2,$C3,$A9,$FF,$9D,$AA,$C3,$60,$A9,$FE,$9D,$AA,$C3,$60,$BD,$82,$C3,$85,$FB,$BD,$83,$C3
        BYTE $85,$FC,$A0,$00,$B1,$FB,$30,$26,$C8,$C9,$62,$90,$52,$D0,$09,$B1,$FB,$C8,$8D,$F1,$C3,$4C,$0C,$A4
        BYTE $C9,$63,$D0,$0E,$B1,$FB,$C8,$8D,$E9,$C3,$A9,$00,$8D,$EA,$C3,$4C,$0C,$A4,$C8,$4C,$0C,$A4,$C8,$C9
        BYTE $C0,$90,$10,$C9,$FF,$F0,$22,$29,$3F,$18,$6D,$F7,$C3,$9D,$85,$C3,$4C,$0C,$A4,$29,$3F,$18,$6D,$F8
        BYTE $C3,$8C,$F6,$C3,$A8,$B9,$B1,$AC,$9D,$84,$C3,$AC,$F6,$C3,$4C,$0C,$A4,$20,$96,$A4,$4C,$00,$A4,$C9
        BYTE $60,$B0,$04,$18,$7D,$C5,$C3,$9D,$86,$C3,$BD,$85,$C3,$9D,$95,$C3,$BD,$84,$C3,$9D,$96,$C3,$B1,$FB
        BYTE $C9,$FF,$F0,$0F,$98,$18,$65,$FB,$9D,$82,$C3,$A5,$FC,$69,$00,$9D,$83,$C3,$60,$4C,$96,$A4,$BD,$D4
        BYTE $C3,$85,$FD,$BD,$D5,$C3,$85,$FE,$BC,$81,$C3,$B1,$FD,$C8,$C9,$FD,$90,$2C,$F0,$13,$C9,$FE,$D0,$09
        BYTE $B1,$FD,$9D,$C5,$C3,$C8,$4C,$A3,$A4,$B1,$FD,$A8,$4C,$A3,$A4,$B1,$FD,$C8,$48,$98,$9D,$81,$C3,$68
        BYTE $A8,$B9,$7A,$B1,$9D,$82,$C3,$B9,$95,$B1,$9D,$83,$C3,$60,$48,$98,$9D,$81,$C3,$68,$A8,$B9,$80,$AF
        BYTE $9D,$82,$C3,$B9,$7D,$B0,$9D,$83,$C3,$60,$AE,$FA,$C3,$AC,$FB,$C3,$30,$48,$A9,$FF,$8D,$FB,$C3,$AD
        BYTE $FC,$C3,$F0,$08,$B9,$35,$AD,$CD,$FD,$C3,$90,$36,$B9,$35,$AD,$8D,$FD,$C3,$B9,$1B,$AD,$8D,$FF,$C3
        BYTE $B9,$28,$AD,$8D,$00,$C4,$A9,$01,$8D,$FC,$C3,$8D,$FE,$C3,$A9,$FF,$9D,$D6,$C3,$AD,$F0,$C3,$3D,$E3
        BYTE $A5,$8D,$F0,$C3,$A9,$0F,$9D,$05,$D4,$A9,$00,$9D,$06,$D4,$9D,$04,$D4,$60,$AD,$FC,$C3,$F0,$72,$CE
        BYTE $FE,$C3,$D0,$6D,$AD,$FF,$C3,$85,$FB,$AD,$00,$C4,$85,$FC,$A0,$00,$AD,$FC,$C3,$30,$24,$A9,$FF,$8D
        BYTE $FC,$C3,$B1,$FB,$9D,$05,$D4,$C8,$B1,$FB,$9D,$06,$D4,$C8,$B1,$FB,$0A,$0A,$0A,$0A,$9D,$02,$D4,$B1
        BYTE $FB,$4A,$4A,$4A,$4A,$9D,$03,$D4,$C8,$B1,$FB,$F0,$35,$8D,$F6,$C3,$C8,$B1,$FB,$8C,$F4,$C3,$A8,$B9
        BYTE $F2,$A5,$9D,$00,$D4,$B9,$53,$A6,$9D,$01,$D4,$AC,$F4,$C3,$C8,$B1,$FB,$8D,$FE,$C3,$AD,$F6,$C3,$9D
        BYTE $04,$D4,$C8,$98,$18,$65,$FB,$8D,$FF,$C3,$A5,$FC,$69,$00,$8D,$00,$C4,$60,$A9,$00,$8D,$FC,$C3,$9D
        BYTE $D6,$C3,$9D,$06,$D4,$A9,$0F,$9D,$05,$D4,$A9,$FE,$9D,$AA,$C3,$BD,$AE,$C3,$9D,$02,$D4,$BD,$AF,$C3
        BYTE $9D,$03,$D4,$60,$01,$00,$00,$00,$00,$00,$00,$02,$00,$00,$00,$00,$00,$00,$04,$FE,$00,$00,$00,$00
        BYTE $00,$00,$FD,$00,$00,$00,$00,$00,$00,$FB,$16,$27,$39,$4B,$5F,$74,$8A,$A1,$BA,$D4,$F0,$0E,$2D,$4E
        BYTE $71,$96,$BE,$E7,$14,$42,$74,$A9,$E0,$1B,$5A,$9C,$E2,$2D,$7B,$CF,$27,$85,$E8,$51,$C1,$37,$B4,$38
        BYTE $C4,$59,$F7,$9D,$4E,$0A,$D0,$A2,$81,$6D,$67,$70,$89,$B2,$ED,$3B,$9C,$13,$A0,$45,$02,$DA,$CE,$E0
        BYTE $11,$64,$DA,$76,$39,$26,$40,$89,$04,$B4,$9C,$C0,$23,$C8,$B4,$EB,$72,$4C,$80,$12,$08,$68,$39,$80
        BYTE $45,$90,$68,$D6,$E3,$99,$00,$24,$10,$FF,$FF,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$02,$02
        BYTE $02,$02,$02,$02,$02,$03,$03,$03,$03,$03,$04,$04,$04,$04,$05,$05,$05,$06,$06,$06,$07,$07,$08,$08
        BYTE $09,$09,$0A,$0A,$0B,$0C,$0D,$0D,$0E,$0F,$10,$11,$12,$13,$14,$15,$17,$18,$1A,$1B,$1D,$1F,$20,$22
        BYTE $24,$27,$29,$2B,$2E,$31,$34,$37,$3A,$3E,$41,$45,$49,$4E,$52,$57,$5C,$62,$68,$6E,$75,$7C,$83,$8B
        BYTE $93,$9C,$A5,$AF,$B9,$C4,$D0,$DD,$EA,$F8,$FF,$FF,$0A,$0A,$0A,$00,$00,$00,$00,$55,$9A,$06,$22,$22
        BYTE $0A,$0A,$0A,$00,$00,$00,$00,$05,$9A,$33,$08,$0A,$22,$0A,$0A,$0A,$05,$0A,$0A,$00,$00,$00,$00,$09
        BYTE $09,$9A,$0A,$22,$0A,$0A,$0A,$05,$0A,$0A,$00,$00,$00,$00,$88,$33,$06,$22,$07,$07,$07,$00,$00,$00
        BYTE $00,$55,$06,$9A,$22,$07,$07,$07,$07,$07,$07,$07,$06,$8A,$22,$F5,$F5,$F5,$64,$B7,$F8,$F0,$C5,$79
        BYTE $46,$82,$92,$F5,$F5,$F5,$64,$B7,$F8,$F0,$68,$79,$63,$68,$98,$92,$F5,$F5,$E8,$6A,$E8,$98,$64,$B7
        BYTE $F8,$F0,$09,$09,$79,$0A,$92,$F5,$F5,$E8,$6A,$E8,$98,$64,$B7,$F8,$F0,$B8,$63,$45,$82,$A5,$A5,$A5
        BYTE $64,$B7,$F8,$F0,$B5,$46,$79,$82,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$65,$68,$82,$01,$05,$07,$0C,$0F,$0F
        BYTE $16,$05,$1D,$1D,$1D,$1D,$01,$05,$07,$0C,$0F,$0F,$16,$1F,$1D,$22,$1F,$1F,$1D,$01,$05,$24,$28,$1D
        BYTE $24,$0C,$0F,$0F,$16,$1D,$22,$1D,$1D,$1D,$01,$05,$24,$28,$1D,$24,$0C,$0F,$0F,$16,$05,$22,$1D,$2F
        BYTE $24,$1D,$32,$0C,$0F,$0F,$16,$05,$1D,$1D,$1D,$24,$1D,$32,$24,$1D,$37,$32,$3A,$1D,$1D,$01,$06,$09
        BYTE $00,$0E,$0E,$00,$00,$10,$14,$17,$17,$01,$06,$09,$00,$0E,$0E,$00,$1B,$10,$00,$1B,$1B,$17,$01,$06
        BYTE $1F,$0E,$24,$1F,$00,$0E,$0E,$00,$27,$00,$10,$27,$17,$01,$06,$1F,$0E,$24,$1F,$00,$0E,$0E,$00,$00
        BYTE $00,$2A,$17,$2D,$32,$35,$00,$0E,$0E,$00,$00,$3A,$10,$17,$3D,$42,$45,$3D,$42,$42,$45,$4A,$10,$17
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$32
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$85,$85,$85,$85
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$18,$1E,$00,$10,$10,$00,$00,$00,$00,$00,$00,$00,$18,$1E
        BYTE $10,$18,$18,$10,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$1E,$00,$1E,$1E,$10,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$14,$10,$00,$0A,$00,$00,$00,$00,$00,$00,$00,$18,$00,$1E,$0C,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$1E,$08,$00,$00,$00,$00,$00,$00,$00,$06,$08,$00,$06,$06,$00,$00,$00,$00,$00,$00
        BYTE $00,$07,$08,$06,$07,$07,$06,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$06,$00,$08,$06,$06,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$07,$06,$00,$05,$00,$00,$00,$00,$00,$00,$00,$06,$00,$08,$04,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$08,$03,$00,$00,$00,$00,$00,$00,$00,$05,$05,$00,$04,$04,$00,$00,$00
        BYTE $00,$00,$00,$00,$04,$05,$04,$04,$04,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$05,$00,$05,$05
        BYTE $04,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$05,$04,$00,$04,$00,$00,$00,$00,$00,$00,$00,$05,$00
        BYTE $05,$02,$00,$00,$00,$00,$00,$00,$00,$00,$05,$03,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$18,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$01,$01,$00,$00,$00,$00,$01,$01
        BYTE $01,$01,$01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$00,$00
        BYTE $00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01
        BYTE $00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$80,$80,$80,$80,$80,$80
        BYTE $80,$00,$00,$80,$00,$00,$80,$80,$80,$80,$80,$80,$80,$80,$00,$00,$80,$80,$00,$80,$80,$80,$80,$80
        BYTE $80,$80,$80,$80,$80,$80,$80,$00,$80,$00,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$80,$00,$80,$00
        BYTE $80,$80,$80,$80,$80,$80,$80,$00,$80,$00,$00,$80,$80,$80,$80,$80,$80,$80,$80,$00,$00,$00,$81,$41
        BYTE $21,$FF,$21,$FF,$81,$41,$81,$21,$FF,$81,$80,$FF,$81,$41,$41,$81,$81,$80,$FF,$81,$81,$80,$81,$81
        BYTE $80,$FF,$41,$FF,$81,$41,$FF,$11,$FF,$81,$41,$41,$FF,$81,$41,$81,$81,$81,$80,$FF,$41,$41,$FF,$81
        BYTE $41,$81,$41,$FF,$81,$41,$FF,$81,$41,$FF,$00,$CC,$9F,$00,$00,$00,$00,$D8,$A1,$CE,$00,$00,$CC,$CA
        BYTE $00,$D8,$AD,$A8,$CC,$CA,$CA,$00,$D8,$D4,$D4,$D8,$D4,$D4,$00,$00,$00,$D0,$00,$00,$00,$00,$CC,$9F
        BYTE $00,$00,$D6,$A3,$D0,$CC,$CA,$C8,$00,$0C,$00,$00,$D8,$A1,$CE,$00,$00,$D4,$00,$00,$D6,$00,$00,$00
        BYTE $88,$01,$83,$08,$FF,$83,$08,$FF,$88,$02,$83,$08,$FF,$88,$FF,$85,$64,$64,$FF,$83,$1E,$FF,$86,$60
        BYTE $60,$FF,$84,$3C,$3C,$FF,$88,$01,$88,$08,$FF,$88,$08,$FF,$81,$10,$FF,$83,$1E,$FF,$88,$01,$83,$08
        BYTE $FF,$83,$08,$FF,$88,$02,$83,$08,$FF,$84,$1E,$FF,$88,$01,$82,$08,$FF,$82,$08,$FF,$88,$02,$82,$08
        BYTE $FF,$83,$28,$FF,$00,$00,$00,$00,$7F,$00,$00,$7F,$00,$00,$00,$00,$7F,$00,$00,$00,$00,$05,$FB,$11
        BYTE $00,$10,$00,$00,$04,$FC,$18,$00,$08,$F8,$1C,$00,$00,$00,$00,$00,$00,$00,$00,$80,$30,$00,$80,$10
        BYTE $00,$00,$00,$00,$60,$00,$00,$60,$00,$00,$00,$00,$60,$00,$00,$10,$00,$00,$00,$80,$7F,$00,$80,$7F
        BYTE $00,$00,$00,$80,$7F,$00,$00,$10,$00,$00,$90,$00,$78,$78,$60,$70,$FF,$90,$00,$78,$68,$78,$68,$FF
        BYTE $90,$00,$78,$68,$78,$68,$FF,$90,$00,$78,$78,$78,$58,$FF,$90,$00,$78,$78,$60,$70,$FF,$90,$00,$78
        BYTE $68,$78,$68,$FF,$90,$00,$78,$78,$78,$58,$FF,$90,$00,$06,$32,$FF,$90,$00,$78,$78,$78,$78,$FF,$90
        BYTE $00,$78,$78,$78,$78,$FF,$90,$00,$78,$78,$78,$78,$FF,$90,$00,$78,$78,$78,$18,$78,$08,$FF,$90,$00
        BYTE $78,$78,$10,$78,$78,$10,$FF,$90,$00,$78,$78,$78,$78,$20,$FF,$90,$00,$78,$78,$30,$60,$FF,$90,$00
        BYTE $78,$48,$78,$48,$FF,$90,$00,$60,$60,$FF,$90,$00,$78,$78,$78,$18,$FF,$90,$00,$78,$30,$FF,$90,$00
        BYTE $03,$10,$FF,$90,$00,$78,$78,$0C,$FF,$00,$E0,$02,$0E,$0E,$0E,$4E,$00,$C0,$18,$1B,$1B,$E5,$E5,$0A
        BYTE $C0,$10,$19,$19,$E7,$E7,$11,$D0,$2C,$ED,$ED,$ED,$ED,$00,$E0,$02,$08,$08,$08,$5B,$00,$C0,$10,$17
        BYTE $17,$E9,$E9,$26,$D0,$28,$EF,$EF,$EF,$EF,$00,$B0,$30,$00,$A6,$00,$E0,$02,$0B,$0B,$0B,$40,$00,$B0
        BYTE $12,$13,$13,$ED,$ED,$40,$E0,$2A,$ED,$ED,$ED,$ED,$00,$E0,$02,$0B,$0B,$0B,$0B,$3C,$3C,$00,$B0,$12
        BYTE $14,$14,$14,$EC,$EC,$EC,$57,$D0,$26,$F1,$F1,$F1,$F1,$F1,$00,$E0,$02,$10,$10,$10,$5B,$00,$C0,$14
        BYTE $20,$20,$E0,$E0,$6F,$C0,$12,$40,$C0,$76,$D0,$2C,$E9,$E9,$E9,$E9,$00,$D0,$08,$49,$49,$00,$D0,$32
        BYTE $00,$66,$00,$E0,$30,$DB,$DB,$DB,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FF,$FF,$00
        BYTE $00,$00,$00,$00,$FF,$FF,$00,$00,$00,$FF,$FF,$FF,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$FF,$FF,$00,$00,$00,$FF,$FF,$FF,$FF,$00,$00,$00,$FE,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$FF,$FF,$00,$00,$00,$FF,$FF,$FF,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$FF,$FF,$FF,$00,$00,$00,$FF,$FF,$FF,$FF,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$FF,$FF,$00,$00,$00,$00,$FF,$00,$00,$00,$FF,$FF,$FF,$FF,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $FC,$FF,$00,$00,$00,$FF,$FF,$FF,$00,$07,$0E,$15,$1C,$2A,$38,$54,$70,$07,$0E,$15,$1C,$23,$2A,$38
        BYTE $54,$70,$07,$08,$0F,$16,$17,$1E,$2D,$3C,$78,$08,$10,$18,$20,$28,$30,$40,$60,$80,$06,$0C,$12,$18
        BYTE $24,$30,$48,$60,$05,$06,$0A,$0B,$15,$20,$2A,$3F,$54,$B0,$F2,$1E,$54,$98,$C0,$E8,$14,$3C,$64,$90
        BYTE $B8,$EE,$38,$6C,$A8,$D5,$11,$B1,$B1,$B2,$B2,$B2,$B2,$B2,$B3,$B3,$B3,$B3,$B3,$B3,$B4,$B4,$B4,$B4
        BYTE $B5,$00,$0C,$19,$28,$36,$41,$00,$08,$11,$1A,$23,$2B,$07,$07,$07,$07,$07,$07,$42,$58,$B3,$C0,$D0
        BYTE $F5,$32,$4E,$6A,$07,$29,$3C,$73,$AD,$AD,$AD,$AD,$AD,$AD,$AE,$AE,$AE,$AF,$AF,$AF,$AF,$01,$03,$00
        BYTE $00,$02,$04,$03,$05,$05,$05,$00,$01,$05,$04,$01,$40,$41,$4E,$01,$41,$49,$01,$41,$44,$01,$41,$3F
        BYTE $01,$41,$39,$01,$40,$39,$02,$00,$09,$57,$80,$81,$57,$01,$21,$45,$01,$81,$55,$01,$21,$43,$01,$81
        BYTE $53,$01,$21,$40,$01,$81,$50,$01,$21,$3D,$01,$81,$4E,$01,$21,$3A,$01,$81,$4C,$01,$21,$37,$01,$81
        BYTE $49,$01,$21,$35,$01,$81,$47,$01,$21,$32,$01,$81,$45,$01,$21,$2F,$01,$81,$43,$01,$21,$2C,$01,$81
        BYTE $40,$01,$21,$29,$01,$81,$3E,$01,$21,$27,$01,$81,$3C,$01,$21,$24,$01,$81,$39,$01,$21,$21,$01,$20
        BYTE $21,$0C,$00,$02,$00,$80,$81,$5D,$01,$81,$57,$01,$80,$57,$02,$00,$02,$00,$80,$41,$5C,$01,$41,$5A
        BYTE $01,$41,$57,$01,$40,$57,$02,$00,$06,$02,$80,$81,$4E,$01,$81,$4B,$01,$81,$47,$01,$81,$44,$01,$81
        BYTE $40,$01,$81,$3D,$01,$81,$3A,$01,$81,$36,$01,$81,$33,$01,$81,$2F,$01,$80,$2F,$04,$00,$09,$08,$80
        BYTE $41,$1E,$01,$41,$19,$01,$81,$41,$02,$81,$3E,$02,$81,$3C,$02,$81,$39,$02,$81,$36,$02,$81,$34,$02
        BYTE $81,$31,$02,$81,$2E,$02,$81,$2C,$02,$81,$29,$02,$81,$26,$02,$81,$24,$02,$81,$21,$02,$81,$1E,$02
        BYTE $81,$1C,$02,$81,$19,$02,$80,$19,$10,$00,$08,$65,$80,$41,$3C,$02,$41,$40,$02,$41,$43,$02,$41,$48
        BYTE $02,$41,$4C,$02,$41,$4F,$02,$41,$54,$02,$40,$54,$08,$00,$08,$86,$40,$41,$48,$04,$41,$4C,$04,$41
        BYTE $4F,$04,$41,$54,$04,$41,$4F,$04,$41,$54,$04,$41,$58,$04,$40,$58,$0A,$00,$0A,$09,$80,$81,$53,$02
        BYTE $21,$3E,$02,$81,$50,$02,$21,$3C,$02,$81,$4E,$02,$21,$3A,$02,$81,$4B,$02,$21,$39,$02,$81,$48,$02
        BYTE $21,$37,$02,$81,$46,$02,$21,$35,$02,$81,$43,$02,$21,$33,$02,$81,$40,$02,$21,$31,$02,$81,$3D,$02
        BYTE $21,$2F,$02,$81,$3B,$02,$21,$2D,$02,$81,$38,$02,$21,$2B,$02,$81,$35,$02,$21,$29,$02,$81,$32,$02
        BYTE $21,$27,$02,$81,$30,$02,$21,$25,$02,$81,$2D,$02,$21,$23,$02,$81,$2A,$02,$21,$21,$02,$81,$27,$02
        BYTE $21,$1F,$02,$81,$25,$02,$21,$1D,$02,$81,$22,$02,$21,$1B,$02,$81,$1F,$02,$21,$19,$02,$81,$1C,$02
        BYTE $21,$17,$02,$81,$1A,$02,$21,$15,$02,$81,$17,$02,$21,$13,$02,$81,$14,$02,$21,$11,$02,$81,$12,$02
        BYTE $21,$0F,$02,$20,$0F,$1E,$00,$05,$C4,$80,$41,$45,$0C,$41,$40,$0C,$41,$45,$0C,$41,$40,$0C,$41,$45
        BYTE $0C,$41,$40,$0C,$41,$45,$0C,$41,$40,$0C,$41,$45,$04,$40,$45,$04,$00,$03,$00,$80,$41,$41,$01,$41
        BYTE $3E,$01,$41,$3A,$01,$41,$36,$01,$40,$36,$02,$00,$05,$01,$80,$21,$58,$01,$81,$5D,$01,$21,$52,$01
        BYTE $81,$5A,$01,$21,$4C,$01,$81,$56,$01,$21,$47,$01,$81,$53,$01,$21,$41,$01,$81,$4F,$01,$21,$3B,$01
        BYTE $81,$4C,$01,$21,$36,$01,$81,$49,$01,$21,$30,$01,$81,$45,$01,$80,$45,$02,$00,$02,$01,$80,$11,$4A
        BYTE $01,$11,$4F,$01,$10,$4F,$03,$00,$41,$5F,$7B,$97,$B3,$D2,$ED,$08,$1E,$30,$43,$4B,$4F,$53,$57,$5A
        BYTE $6C,$7F,$94,$9B,$A3,$AA,$AE,$B5,$BD,$C4,$CB,$CF,$D3,$E6,$F9,$00,$08,$0F,$13,$1A,$22,$29,$30,$38
        BYTE $3F,$47,$4F,$56,$5F,$65,$6C,$70,$76,$7D,$9B,$B7,$D3,$EF,$02,$13,$26,$3C,$4E,$56,$5A,$5E,$62,$65
        BYTE $77,$8A,$9F,$B0,$C1,$D2,$E3,$E7,$EB,$EF,$F3,$FD,$07,$13,$1C,$20,$31,$42,$53,$64,$75,$7E,$85,$8E
        BYTE $94,$9B,$A2,$AB,$B2,$B7,$BB,$C2,$C9,$DA,$07,$32,$5D,$88,$9E,$B0,$C2,$D4,$E6,$FD,$12,$23,$34,$45
        BYTE $56,$6B,$73,$77,$7B,$7F,$82,$94,$B6,$DA,$E5,$F0,$FC,$08,$15,$23,$30,$3E,$4B,$59,$5D,$61,$65,$71
        BYTE $7C,$88,$93,$9B,$A3,$AA,$B1,$B9,$C0,$C7,$D3,$DE,$EA,$08,$24,$40,$5C,$76,$8C,$A2,$B8,$CE,$E4,$FB
        BYTE $0E,$21,$34,$47,$5B,$63,$67,$6B,$6F,$72,$84,$97,$AC,$B0,$B4,$B8,$BC,$C6,$D1,$D9,$E3,$EF,$F8,$04
        BYTE $0E,$12,$16,$1A,$2D,$40,$48,$50,$57,$5F,$66,$6D,$75,$7E,$86,$8E,$97,$9E,$A7,$AE,$B3,$B7,$BC,$C2
        BYTE $E0,$FC,$18,$34,$52,$6C,$87,$A5,$AD,$B1,$B5,$B9,$BC,$CE,$E1,$F6,$FB,$00,$05,$18,$2B,$2F,$33,$3B
        BYTE $43,$4A,$4E,$56,$5D,$64,$6D,$75,$7C,$85,$8C,$93,$9A,$9E,$A5,$AB,$D1,$F4,$1F,$48,$6E,$B5,$B5,$B5
        BYTE $B5,$B5,$B5,$B5,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6,$B6
        BYTE $B6,$B6,$B6,$B6,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7,$B7
        BYTE $B7,$B7,$B7,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8
        BYTE $B8,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$B9,$BA
        BYTE $BA,$BA,$BA,$BA,$BA,$BA,$BA,$BA,$BA,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB,$BB
        BYTE $BB,$BB,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC,$BC
        BYTE $BC,$BC,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BD,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE
        BYTE $BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BE,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF
        BYTE $BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$BF,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        BYTE $C0,$C0,$C0,$C0,$C0,$C0,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1,$C1
        BYTE $C1,$C1,$C1,$C1,$C1,$C1,$C1,$C2,$C2,$C2,$77,$7E,$87,$AC,$AF,$C6,$CA,$CE,$DE,$E8,$F8,$FE,$0E,$15
        BYTE $1C,$23,$2E,$36,$3D,$44,$4B,$52,$59,$60,$65,$69,$6E,$C2,$C2,$C2,$C2,$C2,$C2,$C2,$C2,$C2,$C2,$C2
        BYTE $C2,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$00,$01,$02,$03,$04,$05,$FE,$02
        BYTE $05,$05,$FE,$FE,$05,$FE,$00,$05,$FE,$FD,$05,$06,$FE,$FD,$07,$08,$FE,$F9,$08,$08,$FE,$02,$08,$08
        BYTE $FE,$F8,$08,$09,$0A,$0B,$0C,$0D,$FE,$FB,$00,$01,$02,$03,$FE,$00,$04,$05,$FE,$02,$05,$05,$FE,$FE
        BYTE $05,$FE,$00,$05,$FE,$FD,$05,$06,$FF,$14,$0E,$0F,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$FE,$00
        BYTE $1A,$1A,$1B,$1B,$1B,$1B,$1A,$1A,$1C,$1C,$1D,$FE,$FF,$1C,$0E,$FE,$00,$0F,$10,$11,$12,$13,$14,$15
        BYTE $16,$17,$18,$19,$FF,$0C,$FE,$FB,$1D,$1D,$FE,$00,$1C,$FE,$02,$1C,$1E,$1F,$20,$21,$22,$23,$24,$25
        BYTE $FE,$02,$26,$27,$28,$26,$29,$2A,$2B,$2C,$2D,$2E,$2D,$2F,$FE,$FB,$1D,$FE,$00,$1C,$1D,$FE,$FF,$1C
        BYTE $30,$FE,$02,$1F,$20,$21,$22,$23,$24,$25,$FF,$12,$31,$32,$33,$34,$35,$36,$FE,$FC,$36,$36,$FE,$00
        BYTE $36,$36,$FE,$FE,$36,$37,$FE,$FE,$38,$39,$FE,$FC,$39,$FE,$FB,$39,$FE,$00,$39,$FE,$FE,$39,$FE,$FC
        BYTE $39,$FE,$FE,$37,$3A,$3B,$3C,$3D,$FE,$FB,$31,$32,$33,$34,$FE,$00,$35,$36,$FE,$FC,$36,$36,$FE,$00
        BYTE $36,$36,$FE,$FE,$36,$37,$FF,$12,$3E,$3F,$40,$41,$42,$42,$43,$43,$42,$42,$44,$45,$FE,$00,$46,$47
        BYTE $48,$49,$4A,$4B,$4C,$4D,$46,$46,$46,$4E,$3E,$3F,$40,$41,$42,$42,$43,$43,$42,$42,$44,$45,$FF,$0C
        BYTE $4F,$4F,$4F,$4F,$50,$50,$51,$51,$50,$50,$52,$53,$FE,$00,$54,$55,$56,$57,$58,$59,$5A,$5B,$5C,$5D
        BYTE $5E,$5F,$60,$60,$60,$60,$50,$50,$51,$51,$50,$50,$52,$53,$FF,$0C,$61,$62,$63,$64,$65,$66,$67,$67
        BYTE $68,$66,$69,$6A,$FE,$00,$6B,$6C,$6D,$6E,$6F,$6C,$6D,$70,$71,$72,$73,$74,$FE,$07,$61,$62,$63,$64
        BYTE $FE,$00,$65,$66,$67,$67,$68,$66,$69,$6A,$FF,$0C,$75,$76,$77,$78,$79,$7A,$7B,$7B,$79,$7A,$7C,$7C
        BYTE $FE,$00,$7D,$7E,$7F,$80,$81,$7E,$7F,$82,$83,$83,$84,$85,$75,$76,$77,$78,$79,$7A,$7B,$7B,$79,$7A
        BYTE $7C,$7C,$FF,$0C,$86,$87,$88,$89,$8A,$8B,$8C,$8D,$8A,$8E,$8F,$90,$FE,$00,$86,$87,$88,$89,$86,$87
        BYTE $88,$89,$91,$91,$92,$93,$93,$93,$93,$93,$8A,$8B,$8C,$8D,$8A,$8E,$8F,$90,$FF,$0C,$94,$95,$96,$97
        BYTE $98,$99,$9A,$9A,$9B,$99,$9C,$9D,$FE,$00,$9E,$9F,$A0,$A1,$A2,$9F,$A0,$A3,$A4,$A5,$A6,$A7,$FE,$07
        BYTE $94,$95,$96,$97,$FE,$00,$98,$99,$9A,$9A,$9B,$99,$9C,$9D,$FF,$0C,$A8,$A9,$AA,$AB,$AC,$AD,$AE,$AE
        BYTE $AE,$AD,$AF,$AF,$FE,$00,$B0,$B1,$B2,$B3,$B4,$B5,$B6,$B7,$B8,$B8,$B9,$BA,$A8,$A9,$AA,$AB,$AC,$AD
        BYTE $AE,$AE,$AE,$AD,$AF,$AF,$FF,$0C,$BB,$FE,$05,$BB,$BC,$FE,$04,$BC,$BD,$BE,$BF,$C0,$BD,$FE,$06,$BD
        BYTE $C1,$C2,$FE,$06,$C3,$C4,$C5,$C6,$C7,$C8,$C9,$CA,$CB,$CC,$CD,$CE,$FE,$00,$BB,$FE,$05,$BB,$BC,$FE
        BYTE $04,$BC,$BD,$BE,$BF,$C0,$BD,$FE,$06,$BD,$C1,$C2,$FF,$12,$CF,$D0,$D1,$D2,$D3,$D4,$FE,$07,$D4,$D4
        BYTE $FE,$03,$D4,$FE,$05,$D4,$FE,$02,$D4,$D5,$FE,$02,$D6,$FE,$03,$D4,$FE,$00,$D4,$FE,$02,$D4,$FE,$07
        BYTE $D4,$FE,$03,$D4,$FE,$00,$D4,$FE,$02,$D5,$D7,$D8,$D9,$DA,$FE,$FB,$CF,$D0,$D1,$D2,$FE,$00,$D3,$D4
        BYTE $FE,$07,$D4,$D4,$FE,$03,$D4,$FE,$05,$D4,$FE,$02,$D4,$D5,$FF,$14,$DB,$DC,$DD,$DE,$DF,$DF,$E0,$E0
        BYTE $E0,$E1,$E1,$E1,$FE,$00,$E2,$E3,$FE,$F9,$E2,$FE,$FF,$E3,$FE,$00,$E2,$E3,$FE,$F9,$E2,$FE,$FF,$E3
        BYTE $E4,$E4,$E4,$E5,$DB,$FE,$00,$DC,$DD,$DE,$DF,$DF,$E0,$E0,$E0,$E1,$E1,$E1,$FF,$0C,$FE,$0C,$E2,$E3
        BYTE $FE,$05,$E2,$FE,$0B,$E3,$E6,$E7,$E8,$E9,$EA,$FE,$0D,$E6,$EB,$EC,$FE,$0D,$ED,$EE,$FE,$12,$ED,$EF
        BYTE $F0,$FE,$FF,$E7,$F1,$F2,$F3,$F4,$F5,$F6,$FE,$0C,$E2,$E3,$FE,$05,$E2,$FE,$0B,$E3,$E6,$E7,$E8,$E9
        BYTE $EA,$FE,$0D,$E6,$EB,$EC,$FF,$14,$F7,$F8,$FE,$00,$F9,$FA,$FE,$01,$FA,$FE,$00,$FA,$FA,$FA,$FE,$08
        BYTE $FA,$FB,$FE,$05,$F9,$FA,$FE,$01,$FA,$FA,$FE,$0A,$FA,$FA,$FE,$07,$FA,$FE,$08,$FB,$FC,$FD,$00,$FD
        BYTE $01,$FD,$02,$FF,$02,$FD,$03,$FD,$03,$FE,$00,$FD,$04,$FD,$04,$FE,$01,$FD,$04,$FE,$00,$FD,$04,$FD
        BYTE $04,$FD,$04,$FD,$04,$FE,$FF,$FD,$04,$FE,$00,$FD,$04,$FD,$04,$FE,$01,$FD,$04,$FD,$04,$FD,$04,$FD
        BYTE $04,$FE,$02,$FD,$04,$FD,$04,$FD,$05,$FD,$05,$FD,$06,$FD,$05,$FF,$04,$FD,$03,$FD,$03,$FE,$00,$FD
        BYTE $07,$FD,$08,$FD,$09,$FD,$0A,$FD,$0B,$FD,$0C,$FD,$0D,$FD,$0E,$FD,$0F,$FD,$10,$FD,$11,$FD,$12,$FD
        BYTE $13,$FD,$14,$FD,$15,$FD,$16,$FD,$17,$FD,$18,$FD,$19,$FD,$1A,$FF,$04,$62,$0C,$63,$01,$80,$C0,$1A
        BYTE $C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$FF,$62
        BYTE $0D,$80,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A
        BYTE $1A,$1A,$FF,$62,$0E,$80,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A
        BYTE $C0,$1A,$C1,$1A,$1A,$1A,$FF,$62,$0F,$80,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$C0,$1A
        BYTE $C1,$1A,$1A,$1A,$C0,$1A,$C1,$1A,$1A,$1A,$FF,$62,$0F,$63,$08,$80,$C0,$16,$C1,$16,$22,$16,$C2,$16
        BYTE $C1,$16,$22,$16,$C0,$16,$C1,$16,$22,$C0,$16,$C2,$16,$C1,$16,$22,$16,$FF,$80,$C0,$18,$C1,$18,$24
        BYTE $18,$C2,$18,$C1,$18,$24,$18,$C0,$18,$C1,$18,$24,$C0,$18,$C2,$18,$C1,$18,$24,$18,$FF,$80,$C0,$18
        BYTE $C1,$18,$24,$18,$C2,$18,$C1,$18,$24,$18,$C0,$18,$C1,$18,$C2,$24,$C0,$18,$C2,$18,$18,$24,$18,$FF
        BYTE $62,$0D,$63,$0F,$81,$C0,$1D,$C1,$1D,$C2,$29,$C1,$1D,$C0,$1D,$C1,$1D,$C2,$29,$C1,$1D,$FF,$81,$C0
        BYTE $1D,$C1,$1D,$C2,$29,$C1,$1D,$C0,$1D,$C1,$1D,$C2,$29,$C1,$1D,$FF,$81,$C0,$1D,$C1,$1D,$C2,$29,$C1
        BYTE $1D,$C0,$1D,$C2,$1D,$80,$29,$29,$1D,$1D,$FF,$62,$0C,$63,$16,$87,$C0,$1E,$FF,$87,$C0,$1E,$FF,$87
        BYTE $C0,$27,$FF,$87,$C0,$1D,$FF,$87,$60,$FF,$80,$C3,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$80
        BYTE $18,$82,$60,$FF,$80,$C3,$18,$60,$18,$60,$18,$60,$18,$60,$18,$18,$18,$18,$18,$18,$18,$18,$FF,$80
        BYTE $C4,$18,$18,$18,$18,$18,$18,$18,$18,$C5,$18,$18,$18,$18,$C6,$18,$18,$18,$18,$FF,$83,$C7,$32,$35
        BYTE $85,$39,$FF,$84,$C7,$37,$81,$35,$85,$34,$FF,$83,$C7,$35,$34,$32,$2D,$FF,$87,$C7,$32,$FF,$83,$C7
        BYTE $32,$35,$85,$3A,$FF,$84,$C7,$39,$81,$37,$85,$34,$FF,$83,$C7,$34,$35,$37,$31,$FF,$85,$C7,$39,$83
        BYTE $34,$31,$FF,$87,$C8,$2D,$FF,$87,$C8,$2E,$FF,$80,$C9,$2E,$35,$3A,$35,$32,$35,$3A,$35,$2E,$35,$3A
        BYTE $35,$32,$35,$3A,$35,$FF,$80,$C9,$2B,$32,$37,$32,$2E,$32,$37,$32,$2B,$32,$37,$32,$2E,$32,$37,$32
        BYTE $FF,$83,$CA,$3C,$3F,$85,$43,$FF,$84,$CA,$41,$81,$3F,$85,$3E,$FF,$83,$CA,$3F,$3E,$3C,$37,$FF,$87
        BYTE $CA,$3C,$FF,$83,$CA,$3C,$3F,$85,$44,$FF,$84,$CA,$43,$81,$41,$85,$3E,$FF,$83,$CA,$3E,$3F,$41,$3B
        BYTE $FF,$85,$CA,$43,$83,$3E,$3B,$FF,$84,$CB,$37,$81,$35,$85,$33,$FF,$83,$CB,$32,$33,$85,$30,$FF,$84
        BYTE $CB,$30,$81,$33,$85,$38,$FF,$84,$CB,$35,$81,$37,$85,$38,$FF,$83,$CB,$37,$35,$85,$30,$FF,$84,$CB
        BYTE $32,$81,$33,$83,$32,$2F,$FF,$86,$CB,$2B,$83,$60,$FF,$85,$CA,$3C,$83,$3A,$38,$FF,$87,$CA,$3F,$FF
        BYTE $86,$CA,$3B,$83,$60,$FF,$83,$CA,$3F,$42,$85,$46,$FF,$62,$0C,$63,$1D,$80,$C0,$1D,$C1,$1D,$1D,$1D
        BYTE $C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$FF,$62,$0D,$80,$C0,$1D
        BYTE $C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$FF,$62
        BYTE $0E,$80,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D
        BYTE $1D,$1D,$FF,$62,$0F,$80,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D,$C0,$1D,$C1,$1D,$1D,$1D
        BYTE $C0,$1D,$C1,$1D,$1D,$1D,$FF,$62,$0F,$81,$C0,$1D,$C1,$1D,$C2,$29,$C1,$1D,$C0,$1D,$1D,$C2,$29,$C1
        BYTE $1D,$FF,$81,$C0,$1D,$C1,$1D,$C2,$29,$C1,$1D,$C0,$1D,$1D,$C2,$29,$C1,$1D,$FF,$81,$C0,$1A,$C1,$1A
        BYTE $C2,$26,$C1,$1A,$C0,$1A,$C2,$1A,$80,$26,$26,$1A,$1A,$FF,$62,$0D,$63,$24,$81,$C0,$1F,$C1,$1F,$C2
        BYTE $2B,$C1,$1F,$C0,$1F,$C1,$1F,$C2,$2B,$C1,$1F,$FF,$81,$C0,$1D,$C1,$1D,$C2,$29,$C1,$1D,$C0,$1D,$C1
        BYTE $1D,$C2,$29,$C1,$1D,$FF,$62,$0C,$63,$2B,$88,$C0,$1B,$FF,$88,$C0,$1B,$FF,$88,$C0,$18,$FF,$88,$C0
        BYTE $1A,$FF,$88,$60,$FF,$80,$C3,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$FF,$80
        BYTE $C3,$18,$60,$18,$60,$18,$60,$18,$60,$18,$18,$18,$18,$18,$18,$18,$18,$FF,$80,$C4,$18,$18,$18,$18
        BYTE $18,$18,$18,$18,$C5,$18,$18,$18,$18,$C6,$18,$18,$18,$18,$FF,$81,$C7,$35,$3C,$80,$38,$35,$60,$81
        BYTE $3F,$80,$3C,$81,$3A,$38,$37,$FF,$81,$C7,$35,$3C,$80,$38,$35,$60,$81,$3D,$80,$3C,$81,$38,$35,$33
        BYTE $FF,$81,$C7,$37,$3F,$80,$3A,$37,$60,$81,$3D,$80,$3A,$81,$37,$35,$33,$FF,$81,$C7,$37,$40,$80,$3C
        BYTE $37,$60,$81,$3D,$80,$3C,$81,$3A,$37,$34,$FF,$88,$C8,$29,$FF,$88,$C8,$27,$FF,$88,$C8,$25,$FF,$88
        BYTE $C8,$24,$FF,$82,$60,$83,$C9,$30,$35,$38,$80,$3C,$FF,$82,$61,$86,$C9,$3A,$83,$37,$80,$33,$FF,$82
        BYTE $61,$C9,$38,$60,$81,$37,$83,$35,$80,$60,$FF,$82,$60,$83,$C9,$34,$37,$84,$3C,$FF,$88,$C8,$28,$FF
        BYTE $81,$CA,$35,$3C,$80,$38,$35,$60,$81,$3F,$80,$3C,$81,$3A,$38,$37,$FF,$81,$CB,$35,$3C,$80,$38,$35
        BYTE $60,$81,$3F,$80,$3C,$81,$3A,$38,$37,$FF,$81,$CB,$35,$3C,$80,$38,$35,$60,$81,$3D,$80,$3C,$81,$38
        BYTE $35,$33,$FF,$81,$CB,$37,$3F,$80,$3A,$37,$60,$81,$3D,$80,$3A,$81,$37,$35,$33,$FF,$81,$CB,$37,$40
        BYTE $80,$3C,$37,$60,$81,$3D,$80,$3C,$81,$3A,$37,$34,$FF,$83,$CC,$30,$35,$85,$38,$81,$37,$FF,$86,$CC
        BYTE $37,$83,$3A,$37,$FF,$85,$CC,$35,$81,$33,$83,$31,$35,$FF,$87,$CC,$34,$83,$60,$FF,$83,$CC,$30,$35
        BYTE $38,$3C,$FF,$86,$CC,$3A,$83,$37,$33,$FF,$85,$CC,$38,$81,$37,$83,$35,$31,$FF,$83,$CC,$34,$37,$86
        BYTE $3C,$FF,$86,$CC,$38,$35,$FF,$88,$CC,$31,$FF,$86,$CC,$35,$83,$31,$2E,$FF,$83,$CC,$30,$34,$86,$37
        BYTE $FF,$81,$CA,$37,$40,$80,$3C,$37,$60,$81,$3D,$80,$3C,$81,$3A,$37,$34,$FF,$62,$0C,$63,$37,$81,$C0
        BYTE $18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18
        BYTE $81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$FF,$62,$0D,$81,$C0,$18,$80,$C1,$18,$81
        BYTE $18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81
        BYTE $C0,$18,$80,$C1,$18,$81,$18,$80,$18,$FF,$62,$0E,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0
        BYTE $18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18
        BYTE $81,$18,$80,$18,$FF,$62,$0F,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81
        BYTE $18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$81,$C0,$18,$80,$C1,$18,$81,$18,$80,$18,$FF
        BYTE $62,$0F,$63,$3E,$85,$C2,$20,$81,$C3,$18,$83,$60,$82,$C2,$20,$20,$81,$C3,$18,$83,$60,$FF,$85,$C2
        BYTE $22,$81,$C3,$18,$83,$60,$82,$C2,$22,$22,$81,$C3,$18,$83,$60,$FF,$85,$C2,$18,$81,$C3,$18,$83,$60
        BYTE $82,$C2,$18,$18,$81,$C3,$18,$83,$60,$FF,$85,$C2,$20,$81,$C3,$18,$83,$60,$82,$C2,$20,$20,$81,$C3
        BYTE $18,$83,$60,$FF,$85,$C2,$1F,$81,$C3,$18,$83,$60,$82,$C2,$1F,$1F,$81,$C3,$18,$83,$60,$FF,$85,$C2
        BYTE $1F,$81,$C3,$18,$83,$60,$82,$C2,$1F,$C4,$1F,$81,$C3,$18,$80,$18,$81,$18,$80,$18,$FF,$62,$0D,$63
        BYTE $3E,$85,$C2,$18,$81,$C3,$18,$83,$60,$85,$C2,$18,$81,$C3,$18,$83,$60,$FF,$85,$C2,$20,$81,$C3,$18
        BYTE $83,$60,$85,$C2,$20,$81,$C3,$18,$83,$60,$FF,$85,$C2,$1B,$81,$C3,$18,$83,$60,$85,$C2,$1B,$81,$C3
        BYTE $18,$83,$60,$FF,$85,$C2,$22,$81,$C3,$18,$83,$60,$85,$C2,$22,$81,$C3,$18,$83,$60,$FF,$85,$C2,$18
        BYTE $81,$C3,$18,$83,$60,$85,$C2,$18,$81,$C3,$18,$83,$60,$FF,$85,$C2,$22,$81,$C3,$18,$83,$60,$85,$C2
        BYTE $22,$81,$C3,$18,$80,$18,$81,$18,$80,$18,$FF,$62,$0C,$63,$45,$88,$C5,$1D,$FF,$88,$C5,$1D,$FF,$88
        BYTE $C5,$19,$FF,$88,$C5,$1F,$FF,$88,$60,$FF,$81,$C6,$18,$83,$60,$81,$18,$83,$60,$81,$18,$83,$60,$81
        BYTE $18,$83,$60,$FF,$81,$C6,$18,$80,$60,$81,$18,$80,$60,$81,$18,$80,$60,$81,$18,$80,$60,$81,$18,$80
        BYTE $18,$81,$18,$80,$18,$81,$18,$80,$18,$81,$18,$80,$18,$FF,$81,$C7,$18,$80,$18,$81,$18,$80,$18,$81
        BYTE $18,$80,$18,$81,$18,$80,$18,$81,$C8,$18,$80,$18,$81,$18,$80,$18,$81,$C9,$18,$80,$18,$81,$18,$80
        BYTE $18,$FF,$84,$CA,$30,$83,$33,$82,$37,$85,$38,$37,$FF,$84,$CA,$32,$83,$35,$82,$3A,$85,$35,$32,$FF
        BYTE $84,$CA,$30,$83,$33,$82,$37,$35,$33,$32,$33,$FF,$84,$CA,$2F,$83,$32,$82,$37,$35,$32,$2F,$32,$FF
        BYTE $84,$60,$83,$CB,$30,$84,$33,$82,$37,$35,$83,$60,$FF,$81,$60,$82,$CB,$33,$83,$30,$84,$33,$86,$60
        BYTE $80,$37,$FF,$84,$61,$83,$CB,$2E,$84,$33,$82,$37,$35,$83,$60,$FF,$84,$60,$83,$CB,$32,$84,$35,$82
        BYTE $3A,$85,$35,$80,$32,$FF,$84,$61,$83,$CB,$30,$84,$33,$82,$37,$35,$83,$60,$FF,$84,$60,$83,$CB,$32
        BYTE $84,$35,$82,$3A,$85,$35,$80,$60,$FF,$88,$CC,$30,$FF,$88,$CC,$31,$FF,$88,$CC,$32,$FF,$84,$CD,$30
        BYTE $83,$33,$82,$37,$35,$33,$32,$33,$FF,$84,$CD,$30,$83,$33,$82,$37,$85,$38,$37,$FF,$84,$CD,$2E,$83
        BYTE $33,$82,$37,$35,$33,$32,$33,$FF,$84,$CD,$32,$83,$35,$82,$3A,$85,$35,$32,$FF,$86,$CE,$3F,$82,$3E
        BYTE $87,$3C,$FF,$86,$CE,$3E,$82,$3C,$87,$3A,$FF,$85,$CE,$3C,$3F,$87,$43,$FF,$85,$CE,$41,$3F,$3E,$3C
        BYTE $FF,$86,$CE,$41,$82,$3F,$87,$3E,$FF,$85,$CE,$3E,$41,$87,$3B,$FF,$87,$CE,$3E,$85,$3B,$37,$FF,$84
        BYTE $CD,$30,$83,$35,$82,$38,$37,$35,$33,$35,$FF,$84,$CD,$31,$83,$35,$82,$38,$85,$3C,$38,$FF,$84,$CD
        BYTE $2F,$83,$32,$82,$37,$35,$32,$2F,$32,$FF,$62,$0C,$63,$4C,$80,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1
        BYTE $13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$FF,$62,$0D,$80,$C0,$13,$C1,$13,$13
        BYTE $13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$FF,$62,$0E,$80,$C0
        BYTE $13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$FF
        BYTE $62,$0F,$80,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1,$13,$13,$13,$C0,$13,$C1
        BYTE $13,$13,$13,$FF,$62,$0F,$63,$55,$83,$C2,$1B,$80,$C3,$18,$81,$60,$80,$C2,$1B,$81,$C4,$1B,$C2,$1B
        BYTE $80,$C3,$18,$82,$60,$FF,$83,$C2,$1D,$80,$C3,$18,$81,$60,$80,$C2,$1D,$81,$C4,$1D,$C2,$1D,$80,$C3
        BYTE $18,$82,$60,$FF,$83,$C2,$13,$80,$C3,$18,$81,$60,$80,$C2,$13,$81,$C4,$13,$C2,$13,$80,$C3,$18,$82
        BYTE $60,$FF,$83,$C2,$1B,$80,$C3,$18,$81,$60,$80,$C2,$1B,$81,$C4,$1B,$C2,$1B,$80,$C3,$18,$82,$60,$FF
        BYTE $83,$C2,$1A,$80,$C3,$18,$81,$60,$80,$C2,$1A,$81,$C4,$1A,$C2,$1A,$80,$C3,$18,$82,$60,$FF,$83,$C2
        BYTE $1A,$80,$C3,$18,$81,$60,$80,$C4,$1A,$81,$1A,$C2,$1A,$80,$C3,$18,$18,$18,$18,$FF,$62,$0D,$63,$55
        BYTE $83,$C2,$13,$80,$C3,$18,$82,$60,$81,$C4,$13,$C2,$13,$80,$C3,$18,$82,$60,$FF,$83,$C2,$18,$80,$C3
        BYTE $18,$82,$60,$81,$C4,$18,$C2,$18,$80,$C3,$18,$82,$60,$FF,$83,$C2,$1B,$80,$C3,$18,$82,$60,$81,$C4
        BYTE $1B,$C2,$1B,$80,$C3,$18,$82,$60,$FF,$83,$C2,$1A,$80,$C3,$18,$82,$60,$81,$C4,$1A,$C2,$1A,$80,$C3
        BYTE $18,$82,$60,$FF,$83,$C2,$13,$80,$C3,$18,$82,$60,$81,$C4,$13,$C2,$13,$80,$C3,$18,$82,$60,$FF,$83
        BYTE $C2,$1A,$80,$C3,$18,$82,$60,$81,$C4,$1A,$C2,$1A,$80,$C3,$18,$18,$18,$18,$FF,$62,$0C,$63,$5E,$88
        BYTE $C5,$18,$FF,$88,$C5,$18,$FF,$88,$C5,$1B,$FF,$88,$C5,$1A,$FF,$88,$60,$FF,$80,$C6,$18,$82,$60,$80
        BYTE $18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$FF,$80,$C6,$18,$60,$18,$60,$18,$60,$18,$60,$18,$18
        BYTE $18,$18,$18,$18,$18,$18,$FF,$80,$C7,$18,$18,$18,$18,$18,$18,$18,$18,$C8,$18,$18,$18,$18,$C9,$18
        BYTE $18,$18,$18,$FF,$88,$CA,$33,$FF,$88,$CA,$35,$FF,$88,$CA,$37,$FF,$88,$CA,$36,$FF,$82,$60,$85,$CB
        BYTE $3E,$81,$3A,$84,$37,$FF,$82,$61,$83,$CB,$37,$3C,$82,$3F,$81,$60,$FF,$82,$60,$CB,$3F,$84,$60,$3A
        BYTE $FF,$82,$60,$85,$CB,$39,$81,$36,$84,$32,$FF,$82,$61,$85,$CB,$3E,$81,$3A,$83,$37,$80,$60,$FF,$82
        BYTE $60,$83,$CB,$3A,$3C,$84,$3F,$FF,$82,$61,$85,$CB,$43,$81,$41,$83,$3F,$80,$60,$FF,$82,$60,$86,$CB
        BYTE $39,$83,$36,$80,$60,$FF,$88,$CA,$30,$FF,$88,$CA,$2E,$FF,$88,$CA,$2D,$FF,$80,$CC,$2B,$2E,$32,$37
        BYTE $2B,$2E,$32,$37,$2B,$2E,$32,$37,$2B,$2E,$32,$37,$FF,$80,$CC,$2E,$32,$35,$3A,$2E,$32,$35,$3A,$2E
        BYTE $32,$35,$3A,$2E,$32,$35,$3A,$FF,$85,$CD,$3F,$81,$3D,$86,$3B,$FF,$85,$CD,$3D,$81,$3B,$86,$38,$FF
        BYTE $83,$CD,$3A,$3F,$86,$42,$FF,$85,$CD,$41,$81,$3F,$86,$3A,$FF,$83,$CD,$3C,$3F,$86,$42,$FF,$86,$CD
        BYTE $3F,$83,$3C,$38,$FF,$85,$CD,$38,$81,$34,$86,$31,$FF,$83,$CD,$31,$36,$85,$39,$81,$38,$FF,$85,$CD
        BYTE $39,$81,$38,$86,$34,$FF,$85,$CD,$33,$81,$30,$86,$2C,$FF,$85,$CD,$38,$81,$34,$83,$31,$33,$FF,$83
        BYTE $CD,$34,$36,$86,$39,$FF,$85,$CD,$3D,$81,$3B,$83,$39,$34,$FF,$86,$CD,$33,$83,$30,$2C,$FF,$86,$CD
        BYTE $39,$38,$FF,$88,$CD,$36,$FF,$86,$CD,$34,$31,$FF,$87,$CD,$33,$83,$60,$FF,$62,$0C,$63,$66,$80,$C0
        BYTE $1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$FF
        BYTE $62,$0D,$80,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1
        BYTE $1C,$1C,$1C,$FF,$62,$0E,$80,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C
        BYTE $1C,$C0,$1C,$C1,$1C,$1C,$1C,$FF,$62,$0F,$80,$C0,$1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$C0
        BYTE $1C,$C1,$1C,$1C,$1C,$C0,$1C,$C1,$1C,$1C,$1C,$FF,$62,$0F,$63,$6D,$80,$C0,$15,$C1,$21,$15,$21,$C2
        BYTE $15,$C1,$21,$15,$21,$C0,$15,$C1,$21,$15,$21,$C2,$15,$C1,$21,$15,$1C,$FF,$80,$C0,$15,$C1,$21,$15
        BYTE $21,$C2,$15,$C1,$21,$15,$21,$C0,$15,$C1,$21,$15,$21,$C2,$15,$C1,$21,$15,$1C,$FF,$80,$C0,$15,$C1
        BYTE $21,$15,$21,$C2,$15,$C1,$21,$15,$21,$C0,$15,$C1,$21,$C2,$15,$C1,$21,$C2,$15,$21,$15,$1C,$FF,$62
        BYTE $0E,$63,$74,$80,$C0,$1A,$C1,$26,$1A,$26,$C2,$1A,$C1,$26,$1A,$26,$C0,$1A,$C1,$26,$1A,$26,$C2,$1A
        BYTE $C1,$26,$1A,$21,$FF,$62,$0C,$63,$79,$87,$C0,$16,$FF,$87,$C0,$16,$FF,$87,$C0,$13,$FF,$87,$C0,$15
        BYTE $FF,$87,$60,$FF,$80,$C3,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$80,$18,$82,$60,$FF,$80,$C3
        BYTE $18,$60,$18,$60,$18,$60,$18,$60,$18,$18,$18,$18,$18,$18,$18,$18,$FF,$80,$C4,$18,$18,$18,$18,$18
        BYTE $18,$18,$18,$C5,$18,$18,$18,$18,$C6,$18,$18,$18,$18,$FF,$85,$C7,$2D,$2D,$FF,$85,$C7,$2B,$2B,$FF
        BYTE $85,$C7,$2A,$2A,$FF,$80,$C8,$28,$2B,$2F,$34,$2F,$2B,$2F,$34,$28,$2B,$2F,$34,$2F,$2B,$2F,$34,$FF
        BYTE $80,$C8,$24,$28,$2B,$30,$2B,$28,$2B,$30,$24,$28,$2B,$30,$2B,$28,$2B,$30,$FF,$87,$C9,$31,$FF,$87
        BYTE $C9,$30,$FF,$84,$CA,$35,$81,$33,$85,$31,$FF,$84,$CA,$3A,$81,$38,$85,$35,$FF,$83,$CA,$38,$37,$35
        BYTE $30,$FF,$87,$CA,$35,$FF,$84,$CA,$38,$81,$35,$85,$31,$FF,$83,$CA,$32,$35,$85,$3A,$FF,$85,$CA,$38
        BYTE $83,$35,$32,$FF,$83,$CA,$27,$2A,$84,$2E,$81,$2C,$FF,$84,$CA,$2A,$81,$27,$85,$2F,$FF,$85,$CA,$2D
        BYTE $83,$29,$24,$FF,$83,$CA,$2E,$2C,$84,$29,$81,$25,$FF,$83,$CA,$3D,$3C,$3A,$35,$FF,$83,$CA,$37,$3A
        BYTE $85,$40,$FF,$85,$CA,$41,$83,$3F,$3D,$FF,$87,$CA,$38,$FF,$85,$CA,$3D,$83,$3C,$3A,$FF,$86,$CA,$3C
        BYTE $83,$60,$FF,$62,$0D,$63,$80,$80,$C0,$10,$81,$C1,$10,$80,$1C,$10,$C0,$17,$81,$C1,$10,$80,$1C,$10
        BYTE $C0,$10,$81,$C1,$10,$80,$1C,$10,$C0,$17,$81,$C1,$10,$80,$1C,$1A,$FF,$80,$C0,$10,$81,$C1,$10,$80
        BYTE $C0,$1C,$C1,$10,$C0,$17,$81,$C1,$10,$80,$C0,$1C,$C1,$10,$C2,$10,$81,$10,$80,$1C,$10,$17,$81,$10
        BYTE $80,$1C,$1A,$FF,$62,$0F,$80,$C3,$10,$81,$C4,$10,$80,$C5,$1C,$C3,$10,$C6,$17,$81,$C4,$10,$80,$C5
        BYTE $1C,$C3,$10,$10,$81,$C4,$10,$80,$C5,$1C,$C3,$10,$C6,$17,$81,$C4,$10,$80,$C5,$1C,$C3,$1A,$FF,$80
        BYTE $C3,$10,$81,$C4,$10,$80,$C5,$1C,$C3,$10,$C6,$17,$81,$C4,$10,$80,$C5,$1C,$C3,$10,$10,$81,$C4,$10
        BYTE $80,$C5,$1C,$C3,$10,$C6,$17,$81,$C4,$10,$80,$C5,$1C,$C3,$1A,$FF,$80,$C3,$0F,$81,$C4,$0F,$80,$C5
        BYTE $1B,$C3,$0F,$C6,$16,$81,$C4,$0F,$80,$C5,$1B,$C3,$0F,$0F,$81,$C4,$0F,$80,$C6,$1B,$C3,$0F,$C6,$16
        BYTE $81,$0F,$80,$1B,$19,$FF,$62,$0D,$63,$8A,$86,$C0,$08,$08,$FF,$62,$0D,$86,$C0,$08,$08,$FF,$62,$0E
        BYTE $84,$C0,$10,$10,$10,$10,$FF,$62,$0F,$80,$C0,$0F,$81,$C1,$0F,$80,$C0,$1B,$C1,$0F,$C0,$16,$81,$C1
        BYTE $0F,$80,$C0,$1B,$C1,$0F,$C2,$0F,$81,$0F,$80,$1B,$0F,$16,$81,$0F,$80,$1B,$19,$FF,$88,$60,$FF,$80
        BYTE $C7,$34,$83,$60,$80,$34,$83,$60,$80,$34,$60,$34,$83,$60,$80,$34,$83,$60,$80,$34,$60,$FF,$88,$C8
        BYTE $2D,$FF,$88,$C8,$2E,$FF,$83,$C9,$40,$82,$41,$83,$40,$82,$3B,$84,$40,$83,$43,$82,$41,$FF,$84,$C9
        BYTE $40,$83,$3E,$82,$40,$86,$3B,$FF,$83,$C9,$41,$82,$43,$83,$41,$82,$3C,$84,$41,$83,$45,$82,$43,$FF
        BYTE $87,$C9,$40,$84,$60,$FF,$83,$C9,$47,$82,$48,$83,$47,$82,$43,$84,$40,$83,$43,$82,$45,$FF,$86,$C9
        BYTE $47,$84,$45,$43,$FF,$84,$C9,$43,$40,$3C,$40,$FF,$84,$C9,$3F,$42,$86,$47,$FF,$84,$C9,$45,$48,$83
        BYTE $47,$82,$45,$84,$40,$FF,$85,$C9,$48,$82,$47,$86,$45,$FF,$84,$C9,$41,$45,$48,$45,$FF,$86,$C9,$47
        BYTE $84,$45,$41,$FF,$84,$C9,$4A,$48,$45,$41,$FF,$86,$C9,$45,$84,$43,$41,$FF,$84,$C9,$3F,$42,$86,$45
        BYTE $FF,$86,$C9,$47,$84,$45,$42,$FF,$86,$C9,$47,$43,$FF,$88,$C9,$40,$FF,$86,$C9,$40,$43,$FF,$83,$C9
        BYTE $3B,$82,$3C,$83,$3F,$82,$40,$83,$42,$82,$43,$83,$45,$82,$47,$FF,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00
; ---- the rest of the program, after the music
        ORG $C410
code3:
mod_14:
; ===========================================================================
; THE BOSS
; A boss is characters, drawn into the columns of the arena as it scrolls in,
; with its own two colours for $D022/$D023. Its eye (or the C64's cursor) is
; a sprite: the only place it can be hurt, and only while it is open. Its
; limbs, chains of balls, are sprites too.
; ===========================================================================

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
        ; and stops with its left edge at 206 pixels (200 for the C64)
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
        LDA #206
        CPX #4
        BNE lb_206
        LDA #200
lb_206:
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
        ; the C64's screen: the playfield goes hi-res, light blue on blue
        CPX #4
        BNE lb_done
        LDA #LIGHT_BLUE
        STA play_cram
        LDX #0
lb_cram:
        STA COLORS,X
        STA COLORS+$100,X
        STA COLORS+$200,X
        INX
        BNE lb_cram
        LDX #(21*40-$300)-1
lb_cram2:
        STA COLORS+$300,X
        DEX
        BPL lb_cram2
        LDA #0
        STA mode_d016
        ; and the arena's floor and ceiling, in hi-res
        LDX #15
lb_arena:
        LDA arena_hires,X
        STA CHARSET+C_SURF_F*8,X
        DEX
        BPL lb_arena
lb_done:
        LDA #0
        STA boss_phase
        RTS

; The warning is over: the boss comes in, scrolling with the arena.
boss_enter:
        LDX boss_k
        LDA boss_rows,X
        STA band_rows
        LDA boss_row
        STA band_top
        LDA #255
        STA band_left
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
        ; in place?
        LDA scroll_x+1
        CMP boss_stop+1
        BCC ubo_draw
        BNE ubo_stop
        LDA scroll_x
        CMP boss_stop
        BCC ubo_draw
ubo_stop:
        LDA #0
        STA scrolling
        STA boss_t
        STA boss_t+1
        STA boss_c
        STA boss_c+1
        LDA #BP_FIGHT
        STA boss_phase
        STA card_dirty      ; its name and bar
        BNE ubo_draw
ubo_fight:
        CMP #BP_FIGHT
        BEQ ubo_eye
        CMP #BP_DYING
        BNE ubo_gone
        JMP boss_dying_frame
ubo_gone:
        RTS
ubo_eye:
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

; the C64's bullets are letters: ?SYNTAXERROR
boss_bullet_kind:
        LDA #BK_ORB
        LDX boss_k
        CPX #4
        BNE bbk_done
        JSR rnd
        AND #15
        CMP #12
        BCC bbk_l
        SBC #8
bbk_l:
        TAX
        LDA syntax_letters,X
bbk_done:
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
; The boss's sprites: its eye and its limbs
; ---------------------------------------------------------------------------
boss_sprites:
        LDA boss_phase
        CMP #BP_DYING+1
        BCC bs_on
        RTS
bs_on:
        JSR boss_core
        LDA boss_sxh
        BMI bs_limbs
        LDA b_x0
        CMP #200
        BCS bs_limbs        ; not on screen yet
        LDX boss_k
        CPX #4
        BEQ bs_cursor
        LDA col_eye
        LDY boss_flash
        BEQ bs_ec
        LDA #WHITE
bs_ec:
        STA spr_col
        LDA #0
        STA spr_flags
        LDA boss_eye
        LDY boss_phase
        CPY #BP_DYING
        BNE bs_e
        LDA #0
bs_e:
        CLC
        ADC #P_EYE0
        PHA
        LDA b_x0
        LDY b_y0
        JSR centred_xy
        PLA
        JSR add_sprite
        JMP bs_limbs
bs_cursor:
        LDA boss_eye
        CMP #2
        BNE bs_limbs
        LDA #LIGHT_BLUE
        LDY boss_flash
        BEQ bs_cc
        LDA #WHITE
bs_cc:
        STA spr_col
        LDA #F_HIRES
        STA spr_flags
        ; the cursor block: 16x10 pixels at the sprite's top left
        LDY boss_k
        LDA boss_core_x,Y
        CLC
        ADC boss_sx
        STA t8
        LDA boss_sxh
        ADC #0
        STA spr_xhi
        LDA t8
        CLC
        ADC #24
        TAX
        LDA spr_xhi
        ADC #0
        STA spr_xhi
        LDA boss_core_y,Y
        CLC
        ADC boss_sy
        ADC #50
        TAY
        LDA #P_CURSOR
        JSR add_sprite
bs_limbs:
        LDX boss_k
        LDA boss_limbs,X
        BEQ bs_done
        LDA boss_t          ; worked out every other frame, drawn every frame
        AND #1
        BEQ bs_work
        JMP limb_again
bs_work:
        LDA #0
        STA limb_n
        STA limb_sn
        STA pend_on
        STA limb_bx1
        STA limb_by1
        LDA #255
        STA limb_bx0
        STA limb_by0
        LDA boss_limb0_x,X
        STA t4
        LDA boss_limb0_y,X
        STA t5
        LDA boss_limb0_a,X
        STA t6
        LDA limb_len0,X
        JSR limb
        LDX boss_k
        LDA boss_limbs,X
        CMP #2
        BCC bs_done
        LDA boss_limb1_x,X
        STA t4
        LDA boss_limb1_y,X
        STA t5
        LDA boss_limb1_a,X
        STA t6
        LDA limb_len1,X
        JSR limb
bs_done:
        RTS

; The balls as last worked out
limb_again:
        LDX #0
la_loop:
        CPX limb_sn
        BCS la_done
        STX t3
        JSR limb_ball
        LDX t3
        INX
        BNE la_loop
la_done:
        RTS

; Ball X's sprite, from where it was kept
limb_ball:
        LDA col_flesh
        STA spr_col
        LDA #0
        STA spr_flags
        LDA limb_sxh,X
        STA spr_xhi
        LDY limb_sy,X
        LDA limb_sp,X
        PHA
        LDA limb_sx,X
        TAX
        PLA
        JMP add_sprite
; A chain of A balls from (t4, t5) pixels from the boss's top left, at
; angle t6, swaying; each one a sprite, and kept (in units) for collisions.
limb:
        STA t7
        LDA t4
        CLC
        ADC boss_sx
        STA limb_px
        LDA boss_sxh
        ADC #0
        STA limb_pxh
        LDA t5
        CLC
        ADC boss_sy
        STA limb_py
        LDA #0
        STA t3              ; which ball
li_ball:
        ; its angle: the limb's, swaying with sin(t*0.03 + i*0.5),
        ; wider further out
        LDA boss_t
        LSR
        LSR
        CLC
        ADC boss_t
        STA t9
        LDA t3
        ASL
        ASL
        STA t8
        ASL
        ASL
        CLC
        ADC t8
        CLC
        ADC t9
        TAY
        LDA sin_tab,Y
        PHA
        LDY t3
        LDA limb_sway,Y
        TAY
        PLA
        JSR smul
        CLC
        ADC t6
        STA t9              ; the ball's angle
        ; 7 pixels along it
        TAY
        LDA limb_dx,Y
        STA t8
        CLC
        ADC limb_px
        STA limb_px
        LDA t8
        AND #$80
        BEQ li_x
        LDA #$FF
li_x:
        ADC limb_pxh
        STA limb_pxh
        LDY t9
        LDA limb_dy,Y
        CLC
        ADC limb_py
        STA limb_py
        ; kept for hits, in units: x/2+32, y+32
        LDX limb_n
        CPX #MAX_LIMB
        BCC li_skip_j873
        JMP li_skip
li_skip_j873:
        LDA limb_pxh
        BPL li_skip_j875
        JMP li_skip
li_skip_j875:
        LSR
        LDA limb_px
        ROR
        CLC
        ADC #32
        STA limb_x,X
        LDA limb_py
        CLC
        ADC #32
        STA limb_y,X
        INC limb_n
        ; the box the balls are in, for shots to miss quickly
        SEC
        SBC #4
        CMP limb_by0
        BCS li_b1
        STA limb_by0
li_b1:
        LDA limb_y,X
        CLC
        ADC #5
        CMP limb_by1
        BCC li_b2
        STA limb_by1
li_b2:
        LDA limb_x,X
        SEC
        SBC #2
        CMP limb_bx0
        BCS li_b3
        STA limb_bx0
li_b3:
        LDA limb_x,X
        CLC
        ADC #3
        BCC li_b4
        LDA #255
li_b4:
        CMP limb_bx1
        BCC li_b5
        STA limb_bx1
li_b5:
        ; and drawn, two balls to a sprite (and kept, for the frames between)
        LDA t3
        AND #1
        BNE li_pair
        LDA limb_px         ; the first of two: its sprite's place kept for
        CLC                 ; the next
        ADC #24-12
        STA pend_sx
        LDA limb_pxh
        ADC #0
        STA pend_sxh
        LDA limb_py
        CLC
        ADC #50-10
        STA pend_sy
        LDA #1
        STA pend_on
        JMP li_next
li_pair:
        ; the pair's sprite: between the two
        LDA limb_px
        CLC
        ADC #24-12
        STA t0
        LDA limb_pxh
        ADC #0
        STA t1
        LDA t0
        CLC
        ADC pend_sx
        STA t0
        LDA t1
        ADC pend_sxh
        LSR
        ROR t0
        STA t1
        LDA limb_py
        CLC
        ADC #50-10
        CLC
        ADC pend_sy
        ROR
        STA t2
        LDA t9              ; the way from one to the other: of 16 pictures
        CLC
        ADC #8
        LSR
        LSR
        LSR
        LSR
        CLC
        ADC #P_LIMB2_0
        LDX limb_sn
        STA limb_sp,X
        LDA t0
        STA limb_sx,X
        LDA t1
        STA limb_sxh,X
        LDA t2
        STA limb_sy,X
        INC limb_sn
        LDA #0
        STA pend_on
        JSR limb_ball
        JMP li_next
li_skip:
        LDA #0
        STA pend_on
li_next:
        INC t3
        LDA t3
        CMP t7
        BCS li_end
        JMP li_ball
li_end:
        ; one left over: a single ball
        LDA pend_on
        BEQ li_done
        LDA #0
        STA pend_on
        LDX limb_sn
        LDA #P_LIMB
        STA limb_sp,X
        LDA pend_sx
        STA limb_sx,X
        LDA pend_sxh
        STA limb_sxh,X
        LDA pend_sy
        STA limb_sy,X
        INC limb_sn
        JMP limb_ball
li_done:
        RTS

; ---------------------------------------------------------------------------
; Hits on the boss
; ---------------------------------------------------------------------------
; Shot X near the boss: through the open eye it hurts; on a limb it glances.
boss_shot:
        LDA boss_phase
        CMP #BP_DYING
        BCC bsh_no_j943
        JMP bsh_no
bsh_no_j943:
        LDA s_x,X           ; left of all of it: nothing to hit
        CMP boss_ux
        BCS bsh_no_j946
        JMP bsh_no
bsh_no_j946:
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
        BCC bsh_limbs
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
        BCC bsh_limbs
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
bsh_limbs:
        ; a limb's ball? (in the box they are all in)
        LDA s_x,X
        CMP limb_bx0
        BCC bsh_no
        CMP limb_bx1
        BCS bsh_no
        LDA s_y,X
        CMP limb_by0
        BCC bsh_no
        CMP limb_by1
        BCS bsh_no
        LDY limb_n
bsh_l:
        DEY
        BMI bsh_no
        LDA s_x,X
        SEC
        SBC limb_x,Y
        BCS bsh_lx
        EOR #$FF
        ADC #1
bsh_lx:
        CMP #3
        BCS bsh_l
        LDA s_y,X
        SEC
        SBC limb_y,Y
        BCS bsh_ly
        EOR #$FF
        ADC #1
bsh_ly:
        CMP #5
        BCS bsh_l
        LDA #0
        STA s_kind,X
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

; The ship against the limbs (the body is solid characters, found by the
; terrain test).
boss_touch:
        LDY limb_n
bt_l:
        DEY
        BMI bt_no
        LDA p_x
        CLC
        ADC #8
        SEC
        SBC limb_x,Y
        BCS bt_x
        EOR #$FF
        ADC #1
bt_x:
        CMP #6
        BCS bt_l
        LDA p_y
        CLC
        ADC #7
        SEC
        SBC limb_y,Y
        BCS bt_y
        EOR #$FF
        ADC #1
bt_y:
        CMP #7
        BCS bt_l
        JMP kill_player
bt_no:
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
        STA limb_n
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
        LDA #0
        STA limb_n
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
code3_end:
