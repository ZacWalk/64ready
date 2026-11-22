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
