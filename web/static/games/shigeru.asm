; == Shigeru ==
; A continuously scrolling Japanese obstacle adventure, starring the Karaja
; martial artist. Leap rolling cedar logs, flaming temple braziers and deep
; bamboo pits, swing across koi rivers on temple ropes, cross on the shells
; of snapping river kappas and gather gold relics before time runs out.
; Written in 6502 assembly for the Commodore 64; everything is in this one file.
;
; == How to play ==
; Joystick in port 2 (on this page: arrow keys, and Space for fire).
; Left and right run. Up or fire jumps (hold to jump higher).
; Jump into a swinging bamboo rope to grab on, swing over the river, then
; press up or fire to vault onto the far bank (down drops straight off).
; Step across river kappas while their jaws are closed - leap away when they
; snap! Jump over rolling cedar logs, fire braziers and patrolling oni-spiders.
; Reach the red Torii shrine gate before the clock runs out.
;
; == What to look for ==
; - Continuous smooth scrolling: $D016 slides the screen 0-7 pixels, and
;   every 8 pixels an unrolled loop shifts rows 5-24 one character left
;   while a new 16x16 tile column enters on the right (SHIFT_SCREEN).
; - A four-part raster split: fixed black status bar, upper sky with clouds
;   and Mt. Fuji, uncluttered lower horizon sky behind the white-gi runner,
;   and a ground/river palette switch at line 218 ($D021-$D023) so earth,
;   grass, blue koi water and black chasms need zero colour-RAM scrolling.
; - The Karaja hero is two stacked multicolour sprites (24x42 pixels): seven
;   right-facing poses live at $2C00, mirrored on demand via a 256-byte LUT
;   whenever Shigeru turns left (MIRROR_HERO).
; - Swinging temple ropes use one X+Y expanded hires sprite (48x42) driven
;   by a 16-step pendulum table; water waves and fire braziers animate by
;   copying 32 bytes into the character set every 8 frames (ANIMATE_TILES).
; - A three-voice C64 title theme and a calm, smoothly fading stage-start
;   tune hand the SID cleanly back to crisp obstacle sound effects in play.
;
; == Memory map ==
; $0400-$07FF  screen memory & sprite pointers
; $0810-       the program, SID music and tables
; $2C00-$2F7F  Karaja hero poses facing right (1x2 sprites, pointers 176-189)
; $2F80-$2FFF  Karaja hero live left-facing mirror buffer (pointers 190-191)
; $3000-$31FF  obstacle & sparkle sprites (pointers 192-199)
; $3200-$33BF  swinging bamboo temple rope, 7 angles (pointers 200-206)
; $3800-$39FF  letters and digits, copied from the character ROM
; $3A00-$3C3F  18 multicolour Japanese tiles (codes 64-135)
; $3C40-$4BFF  three ASCII trail maps (Kyoto Grove, Edo Twilight, Fuji Sunset)
; $5000-$54FF  active decoded stage map: 10 rows x 128 tiles
; $C000-$C2FF  row tables, sprite shadow buffer, obstacle arrays & mirror LUT
;
; == Changing the game ==
; The settings below are constants: change a number and press Run. Each
; run starts on a freshly reset C64.
; TRY: Build your own trail: edit the ASCII maps under LEVELS.
; TRY: Jump higher: make JUMP_SPEED more negative (e.g. $FA80).
; TRY: Faster rolling logs: change LOG_SPEED from 1 to 2.
; TRY: Longer expedition clock: raise STAGE_TIME (in BCD, e.g. $0200).
; WATCH: Pause, then Step through the code. In Zero page, Shigeru's sprite Y
; is at $14, fixed-point vertical speed at $16-$17, and ON_ROPE at $1D.
; NOTE: Labels are not case-sensitive: SCORE and score are the same name.
; NOTE: A branch reaches 127 bytes forward (128 back). To go further, branch
; over a JMP.
; NOTE: File saves the source or a .prg. To play the .prg in another C64
; emulator, type LOAD"GAME",8,1 and then SYS 2064.

; ---------------------------------------------------------------------------
; Settings
; ---------------------------------------------------------------------------
START_LIVES   = 3
RUN_SPEED     = 2           ; pixels per frame (even for smooth $D016 scroll)
LOG_SPEED     = 1           ; rolling cedar log speed (pixels per frame)
JUMP_SPEED    = $FB40       ; -4.75 pixels/frame in 8.8 fixed point
VAULT_SPEED   = $FB80       ; -4.50 pixels/frame vaulting off a temple rope
GRAVITY       = $0038       ; +0.22 pixels/frame^2
FAST_FALL     = $00A0       ; extra gravity when jump is released early
MAX_FALL      = $06         ; terminal fall speed (whole pixels/frame)
COYOTE_FRAMES = 5           ; frames of ledge grace after running off an edge
JUMP_BUFFER   = 5           ; frames a jump press is remembered before landing
STAGE_TIME    = $0150       ; 150 seconds per stage (BCD)
NUM_LEVELS    = 3

; ---------------------------------------------------------------------------
; The C64
; ---------------------------------------------------------------------------
VIC         = $D000
SID         = $D400
SCREEN      = $0400
COLORS      = $D800
CHARSET     = $3800
SPRITE_PTRS = $07F8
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
MULTI       = 8             ; bit 3 of colour RAM selects multicolour mode

; ---------------------------------------------------------------------------
; The trail map & tiles (10 rows x 128 tiles of 16x16 pixels)
; ---------------------------------------------------------------------------
LEVEL_MAP   = $5000
MAP_W       = 128
MAP_H       = 10
FIELD_ROW   = 5             ; screen row 5 is tile row 0
FIELD_Y     = 90            ; sprite Y of tile row 0 (50 + 5*8)
GROUND_Y    = 218           ; sprite Y of trail surface (tile row 8: 50 + 21*8)
FIELD_END   = 250           ; bottom of the visible screen
MAX_CAM     = 216           ; last character column the camera reaches
HERO_FEET   = 38            ; offset from py to Karaja hero's bare feet
ROPE_Y      = 150           ; top Y of swinging bamboo rope (below row-3 beam)
LOG_Y       = 199           ; rolling log Y (bottom touches trail at 218)
KAPPA_Y     = 205           ; snapping river kappa Y (shell top at 213)
SPIDER_OFF  = 19            ; spider sprite offset above floor surface

TILE_SKY     = 0            ; 18 tiles x 4 characters (codes 64..135)
TILE_GRASS   = 1            ; solid mossy grass trail
TILE_EARTH   = 2            ; solid brown earth subsoil
TILE_WATER   = 3            ; animated koi river (lethal)
TILE_PIT     = 4            ; deep chasm pit (lethal fall)
TILE_FIRE    = 5            ; animated flaming temple brazier (lethal)
TILE_ROOF    = 6            ; elevated pagoda bridge (one-way platform!)
TILE_RELIC   = 7            ; collectible sacred gold koban relic
TILE_TORII_T = 8            ; Torii shrine arch top (goal!)
TILE_TORII_P = 9            ; Torii shrine pillars
TILE_BRANCH  = 10           ; overhead beam where a temple rope hangs
TILE_CLOUD   = 11           ; background cloud
TILE_MOON    = 12           ; background crescent moon & stars
TILE_FUJI_L  = 13           ; Mt. Fuji left slope
TILE_FUJI_C  = 14           ; Mt. Fuji snow-capped summit
TILE_FUJI_R  = 15           ; Mt. Fuji right slope
TILE_BAMBOO  = 16           ; background bamboo stalk
TILE_LANTERN = 17           ; stone garden lantern / checkpoint
TILE_CHARS   = 64

; ---------------------------------------------------------------------------
; Hardware sprites & shape pointers
; ---------------------------------------------------------------------------
S_HERO_T    = 0             ; Karaja hero top half (head, gi, black belt)
S_HERO_B    = 1             ; Karaja hero bottom half (legs, feet, shadow)
S_OBS       = 2             ; sprites 2-5: up to 4 live Pitfall obstacles
MAX_OBS     = 4
S_ROPE      = 6             ; swinging bamboo temple rope (hires, 48x42)
S_SPARK     = 7             ; floating golden relic pickup sparkle

SPRITE_DATA = $2C00
HERO_SHAPES = SPRITE_DATA/64 ; 176..189: 7 right-facing 1x2 Karaja poses
HERO_L_BUF  = $2F80          ; live left-facing mirrored 1x2 hero buffer
HERO_L_PTR  = HERO_L_BUF/64  ; 190..191

POSE_STAND  = 0
POSE_RUN1   = 1
POSE_RUN2   = 2
POSE_RUN3   = 3
POSE_JUMP   = 4
POSE_SWING  = 5
POSE_HURT   = 6

P_LOG1       = 192          ; $3000: rolling cedar log (2 rotation frames)
P_LOG2       = 193
P_KAPPA_SHUT = 194          ; river kappa: flat green shell (safe!)
P_KAPPA_OPEN = 195          ; river kappa: snapping jaws (lethal!)
P_SPIDER1    = 196          ; patrolling oni-spider (2 frames)
P_SPIDER2    = 197
P_SPARK      = 198          ; golden relic sparkle
P_KAPPA_WARN = 199          ; river kappa: warning eyes before snapping!
P_ROPE0      = 200          ; $3200: 7 swinging rope angles (200..206)

OBS_NONE    = 0
OBS_LOG     = 1             ; rolling cedar log
OBS_KAPPA   = 2             ; snapping river kappa
OBS_SPIDER  = 3             ; patrolling oni-spider

; ---------------------------------------------------------------------------
; Zero page variables
; ---------------------------------------------------------------------------
frame_count = $02
joy         = $03
fire_armed  = $04
jump_armed  = $05
ptr         = $06           ; $06-$07
cptr        = $08           ; $08-$09
mptr        = $0A           ; $0A-$0B: level map row pointer
tmp         = $0C
tmp2        = $0D
tmp3        = $0E
counter     = $0F
t_x         = $10           ; $10-$11: world X for TILE_AT probes
px          = $12           ; $12-$13: Shigeru's world X
py          = $14           ; Shigeru's top sprite Y
py_frac     = $15           ; 1/256ths of a pixel
vy_lo       = $16           ; 8.8 fixed-point vertical speed
vy_hi       = $17
on_ground   = $18
facing      = $19           ; 0 = right, 1 = left
hero_pose   = $1A           ; current pose (0..6)
hero_state  = $1B           ; 0 = playing, 1 = hurt, 2 = cleared stage
state_timer = $1C
on_rope     = $1D           ; 1 while swinging on a temple rope
rope_cd     = $1E           ; cooldown frames after vaulting off a rope
vault_t     = $1F           ; frames of horizontal rope-vault momentum left
vault_dir   = $20           ; +RUN_SPEED or -RUN_SPEED during rope vault
cam_char    = $21           ; leftmost character column on screen
xscroll     = $22           ; $D016 fine scroll (0-7)
xscroll_next = $23
shift_due   = $24
column_due  = $25
cam_x       = $26           ; $26-$27: world X of screen's left edge
score       = $28           ; $28-$2A: 6-digit BCD score
hiscore     = $2B           ; $2B-$2D: 6-digit BCD high score
relics      = $2E           ; BCD relics collected
lives       = $2F
sfx_start   = $30           ; 3-voice SFX driver state (3 bytes each)
sfx_time    = $33
sfx_wave    = $36
sfx_ad      = $39
sfx_sr      = $3C
sfx_flo     = $3F
sfx_fhi     = $42
sfx_dlo     = $45
sfx_dhi     = $48
level       = $4B
checkpoint  = $4C           ; tile column to restart from (0 = start)
time_lo     = $4D           ; BCD expedition clock ($4D-$4E)
time_hi     = $4E
second      = $4F           ; 50-frame countdown per second
top_d016    = $50           ; scroll/column mode set by IRQ_TOP
top_d021    = $51           ; upper sky colour (rows 2-10)
mid_d021    = $52           ; lower trail backdrop colour (rows 11-20)
src         = $53           ; $53-$54
dst         = $55           ; $55-$56
spawn_count = $57
rope_count  = $58           ; number of swinging ropes in current stage
flag_col    = $59           ; Torii goal tile column
spark_timer = $5A           ; floating relic sparkle countdown
spark_y     = $5B
spark_x     = $5C           ; $5C-$5D: world X of sparkle
obs_idx     = $5E
rope_tick   = $5F           ; 0..63 global pendulum phase
coyote      = $60           ; ledge-grace counter
jump_buf    = $61           ; jump-buffer counter
mus_mel_ptr = $62           ; $62-$63: active melody note list
mus_chd_ptr = $64           ; $64-$65: active chord list
mus_step    = $66
mus_beat    = $67
mus_chd_pos = $68
mus_root    = $69
mus_ctype   = $6A
v1_wait     = $6B
v1_pos      = $6C
v1_note     = $6D
v1_age      = $6E
v1_pw_lo    = $6F
v1_pw_hi    = $70
v1_pw_dir   = $71
v1_flo      = $72
v1_fhi      = $73
mus_flt     = $74
mus_flt_dir = $75
arp_tick    = $76
arp_step    = $77
music_on    = $78
mus_tempo   = $79
mus_fade    = $7A
rope_active = $7B           ; 1 if a swinging rope is currently on screen
rope_tip_x  = $7C           ; $7C-$7D: world X of active rope tip
rope_tip_y  = $7E           ; sprite Y of active rope tip
ground_split = $7F          ; 1 while playing (enable IRQ_GROUND at line 218)

; Tables in free RAM ($C000-$C2FF)
ROW_LO      = $C000         ; 25 screen row addresses
ROW_HI      = $C020
SPR_XLO     = $C040         ; 8 hardware sprite shadow registers
SPR_XHI     = $C048
SPR_Y       = $C050
SPR_PTR     = $C058
SPR_COL     = $C060
SPR_ON      = $C068         ; $D015 sprite enable mask
HERO_LAST_L = $C069         ; cached pose currently mirrored in HERO_L_BUF
OBS_KIND    = $C070         ; 4 live obstacles (0=free, 1=log, 2=kappa, 3=spider)
OBS_XLO     = $C074
OBS_XHI     = $C078
OBS_Y       = $C07C
OBS_DIR     = $C080         ; movement direction ($FF left, 1 right)
OBS_PHASE   = $C084         ; per-obstacle animation / kappa timing offset
ROPE_COL    = $C088         ; up to 8 swinging rope tile columns
SPAWN_COL   = $C0A0         ; up to 40 obstacle spawn points
SPAWN_ROW   = $C0C8
SPAWN_KIND  = $C0F0
SPAWN_USED  = $C118
MIRROR_LUT  = $C200         ; 256-byte multicolour horizontal flip table

; ---------------------------------------------------------------------------
; START
; ---------------------------------------------------------------------------
        ORG $0810           ; SYS 2064

start:
        SEI
        CLD
        LDA #$7F
        STA $DC0D           ; switch off KERNAL CIA timer interrupts
        LDA $DC0D
        LDA #$FF
        STA JOYSTICK        ; read joystick port 2 cleanly
        JSR make_row_table
        JSR copy_font
        JSR build_mirror_lut
        JSR init_sound
        LDA #BLACK
        STA VIC+$20
        STA VIC+$21
        LDA #$1E            ; screen at $0400, characters at $3800
        STA VIC+$18
; == Multicolour & expanded sprites ==
; Sprites 0-5 and 7 are multicolour (Karaja hero, obstacles, sparkle), sharing
; $D025 = LIGHT_RED (skin, wood rings, kappa jaws) and $D026 = BLACK (hair,
; belt, outlines, ground shadows). Sprite 6 (the swinging bamboo rope) stays
; single-colour hires and is stretched 2x wide & tall ($D01D/$D017 -> 48x42)
; so one sprite spans the full pendulum arc across a river.
        LDA #%10111111      ; sprites 0-5, 7 multicolour; sprite 6 (rope) hires
        STA VIC+$1C
        LDA #%01000000      ; sprite 6 (rope) expanded 2x in X and Y
        STA VIC+$17
        STA VIC+$1D
        LDA #LIGHT_RED
        STA VIC+$25
        LDA #BLACK
        STA VIC+$26
        LDA #0
        STA VIC+$1B         ; sprites in front of scenery
        STA SPR_ON
        STA hiscore
        STA hiscore+1
        STA hiscore+2
        STA score
        STA score+1
        STA score+2
        STA xscroll
        STA ground_split
        LDA #$FF
        STA HERO_LAST_L
        LDA #%00001000      ; hires, 40 columns (for title & ready screens)
        STA top_d016
        LDA #BLACK
        STA top_d021
        STA mid_d021

        LDA #<irq_bottom
        STA $0314
        LDA #>irq_bottom
        STA $0315
        LDA #251
        STA VIC+$12
        LDA VIC+$11
        AND #$7F
        STA VIC+$11
        LDA #1
        STA VIC+$1A
        STA VIC+$19
        CLI

main_loop:
        JSR title_screen
        JSR play_game
        JMP main_loop

; == The four-part raster palette split ==
; One chain of tiny interrupts paints the entire scrolling world without
; ever touching colour RAM during scrolling:
;   IRQ_TOP    (line 66)  -> enable fine scroll, upper sky + DARK_GREY/RED
;   IRQ_MID    (line 138) -> lower horizon clearing colour behind the runner
;   IRQ_GROUND (line 218) -> switch $D021-$D023 to BLACK/BROWN/LIGHT_BLUE
;                            so grass, earth, koi rivers and pits all pop!
;   IRQ_BOTTOM (line 251) -> fixed black status bar, frame tick, SID audio
irq_top:
        CLD
        LDA #1
        STA VIC+$19
        LDA xscroll
        ORA top_d016
        STA VIC+$16
        LDA top_d021
        STA VIC+$21
        LDA #DARK_GREY      ; upper scenery: Mt. Fuji rock, shadows, iron
        STA VIC+$22
        LDA #RED            ; vermilion Torii gates, pagoda roofs, brazier core
        STA VIC+$23
        LDA #<irq_mid
        STA $0314
        LDA #>irq_mid
        STA $0315
        LDA #138
        STA VIC+$12
        JMP $EA81

irq_mid:
        CLD
        LDA #1
        STA VIC+$19
        LDA mid_d021
        STA VIC+$21
        LDA ground_split    ; on title / ready screens skip the ground split
        BEQ im_to_bottom
        LDA #<irq_ground
        STA $0314
        LDA #>irq_ground
        STA $0315
        LDA #218            ; last scanline of row 20, just above the trail surface
        STA VIC+$12
        JMP $EA81
im_to_bottom:
        LDA #<irq_bottom
        STA $0314
        LDA #>irq_bottom
        STA $0315
        LDA #251
        STA VIC+$12
        JMP $EA81

irq_ground:
        CLD                 ; store colours FIRST, before the trail surface starts
        LDA #BLACK          ; deep pit chasms & crisp soil shadow
        STA VIC+$21
        LDA #BROWN          ; sculpted earth beneath mossy green grass
        STA VIC+$22
        LDA #LIGHT_BLUE     ; shimmering koi river water
        STA VIC+$23
        LDA #1
        STA VIC+$19
        LDA #<irq_bottom
        STA $0314
        LDA #>irq_bottom
        STA $0315
        LDA #251
        STA VIC+$12
        JMP $EA81

irq_bottom:
        CLD                 ; SFX_UPDATE's ADC must add in binary
        LDA #1
        STA VIC+$19
        LDA #%00001000      ; fixed hires 40-column status bar, no scroll
        STA VIC+$16
        LDA #BLACK
        STA VIC+$21
        INC frame_count
        JSR music_update
        JSR sfx_update
        LDA #<irq_top
        STA $0314
        LDA #>irq_top
        STA $0315
        LDA #66
        STA VIC+$12
        JMP $EA81

wait_frame:
        LDA frame_count
wf_wait:
        CMP frame_count
        BEQ wf_wait
        RTS

wait_frames:
        STA counter
wfs_loop:
        JSR wait_frame
        JSR update_sprites
        DEC counter
        BNE wfs_loop
        RTS

read_joystick:
        LDA JOYSTICK
        EOR #$FF
        AND #%00011111
        STA joy
        RTS

fire_pressed:
        JSR read_joystick
        AND #JOY_FIRE
        BNE fp_down
        LDA #1
        STA fire_armed
        CLC
        RTS
fp_down:
        LDA fire_armed
        CMP #1
        LDA #0
        STA fire_armed
        RTS

; Copy all 8 sprite shadow tables to the VIC-II, packing X bit 8 into $D010.
update_sprites:
        LDA #0
        STA tmp
        LDX #7
        LDY #14
us_loop:
        LDA SPR_XLO,X
        STA VIC,Y
        LDA SPR_Y,X
        STA VIC+1,Y
        LDA SPR_XHI,X
        LSR
        ROL tmp
        LDA SPR_PTR,X
        STA SPRITE_PTRS,X
        LDA SPR_COL,X
        STA VIC+$27,X
        DEY
        DEY
        DEX
        BPL us_loop
        LDA tmp
        STA VIC+$10
        LDA SPR_ON
        STA VIC+$15
        RTS

; == On-demand sprite mirroring (Karaja hero) ==
; All 7 poses of the 1x2 Karaja hero are stored facing right ($2C00-$2F7F).
; BUILD_MIRROR_LUT precomputes a 256-byte table that reverses the four 2-bit
; multicolour pixels of any byte. When Shigeru faces left, MIRROR_HERO flips
; only his current top & bottom sprites (126 bytes) into HERO_L_BUF ($2F80).
build_mirror_lut:
        LDX #0
bml_byte:
        STX tmp
        LDA #0
        STA tmp2
        LDY #4
bml_pair:
        LDA tmp
        AND #3
        ASL tmp2
        ASL tmp2
        ORA tmp2
        STA tmp2
        LSR tmp
        LSR tmp
        DEY
        BNE bml_pair
        LDA tmp2
        STA MIRROR_LUT,X
        INX
        BNE bml_byte
        RTS

; Mirror Karaja hero pose A (0..6) into HERO_L_BUF ($2F80-$2FFF).
mirror_hero:
        STA HERO_LAST_L
        ASL                 ; pose * 128 bytes = high offset (pose >> 1), low $00 or $80
        ASL
        ASL
        ASL
        ASL
        ASL
        ASL
        STA src             ; low byte ($00 or $80)
        LDA HERO_LAST_L
        LSR
        CLC
        ADC #>SPRITE_DATA
        STA src+1
        LDA #<HERO_L_BUF
        STA dst
        LDA #>HERO_L_BUF
        STA dst+1
        JSR mirror_one_sprite
        ; Second sprite (bottom half) is +64 bytes in both src and dst
        LDA src
        CLC
        ADC #64
        STA src
        LDA dst
        CLC
        ADC #64
        STA dst
        ; fall through to mirror_one_sprite

mirror_one_sprite:
        LDY #0
mos_row:
        LDA (src),Y         ; left byte -> right byte
        TAX
        LDA MIRROR_LUT,X
        INY
        INY
        STA (dst),Y
        DEY
        LDA (src),Y         ; middle byte -> middle byte
        TAX
        LDA MIRROR_LUT,X
        STA (dst),Y
        INY
        LDA (src),Y         ; right byte -> left byte
        TAX
        LDA MIRROR_LUT,X
        DEY
        DEY
        STA (dst),Y
        INY
        INY
        INY
        CPY #63
        BNE mos_row
        RTS

; ---------------------------------------------------------------------------
; THE TITLE SCREEN
; ---------------------------------------------------------------------------
title_screen:
        JSR clear_screen
        LDA #START_LIVES
        STA lives
        LDA #0
        STA fire_armed
        STA xscroll
        STA SPR_ON
        STA relics
        STA level
        STA ground_split
        LDA #<STAGE_TIME
        STA time_lo
        LDA #>STAGE_TIME
        STA time_hi
        LDA #%00001000
        STA top_d016
        LDA #BLACK
        STA top_d021
        STA mid_d021
        LDA #<title_text
        LDX #>title_text
        JSR print_list
        JSR show_status
        LDX #hiscore+2
        LDY #40+21
        LDA #3
        JSR print_bcd
        ; Cast showcase: Karaja runner (sprites 0-1), rolling log (2), snapping kappa (3)
        LDA #WHITE
        STA SPR_COL+S_HERO_T
        STA SPR_COL+S_HERO_B
        LDA #ORANGE
        STA SPR_COL+S_OBS
        LDA #LIGHT_GREEN
        STA SPR_COL+S_OBS+1
        LDA #24+18*8        ; Karaja hero sprinting at top-centre
        STA SPR_XLO+S_HERO_T
        STA SPR_XLO+S_HERO_B
        LDA #50+6*8-4
        STA SPR_Y+S_HERO_T
        LDA #50+6*8+17
        STA SPR_Y+S_HERO_B
        LDA #24+4*8         ; rolling cedar log on the left
        STA SPR_XLO+S_OBS
        LDA #50+15*8
        STA SPR_Y+S_OBS
        LDA #<(24+33*8)     ; snapping river kappa on the right
        STA SPR_XLO+S_OBS+1
        LDA #50+15*8
        STA SPR_Y+S_OBS+1
        LDA #0
        STA SPR_XHI+S_HERO_T
        STA SPR_XHI+S_HERO_B
        STA SPR_XHI+S_OBS
        LDA #>(24+32*8)
        STA SPR_XHI+S_OBS+1
        LDA #%00001111      ; hero (0-1) + log (2) + kappa (3)
        STA SPR_ON
        JSR start_music
ts_loop:
        JSR wait_frame
        JSR update_sprites
        ; Karaja hero 4-phase sprint cycle
        LDA frame_count
        LSR
        LSR
        AND #3
        TAX
        LDA run_poses,X
        ASL
        CLC
        ADC #HERO_SHAPES
        STA SPR_PTR+S_HERO_T
        ADC #1
        STA SPR_PTR+S_HERO_B
        ; Cedar log rolls
        LDA frame_count
        LSR
        LSR
        LSR
        AND #1
        CLC
        ADC #P_LOG1
        STA SPR_PTR+S_OBS
        ; River kappa alternates safe shell -> warning -> snapping jaws
        LDA frame_count
        AND #$7F
        CMP #80
        BCC ts_kap_shut
        CMP #96
        BCC ts_kap_warn
        LDA #P_KAPPA_OPEN
        BNE ts_kap_set
ts_kap_warn:
        LDA #P_KAPPA_WARN
        BNE ts_kap_set
ts_kap_shut:
        LDA #P_KAPPA_SHUT
ts_kap_set:
        STA SPR_PTR+S_OBS+1
        JSR fire_pressed
        BCC ts_loop
        JMP silence_music

; ---------------------------------------------------------------------------
; THE GAME
; ---------------------------------------------------------------------------
play_game:
        LDA #0
        STA score
        STA score+1
        STA score+2
        STA relics
        STA level
        LDA #START_LIVES
        STA lives
pg_level:
        JSR start_level
        LDA #0
        STA checkpoint
pg_life:
        JSR restart

; == The main loop ==
; One pass per frame: apply smooth scrolling in the border first, update the
; VIC-II sprites, animate water & fire characters, then run Shigeru, ropes,
; obstacles, clock and camera.
pg_loop:
        JSR wait_frame
        JSR apply_scroll
        JSR update_sprites
        JSR animate_tiles
        JSR read_joystick
        JSR update_rope
        JSR move_hero
        JSR move_obstacles
        JSR check_obstacles
        JSR update_spark
        JSR tick_clock
        JSR follow_camera
        JSR new_column
        JSR place_sprites
        LDA hero_state
        BEQ pg_loop
        DEC state_timer
        BNE pg_loop
        LDA hero_state
        CMP #2
        BEQ pg_next_level
        DEC lives
        BEQ pg_over
        JMP pg_life
pg_next_level:
        INC level
        LDA level
        CMP #NUM_LEVELS
        BCC pg_level
        LDA #0              ; after Fuji Sunset, loop back to Kyoto Grove
        STA level
        JMP pg_level
pg_over:
        JSR show_status     ; no lives left (drawn while the trail is still up)
        LDA #0
        STA SPR_ON
        STA ground_split
        JSR silence_music
        JSR clear_field
        LDA #<over_text
        LDX #>over_text
        JSR print
        JSR update_hiscore
        LDA #40
        JSR wait_frames
        LDA #0
        STA fire_armed
        LDA #110
        STA counter
pg_over_wait:
        JSR wait_frame
        JSR fire_pressed
        BCS pg_over_done
        DEC counter
        BNE pg_over_wait
pg_over_done:
        RTS

; Load stage colours, name & ASCII map, then play the calm stage-start tune.
start_level:
        LDA #0
        STA SPR_ON
        STA ground_split
        STA xscroll
        JSR update_sprites
        JSR silence_music
        JSR clear_screen
        LDA #<STAGE_TIME
        STA time_lo
        LDA #>STAGE_TIME
        STA time_hi
        LDA #50
        STA second
        LDA #%00001000
        STA top_d016
        LDA #BLACK
        STA top_d021
        STA mid_d021
        LDA level
        ASL
        TAX
        LDA level_list,X
        STA src
        LDA level_list+1,X
        STA src+1
        LDY #0              ; 2-byte header: upper sky, lower sky
        LDA (src),Y
        STA stage_sky_hi
        INY
        LDA (src),Y
        STA stage_sky_lo
        LDA src
        CLC
        ADC #2
        STA src
        BCC sl_name
        INC src+1
sl_name:
        LDY #0              ; copy stage title for GET READY card & row 1 HUD
        LDA #32
sl_hud_clr:
        STA hud_stage_buf,Y
        INY
        CPY #16
        BNE sl_hud_clr
        LDY #0
sl_name_copy:
        LDA (src),Y
        STA ready_name+3,Y
        BEQ sl_name_done
        STA hud_stage_buf,Y
        INY
        BNE sl_name_copy
sl_name_done:
        STY tmp
        LDA #40
        SEC
        SBC tmp
        LSR
        STA ready_name+1    ; centre on the 40-column screen
        INY
        TYA
        CLC
        ADC src
        STA src
        BCC sl_map
        INC src+1
sl_map:
        JSR decode_map
        JSR show_status
        LDA level
        CLC
        ADC #'1'
        STA ready_text+9
        LDA #<ready_text
        LDX #>ready_text
        JSR print
        LDA #<ready_name
        LDX #>ready_name
        JSR print
        JSR start_jingle    ; calm 83 BPM start tune with smooth fade-out
        LDA #134
        JSR wait_frames
        JMP silence_music

; Decode the 4 strips of 32x10 ASCII trail text into LEVEL_MAP ($5000).
decode_map:
        LDA #0
        STA check_col
        STA spawn_count
        STA rope_count
        STA counter
        LDA #255
        STA flag_col
dm_strip:
        LDA #0
        STA tmp3
dm_row:
        LDX tmp3
        LDA map_row_lo,X
        STA mptr
        LDA map_row_hi,X
        STA mptr+1
        LDA counter
        ASL
        ASL
        ASL
        ASL
        ASL                 ; strip * 32
        STA tmp2
        CLC
        ADC mptr
        STA mptr
        LDY #0
dm_col:
        LDA (src),Y
        JSR decode_tile
        STA (mptr),Y
        INY
        CPY #32
        BNE dm_col
        LDA src
        CLC
        ADC #32
        STA src
        BCC dm_next_row
        INC src+1
dm_next_row:
        INC tmp3
        LDA tmp3
        CMP #MAP_H
        BNE dm_row
        INC counter
        LDA counter
        CMP #4
        BNE dm_strip
        RTS

; Table-driven tile decoder: A = ASCII map symbol, tmp2+Y = col, tmp3 = row.
decode_tile:
        LDX #0
dt_find:
        CMP tile_letters,X
        BEQ dt_found
        INX
        CPX #NUM_MAP_CHARS
        BNE dt_find
        LDA #TILE_SKY
        RTS
dt_found:
        CPX #17             ; special markers start at index 17
        BCS dt_special
        LDA tile_codes,X
        CMP #TILE_TORII_T
        BNE dt_done
        TYA
        CLC
        ADC tmp2
        STA flag_col
        LDA #TILE_TORII_T
dt_done:
        RTS
dt_special:
        CPX #17             ; P: Shigeru start
        BEQ dt_start
        CPX #18             ; X: mid-stage checkpoint lantern
        BEQ dt_check
        CPX #19             ; V: swinging bamboo temple rope
        BEQ dt_rope
        CPX #20             ; O: rolling cedar log spawner
        BEQ dt_log
        CPX #21             ; K: snapping river kappa (sits in water!)
        BEQ dt_kappa
        ; index 22 = S: patrolling oni-spider
        LDA #OBS_SPIDER
        JSR add_spawn
        LDA #TILE_SKY
        RTS
dt_log:
        LDA #OBS_LOG
        JSR add_spawn
        LDA #TILE_SKY
        RTS
dt_kappa:
        LDA #OBS_KAPPA
        JSR add_spawn
        LDA #TILE_WATER     ; kappas float in the koi river!
        RTS
dt_rope:
        LDX rope_count
        CPX #8
        BCS dt_rope_tile
        TYA
        CLC
        ADC tmp2
        STA ROPE_COL,X
        INC rope_count
dt_rope_tile:
        LDA #TILE_BRANCH
        RTS
dt_start:
        TYA
        CLC
        ADC tmp2
        STA start_col
        LDA #TILE_SKY
        RTS
dt_check:
        TYA
        CLC
        ADC tmp2
        STA check_col
        LDA #TILE_LANTERN
        RTS

; Record an obstacle spawn (kind in A) at column tmp2+Y, row tmp3.
add_spawn:
        LDX spawn_count
        CPX #40
        BCS as_full
        STA SPAWN_KIND,X
        TYA
        CLC
        ADC tmp2
        STA SPAWN_COL,X
        LDA tmp3
        STA SPAWN_ROW,X
        INC spawn_count
as_full:
        RTS

; Start (or restart) at the trailhead or checkpoint lantern.
restart:
        LDA #0
        STA SPR_ON
        STA hero_state
        STA vy_lo
        STA vy_hi
        STA on_ground
        STA on_rope
        STA rope_cd
        STA vault_t
        STA coyote
        STA jump_buf
        STA facing
        STA hero_pose
        STA shift_due
        STA column_due
        STA spark_timer
        STA xscroll
        STA xscroll_next
        STA rope_active
        LDX #MAX_OBS-1
rs_obs:
        STA OBS_KIND,X
        DEX
        BPL rs_obs
        LDX #39
rs_spawns:
        STA SPAWN_USED,X
        DEX
        BPL rs_spawns
        LDA time_lo         ; out of time: the next try gets a full clock
        ORA time_hi
        BNE rs_clock
        LDA #<STAGE_TIME
        STA time_lo
        LDA #>STAGE_TIME
        STA time_hi
        LDA #50
        STA second
rs_clock:
        JSR update_sprites
        LDA start_col
        LDX checkpoint
        BEQ rs_col
        LDA check_col
rs_col:
        STA tmp             ; Shigeru's starting tile column
        ASL                 ; camera starts 4 characters left of Shigeru
        SEC
        SBC #4
        BCS rs_cam
        LDA #0
rs_cam:
        CMP #MAX_CAM
        BCC rs_cam_ok
        LDA #MAX_CAM
rs_cam_ok:
        STA cam_char
        ASL                 ; cam_x = cam_char * 8
        STA cam_x
        LDA #0
        ROL
        STA cam_x+1
        ASL cam_x
        ROL cam_x+1
        ASL cam_x
        ROL cam_x+1
        LDA tmp             ; px = col * 16
        JSR mul16_a
        LDA tmp
        STA px
        LDA tmp2
        STA px+1
        LDA #GROUND_Y-HERO_FEET ; feet planted cleanly on the mossy trail (Y=180)
        STA py
        LDA #0
        STA py_frac
        LDA #1
        STA on_ground
        LDA #WHITE
        STA SPR_COL+S_HERO_T
        STA SPR_COL+S_HERO_B
        LDA #YELLOW
        STA SPR_COL+S_ROPE
        STA SPR_COL+S_SPARK
        LDA #1
        STA ground_split    ; enable row-1 HUD & line-218 ground palette split
        JSR color_field
        JSR show_status
        JSR draw_screen
        LDA stage_sky_hi
        STA top_d021
        LDA stage_sky_lo
        STA mid_d021
        LDA #%00010000      ; multicolour, 38 columns (hides scrolling edges)
        STA top_d016
        JSR place_sprites
        JMP update_sprites

; == Continuous smooth scrolling ==
; Bits 0-2 of $D016 slide the screen 0-7 pixels left. Whenever XSCROLL wraps
; past 0, SHIFT_SCREEN shifts rows 5-24 one character left in an unrolled
; loop while the beam is in the border, and NEW_COLUMN draws the freshly
; revealed column on the right and wakes any obstacles waiting there.
apply_scroll:
        LDA xscroll_next
        STA xscroll
        LDA shift_due
        BEQ as_done
        JSR shift_screen
        INC cam_char
        LDA #0
        STA shift_due
        LDA #1
        STA column_due
as_done:
        RTS

; Unrolled shift of rows 5-24 left by one character (~7,300 cycles in border).
shift_screen:
        LDX #0
ss_loop:
        LDA SCREEN+5*40+1,X
        STA SCREEN+5*40,X
        LDA SCREEN+6*40+1,X
        STA SCREEN+6*40,X
        LDA SCREEN+7*40+1,X
        STA SCREEN+7*40,X
        LDA SCREEN+8*40+1,X
        STA SCREEN+8*40,X
        LDA SCREEN+9*40+1,X
        STA SCREEN+9*40,X
        LDA SCREEN+10*40+1,X
        STA SCREEN+10*40,X
        LDA SCREEN+11*40+1,X
        STA SCREEN+11*40,X
        LDA SCREEN+12*40+1,X
        STA SCREEN+12*40,X
        LDA SCREEN+13*40+1,X
        STA SCREEN+13*40,X
        LDA SCREEN+14*40+1,X
        STA SCREEN+14*40,X
        LDA SCREEN+15*40+1,X
        STA SCREEN+15*40,X
        LDA SCREEN+16*40+1,X
        STA SCREEN+16*40,X
        LDA SCREEN+17*40+1,X
        STA SCREEN+17*40,X
        LDA SCREEN+18*40+1,X
        STA SCREEN+18*40,X
        LDA SCREEN+19*40+1,X
        STA SCREEN+19*40,X
        LDA SCREEN+20*40+1,X
        STA SCREEN+20*40,X
        LDA SCREEN+21*40+1,X
        STA SCREEN+21*40,X
        LDA SCREEN+22*40+1,X
        STA SCREEN+22*40,X
        LDA SCREEN+23*40+1,X
        STA SCREEN+23*40,X
        LDA SCREEN+24*40+1,X
        STA SCREEN+24*40,X
        INX
        CPX #39
        BNE ss_loop
        RTS

; Smooth camera follow: once Shigeru passes screen X 124, scroll forward
; continuously so the upcoming trail and hazards always stay in clear view.
follow_camera:
        LDA hero_state
        BNE fc_done
        LDA px
        SEC
        SBC cam_x
        STA tmp
        LDA px+1
        SBC cam_x+1
        BNE fc_move
        LDA tmp
        CMP #124
        BCC fc_done
fc_move:
        LDA cam_char
        CMP #MAX_CAM
        BCS fc_done
        LDA cam_x
        CLC
        ADC #RUN_SPEED
        STA cam_x
        BCC fc_fine
        INC cam_x+1
fc_fine:
        LDA xscroll
        SEC
        SBC #RUN_SPEED
        BCS fc_set
        ADC #8
        LDX #1
        STX shift_due
fc_set:
        STA xscroll_next
fc_done:
        RTS

new_column:
        LDA column_due
        BEQ nc_done
        LDA #0
        STA column_due
        LDA cam_char
        CLC
        ADC #39
        PHA
        LDY #39
        JSR draw_column
        PLA
        LSR
        JMP wake_obstacles
nc_done:
        RTS

draw_screen:
        LDA #0
        STA counter
ds_col:
        LDA cam_char
        CLC
        ADC counter
        LDY counter
        JSR draw_column
        LDA cam_char
        CLC
        ADC counter
        LSR
        JSR wake_obstacles
        INC counter
        LDA counter
        CMP #40
        BNE ds_col
        RTS

; Draw world character column A into screen column Y (left or right half of tiles).
draw_column:
        STY tmp
        LSR
        STA tmp2
        LDA #TILE_CHARS
        ADC #0
        STA tmp3
        LDX #0
dc_row:
        LDA map_row_lo,X
        STA mptr
        LDA map_row_hi,X
        STA mptr+1
        LDY tmp2
        LDA (mptr),Y
        ASL
        ASL
        CLC
        ADC tmp3
        STA counter_save
        LDA field_lo,X
        STA ptr
        LDA field_hi,X
        STA ptr+1
        LDY tmp
        LDA counter_save
        STA (ptr),Y
        TYA
        CLC
        ADC #40
        TAY
        LDA counter_save
        CLC
        ADC #2
        STA (ptr),Y
        INX
        CPX #MAP_H
        BNE dc_row
        RTS

redraw_tile:
        ASL
        PHA
        JSR rt_draw
        PLA
        CLC
        ADC #1
rt_draw:
        PHA
        SEC
        SBC cam_char
        BCC rt_off
        CMP #40
        BCS rt_off
        TAY
        PLA
        JMP draw_column
rt_off:
        PLA
        RTS

; Set static three-band colour RAM once per stage (zero cost while scrolling):
;   rows 0-1   (0..79)    WHITE         fixed hires status bar
;   rows 2-10  (80..439)  WHITE+MULTI   clouds, moon & snow-capped Mt. Fuji
;   rows 11-20 (440..839) YELLOW+MULTI  relics, flames, bamboo, pagoda trim
;   rows 21-24 (840..999) GREEN+MULTI   mossy grass trail & riverbanks
color_field:
        LDX #79
cf_status:
        LDA #WHITE
        STA COLORS,X
        DEX
        BPL cf_status
        LDA #WHITE+MULTI    ; rows 2-10: 360 bytes (80..439)
        LDX #0
cf_sky1:
        STA COLORS+80,X
        INX
        BNE cf_sky1
        LDX #104
cf_sky2:
        STA COLORS+335,X
        DEX
        BNE cf_sky2
        LDA #YELLOW+MULTI   ; rows 11-20: 400 bytes (440..839)
        LDX #0
cf_mid1:
        STA COLORS+440,X
        INX
        BNE cf_mid1
        LDX #144
cf_mid2:
        STA COLORS+695,X
        DEX
        BNE cf_mid2
        LDA #GREEN+MULTI    ; rows 21-24: 160 bytes (840..999)
        LDX #160
cf_ground:
        STA COLORS+839,X
        DEX
        BNE cf_ground
        RTS

; == Living scenery by character redefinition ==
; Every 8 frames, copy 32 bytes into CHARSET for TILE_WATER and TILE_FIRE so
; every koi river and temple brazier on the screen shimmers together at once.
animate_tiles:
        LDA frame_count
        AND #7
        BNE at_done
        LDA frame_count
        AND #8
        BNE at_frame1
        LDX #31
at_f0:
        LDA water_anim_0,X
        STA CHARSET+(TILE_CHARS+TILE_WATER*4)*8,X
        LDA fire_anim_0,X
        STA CHARSET+(TILE_CHARS+TILE_FIRE*4)*8,X
        DEX
        BPL at_f0
        RTS
at_frame1:
        LDX #31
at_f1:
        LDA water_anim_1,X
        STA CHARSET+(TILE_CHARS+TILE_WATER*4)*8,X
        LDA fire_anim_1,X
        STA CHARSET+(TILE_CHARS+TILE_FIRE*4)*8,X
        DEX
        BPL at_f1
at_done:
        RTS

; ---------------------------------------------------------------------------
; MAP PROBES
; ---------------------------------------------------------------------------
; Return the tile at world X (t_x) and sprite Y (A).
tile_at:
        LDX t_x+1
        CPX #MAP_W/16       ; past 2048 px (or negative): solid wall
        BCS ta_wall
        SEC
        SBC #FIELD_Y
        BCC ta_sky
        CMP #MAP_H*16
        BCS ta_sky
        LSR
        LSR
        LSR
        LSR                 ; tile row = (Y - FIELD_Y) / 16
        TAX
        LDA map_row_lo,X
        STA mptr
        LDA map_row_hi,X
        STA mptr+1
        LDA t_x+1           ; tile col = t_x / 16
        ASL
        ASL
        ASL
        ASL
        STA tmp
        LDA t_x
        LSR
        LSR
        LSR
        LSR
        ORA tmp
        TAY
        LDA (mptr),Y
        RTS
ta_sky:
        LDA #TILE_SKY
        RTS
ta_wall:
        LDA #TILE_EARTH
        RTS

; Probe tile at (px + X, py + A). Carry set if tile is full solid (grass/earth).
probe:
        CLC
        ADC py
        PHA
        TXA
        CLC
        ADC px
        STA t_x
        LDA px+1
        ADC #0
        STA t_x+1
        PLA
        JSR tile_at
        TAX
        LDA tile_solid,X    ; 1 = full solid, 2 = one-way pagoda roof
        CMP #1
        BEQ pr_solid
        CLC
        TXA
        RTS
pr_solid:
        SEC
        TXA
        RTS

; Check if tile A supports landing from above (full solid OR pagoda roof).
; Carry set if standable.
is_floor_tile:
        TAX
        LDA tile_solid,X
        CMP #1              ; 1 (ground) or 2 (roof) both set carry
        TXA
        RTS

; ---------------------------------------------------------------------------
; == Swinging bamboo temple ropes ==
; A 16-entry symmetric sine table (ROPE_FRAME_TAB) swings the single active
; expanded rope sprite (S_ROPE, 48x42) smoothly across wide koi rivers.
; ROPE_TIP_DX and ROPE_TIP_DY give the exact pixel position of the bottom
; hand-knot for each of the 7 angles so Shigeru's hands lock right onto it.
; ---------------------------------------------------------------------------
update_rope:
        INC rope_tick
        LDA rope_tick
        AND #63
        STA rope_tick
        LSR
        LSR
        TAX
        LDA rope_frame_tab,X
        STA tmp3            ; current rope angle index (0..6)
        LDA #0
        STA rope_active
        LDX rope_count
        BEQ ur_done
ur_loop:
        DEX
        ; Rope sprite left world X = (ROPE_COL - 1) * 16 (centred under beam)
        LDA ROPE_COL,X
        SEC
        SBC #1
        JSR mul16_a
        ; Screen X relative to cam_x: visible if -24..327
        LDA tmp
        SEC
        SBC cam_x
        STA t_x
        LDA tmp2
        SBC cam_x+1
        STA t_x+1
        BPL ur_left_ok
        CMP #$FF            ; partly off the left edge: X down to -24 still shows
        BNE ur_next
        LDA t_x
        CMP #256-24
        BCS ur_visible
        BCC ur_next
ur_left_ok:
        BNE ur_hi_chk
        JMP ur_visible
ur_hi_chk:
        CMP #1
        BNE ur_next
        LDA t_x
        CMP #72             ; 256 + 72 = 328 -> still on screen
        BCS ur_next
ur_visible:
        LDA #1
        STA rope_active
        LDA tmp             ; save rope sprite world X & tip coordinates
        STA rope_world_lo
        LDA tmp2
        STA rope_world_hi
        LDY tmp3
        LDA tmp
        CLC
        ADC rope_tip_dx,Y
        STA rope_tip_x
        LDA tmp2
        ADC #0
        STA rope_tip_x+1
        LDA #ROPE_Y
        CLC
        ADC rope_tip_dy,Y
        STA rope_tip_y
        LDA #P_ROPE0
        CLC
        ADC tmp3
        STA SPR_PTR+S_ROPE
        RTS
ur_next:
        TXA
        BNE ur_loop
ur_done:
        RTS

; ---------------------------------------------------------------------------
; == Shigeru (the Karaja runner): movement, fixed-point jump & rope swing ==
; ---------------------------------------------------------------------------
move_hero:
        LDA hero_state
        BEQ mh_play
        CMP #1
        BNE mh_done
        JMP hurt_fall
mh_done:
        RTS
mh_play:
        ; Update jump-button buffer (fresh press of Up or Fire)
        LDA joy
        AND #JOY_UP+JOY_FIRE
        BNE mh_jdown
        LDA #1
        STA jump_armed
        JMP mh_jtick
mh_jdown:
        LDA jump_armed
        BEQ mh_jtick
        LDA #0
        STA jump_armed
        LDA #JUMP_BUFFER
        STA jump_buf
        BNE mh_chk_cd
mh_jtick:
        LDA jump_buf
        BEQ mh_chk_cd
        DEC jump_buf
mh_chk_cd:
        LDA rope_cd
        BEQ mh_chk_rope
        DEC rope_cd
mh_chk_rope:
        LDA on_rope
        BEQ mh_free
        JMP hero_on_rope

mh_free:
        ; Horizontal movement: joystick or brief rope-vault carry momentum
        LDA #0
        STA counter         ; nonzero if running this frame
        LDA vault_t
        BEQ mh_joy_x
        DEC vault_t
        LDA joy
        AND #JOY_LEFT+JOY_RIGHT
        BNE mh_joy_x        ; steering overrides vault carry immediately
        LDA vault_dir
        BMI mh_go_left
        JMP mh_go_right
mh_joy_x:
        LDA joy
        AND #JOY_LEFT
        BNE mh_go_left
        LDA joy
        AND #JOY_RIGHT
        BNE mh_go_right
        JMP mh_vertical

mh_go_left:
        LDA #1
        STA facing
        LDA px              ; stay inside the left screen edge
        SEC
        SBC cam_x
        TAX
        LDA px+1
        SBC cam_x+1
        BNE mh_l_ok
        CPX #RUN_SPEED+2
        BCC mh_vertical
mh_l_ok:
        LDX #5-RUN_SPEED
        JSR side_blocked
        BCS mh_vertical
        LDA px
        SEC
        SBC #RUN_SPEED
        STA px
        BCS mh_ran
        DEC px+1
        JMP mh_ran

mh_go_right:
        LDA #0
        STA facing
        LDX #18+RUN_SPEED
        JSR side_blocked
        BCS mh_vertical
        LDA px
        CLC
        ADC #RUN_SPEED
        STA px
        BCC mh_ran
        INC px+1
mh_ran:
        INC counter

mh_vertical:
        LDA on_ground
        BEQ mh_coy_dec
        LDA #COYOTE_FRAMES
        STA coyote
        BNE mh_try_jump
mh_coy_dec:
        LDA coyote
        BEQ mh_try_jump
        DEC coyote
mh_try_jump:
        LDA jump_buf
        BEQ mh_no_jump
        LDA coyote
        BEQ mh_no_jump
        LDA #0
        STA jump_buf
        STA coyote
        STA on_ground
        STA vault_t
        LDA #<JUMP_SPEED
        STA vy_lo
        LDA #>JUMP_SPEED
        STA vy_hi
        LDA #SFX_JUMP
        LDX #2
        JSR sfx_play
        JMP mh_air

mh_no_jump:
        LDA on_ground
        BEQ mh_air
        ; Still supported by solid ground, a pagoda bridge, or a closed kappa?
        JSR hero_has_floor
        BCS mh_on_floor
        LDA #0
        STA on_ground
        STA vy_lo
        STA vy_hi
        JMP mh_air
mh_on_floor:
        JMP mh_post_move

; == Fixed-point 8.8 jumping physics ==
; Vertical position (py, py_frac) and velocity (vy_hi, vy_lo) use 8.8 fixed
; point: whole pixels in the high byte, 1/256ths in the low byte. Every frame
; GRAVITY ($0038) adds to velocity and velocity adds to height, giving smooth
; arcs without floating-point math. Releasing jump early adds FAST_FALL for
; crisp short hops over braziers and rolling logs.
mh_air:
        LDA vy_lo
        CLC
        ADC #<GRAVITY
        STA vy_lo
        LDA vy_hi
        ADC #>GRAVITY
        STA vy_hi
        BPL mh_cap
        LDA vault_t         ; rope vault always completes a full graceful arc!
        BNE mh_move_y
        LDA joy             ; let go of jump early -> crisper short hop
        AND #JOY_UP+JOY_FIRE
        BNE mh_move_y
        LDA vy_lo
        CLC
        ADC #<FAST_FALL
        STA vy_lo
        LDA vy_hi
        ADC #>FAST_FALL
        STA vy_hi
        JMP mh_move_y
mh_cap:
        CMP #MAX_FALL
        BCC mh_move_y
        LDA #MAX_FALL
        STA vy_hi
        LDA #0
        STA vy_lo
mh_move_y:
        LDA py_frac
        CLC
        ADC vy_lo
        STA py_frac
        LDA py
        ADC vy_hi
        STA py
        ; Can we grab the swinging temple rope in mid-air?
        JSR try_grab_rope
        BCS mh_done_grab
        LDA vy_hi
        BMI mh_check_ceiling
        ; Falling: check tile floor (ground OR one-way pagoda roof top!)
        LDA py
        CLC
        ADC #HERO_FEET-FIELD_Y
        AND #$0F
        CMP #9              ; only snap to one-way roofs near their top edge
        BCS mh_fall_void
        LDX #7
        LDA #HERO_FEET
        JSR probe
        JSR is_floor_tile
        BCS mh_land
        LDX #16
        LDA #HERO_FEET
        JSR probe
        JSR is_floor_tile
        BCS mh_land
mh_fall_void:
        ; Check if we fell into a deep bamboo pit
        LDA py
        CMP #FIELD_END-24
        BCC mh_post_move
        JMP hero_hurt
mh_land:
        LDA py              ; snap feet flush onto tile top:
        CLC                 ; ((py + HERO_FEET - FIELD_Y) & $F0) + FIELD_Y - HERO_FEET
        ADC #HERO_FEET-FIELD_Y
        AND #%11110000
        CLC
        ADC #FIELD_Y-HERO_FEET
        STA py
        LDA #0
        STA py_frac
        STA vy_lo
        STA vy_hi
        STA vault_t
        LDA #1
        STA on_ground
        JMP mh_post_move
mh_check_ceiling:
        ; Keep Shigeru safely below the status bar
        LDA py
        CMP #FIELD_Y-16
        BCS mh_post_move
        LDA #FIELD_Y-16
        STA py
        LDA #0
        STA vy_lo
        STA vy_hi
mh_post_move:
        JSR choose_hero_pose
        JSR check_terrain_and_relics
mh_done_grab:
        RTS

; Swinging on the bamboo temple rope! Hands lock onto (rope_tip_x, rope_tip_y).
hero_on_rope:
        LDA rope_active
        BEQ hor_drop
        LDA rope_tip_x
        SEC
        SBC #12             ; centre Karaja hero's hands on the rope knot
        STA px
        LDA rope_tip_x+1
        SBC #0
        STA px+1
        LDA rope_tip_y
        SEC
        SBC #2
        STA py
        LDA #POSE_SWING
        STA hero_pose
        ; Down drops straight off; Up/Fire vaults forward onto the far bank!
        LDA joy
        AND #JOY_DOWN
        BNE hor_drop
        LDA jump_buf
        BEQ hor_stay
        LDA #0
        STA jump_buf
        STA on_rope
        STA on_ground
        LDA #18             ; cooldown prevents immediately re-grabbing same rope
        STA rope_cd
        LDA #<VAULT_SPEED
        STA vy_lo
        LDA #>VAULT_SPEED
        STA vy_hi
        LDA py              ; lift feet cleanly above the river on release
        SEC
        SBC #6
        STA py
        LDA #16             ; smooth forward vault carry across the riverbank
        STA vault_t
        LDA joy
        AND #JOY_LEFT
        BEQ hor_v_right
        LDA #256-RUN_SPEED
        STA vault_dir
        LDA #1
        STA facing
        JMP hor_v_sfx
hor_v_right:
        LDA #RUN_SPEED
        STA vault_dir
        LDA #0
        STA facing
hor_v_sfx:
        LDA #SFX_JUMP
        LDX #2
        JMP sfx_play
hor_stay:
        JMP check_terrain_and_relics
hor_drop:
        LDA #0
        STA on_rope
        STA vy_lo
        STA vy_hi
        LDA #18
        STA rope_cd
        RTS

; Grab the swinging temple rope when airborne anywhere across its lower swing!
try_grab_rope:
        LDA rope_active
        BEQ tgr_no
        LDA rope_cd
        BNE tgr_no
        LDA rope_world_lo   ; a rope leaving the screen is out of reach
        CMP cam_x
        LDA rope_world_hi
        SBC cam_x+1
        BCC tgr_no
        ; Horizontal distance |(px + 12) - rope_tip_x| < 18
        LDA px
        CLC
        ADC #12
        STA tmp
        LDA px+1
        ADC #0
        STA tmp2
        LDA tmp
        SEC
        SBC rope_tip_x
        STA tmp
        LDA tmp2
        SBC rope_tip_x+1
        STA tmp2
        LDA tmp
        CLC
        ADC #18
        STA tmp
        LDA tmp2
        ADC #0
        BNE tgr_no
        LDA tmp
        CMP #36
        BCS tgr_no
        ; Vertical window: hero grabs anywhere along the lower half of the rope
        LDA py
        CMP #ROPE_Y-16
        BCC tgr_no
        CMP #ROPE_Y+46
        BCS tgr_no
        ; Grabbed!
        LDA #1
        STA on_rope
        LDA #0
        STA on_ground
        STA vy_lo
        STA vy_hi
        STA jump_buf
        STA vault_t
        LDA #POSE_SWING
        STA hero_pose
        LDA #SFX_GRAB
        LDX #2
        JSR sfx_play
        SEC
        RTS
tgr_no:
        CLC
        RTS

; True (carry set) if Shigeru has ground, a pagoda bridge, or a closed kappa
; directly under his feet.
hero_has_floor:
        LDX #7
        LDA #HERO_FEET
        JSR probe
        JSR is_floor_tile
        BCS hhf_yes
        LDX #16
        LDA #HERO_FEET
        JSR probe
        JSR is_floor_tile
        BCS hhf_yes
        ; Also supported when standing on top of a CLOSED/WARNING river kappa!
        LDX #MAX_OBS-1
hhf_kap:
        LDA OBS_KIND,X
        CMP #OBS_KAPPA
        BNE hhf_next
        JSR kappa_phase_x
        CMP #96             ; jaws open? no longer safe!
        BCS hhf_next
        LDA py
        CMP #KAPPA_Y+8-HERO_FEET+3
        BCS hhf_next
        CMP #KAPPA_Y+8-HERO_FEET-4
        BCC hhf_next
        JSR obs_x_near_hero
        BCC hhf_next
        SEC
        RTS
hhf_next:
        DEX
        BPL hhf_kap
        CLC
        RTS
hhf_yes:
        SEC
        RTS

; Side wall check for full-solid tiles only (grass/earth, never one-way roofs).
side_blocked:
        STX tmp3
        LDA #14
        JSR probe
        BCS sb_yes
        LDX tmp3
        LDA #32
        JSR probe
sb_yes:
        RTS

choose_hero_pose:
        LDA on_ground
        BNE chp_ground
        LDA #POSE_JUMP
        STA hero_pose
        RTS
chp_ground:
        LDA counter
        BEQ chp_stand
        LDA frame_count
        LSR
        LSR
        AND #3
        TAX
        LDA run_poses,X
        STA hero_pose
        RTS
chp_stand:
        LDA #POSE_STAND
        STA hero_pose
        RTS

; Check collectible gold relics, lethal water/fire tiles, checkpoints & Torii goal!
check_terrain_and_relics:
        ; Collect gold koban relics at upper torso or lower legs
        LDX #12
        LDA #12
        JSR probe
        CMP #TILE_RELIC
        BEQ ctr_take
        LDX #12
        LDA #28
        JSR probe
        CMP #TILE_RELIC
        BNE ctr_hazards
ctr_take:
        LDA #TILE_SKY       ; PROBE left (mptr),Y at the relic's map cell
        STA (mptr),Y
        TYA
        PHA
        JSR redraw_tile
        PLA
        JSR mul16_a         ; launch golden sparkle sprite at relic tile X
        LDA tmp
        STA spark_x
        LDA tmp2
        STA spark_x+1
        LDA py
        STA spark_y
        LDA #16
        STA spark_timer
        JSR got_relic
ctr_hazards:
        ; Lethal water check at feet (only when not safely on a rope!)
        LDA on_rope
        BNE ctr_progress
        LDX #12
        LDA #HERO_FEET-2
        JSR probe
        CMP #TILE_WATER
        BEQ ctr_die
        CMP #TILE_FIRE
        BEQ ctr_die
        ; Flaming brazier torso check (forgiving inner centre X=12, Y=30)
        LDX #12
        LDA #30
        JSR probe
        CMP #TILE_FIRE
        BEQ ctr_die
ctr_progress:
        ; Current tile column = (px + 12) / 16
        LDA px
        CLC
        ADC #12
        STA tmp
        LDA px+1
        ADC #0
        ASL
        ASL
        ASL
        ASL
        STA tmp2
        LDA tmp
        LSR
        LSR
        LSR
        LSR
        ORA tmp2
        STA tmp             ; Shigeru's current tile column
        LDA check_col
        BEQ ctr_goal
        CMP tmp
        BCS ctr_goal
        STA checkpoint
ctr_goal:
        LDA tmp
        CMP flag_col
        BCC ctr_done
        LDA #2              ; reached the grand Red Torii Shrine Gate!
        STA hero_state
        LDA #140
        STA state_timer
        JSR silence_music
        LDA #$00            ; 1000 points for clearing the Torii gate...
        LDX #$10
        JSR add_score
        LDA time_lo         ; ...plus remaining expedition seconds (already BCD!)
        LDX time_hi
        JSR add_score
        LDA #SFX_CLEAR
        LDX #2
        JMP sfx_play
ctr_die:
        JMP hero_hurt
ctr_done:
        RTS

got_relic:
        SED
        LDA relics
        CLC
        ADC #1
        STA relics
        CLD
        LDA relics
        AND #$1F            ; every 20 relics ($20, $40...) grants a bonus life!
        BNE gr_norm         ; (the 100th wraps to $00, and counts too)
        LDA lives
        CMP #9
        BCS gr_norm
        INC lives
        LDA #SFX_ONE_UP
        LDX #2
        JSR sfx_play
        JMP gr_pts
gr_norm:
        LDA #SFX_RELIC
        LDX #2
        JSR sfx_play
gr_pts:
        LDA #$50            ; 250 points per sacred gold relic
        LDX #$02
        JMP add_score

update_spark:
        LDA spark_timer
        BEQ uspk_done
        DEC spark_timer
        DEC spark_y
uspk_done:
        RTS

hero_hurt:
        LDA hero_state
        BNE hh_done
        LDA #1
        STA hero_state
        LDA #0
        STA on_rope
        STA on_ground
        LDA #95
        STA state_timer
        LDA #$FC
        STA vy_hi
        LDA #0
        STA vy_lo
        LDA #POSE_HURT
        STA hero_pose
        JSR silence_music
        LDA #SFX_HURT
        LDX #2
        JMP sfx_play
hh_done:
        RTS

hurt_fall:
        LDA py
        CMP #FIELD_END
        BCS hf_done
        LDA vy_lo
        CLC
        ADC #<GRAVITY
        STA vy_lo
        LDA vy_hi
        ADC #>GRAVITY
        STA vy_hi
        LDA py_frac
        CLC
        ADC vy_lo
        STA py_frac
        LDA py
        ADC vy_hi
        BIT vy_hi
        BMI hf_store
        BCC hf_store
        LDA #255
hf_store:
        STA py
hf_done:
        RTS

; Expedition countdown clock: 1 second every 50 frames (BCD).
tick_clock:
        LDA hero_state
        BNE tc_done
        DEC second
        BNE tc_done
        LDA #50
        STA second
        SED
        LDA time_lo
        SEC
        SBC #1
        STA time_lo
        LDA time_hi
        SBC #0
        STA time_hi
        CLD
        JSR show_time
        LDA time_lo
        ORA time_hi
        BNE tc_done
        JMP hero_hurt       ; out of time!
tc_done:
        RTS

; ---------------------------------------------------------------------------
; == Pitfall obstacles: rolling logs, snapping river kappas & oni-spiders ==
; All three obstacle types share one tiny 4-slot table (sprites 2-5).
; ---------------------------------------------------------------------------
wake_obstacles:
        STA tmp3
        LDX spawn_count
wo_loop:
        DEX
        BPL wo_chk
        RTS
wo_chk:
        LDA SPAWN_USED,X
        BNE wo_loop
        LDA SPAWN_COL,X
        CMP tmp3
        BNE wo_loop
        LDY #MAX_OBS-1
wo_slot:
        LDA OBS_KIND,Y
        BEQ wo_wake
        DEY
        BPL wo_slot
        RTS
wo_wake:
        LDA #1
        STA SPAWN_USED,X
        LDA SPAWN_KIND,X
        STA OBS_KIND,Y
        LDA #$FF            ; logs & spiders start heading left
        STA OBS_DIR,Y
        LDA #0
        STA OBS_PHASE,Y
        ; World X = col * 16
        LDA SPAWN_COL,X
        JSR mul16_a
        LDA tmp
        STA OBS_XLO,Y
        LDA tmp2
        STA OBS_XHI,Y
        ; Set Y and sprite colour by obstacle kind
        LDA OBS_KIND,Y
        CMP #OBS_LOG
        BEQ wo_log
        CMP #OBS_KAPPA
        BEQ wo_kappa
        ; OBS_SPIDER: sits on the floor below its spawn row
        LDA SPAWN_ROW,X
        ASL
        ASL
        ASL
        ASL
        CLC
        ADC #FIELD_Y+16-SPIDER_OFF
        STA OBS_Y,Y
        LDA #RED
        STA SPR_COL+S_OBS,Y
        JMP wo_loop
wo_log:
        LDA #LOG_Y
        STA OBS_Y,Y
        LDA #ORANGE
        STA SPR_COL+S_OBS,Y
        JMP wo_loop
wo_kappa:
        LDA #KAPPA_Y
        STA OBS_Y,Y
        LDA #LIGHT_GREEN
        STA SPR_COL+S_OBS,Y
        JMP wo_loop

move_obstacles:
        LDX #MAX_OBS-1
mo_loop:
        STX obs_idx
        LDA OBS_KIND,X
        BNE mo_active
        JMP mo_next
mo_active:
        CMP #OBS_LOG
        BEQ mo_log
        CMP #OBS_SPIDER
        BEQ mo_spider
        ; OBS_KAPPA floats in place (its jaws cycle on frame_count)
        JMP mo_next
mo_log:
        ; Rolling cedar log rolls steadily left along the trail
        LDA OBS_XLO,X
        SEC
        SBC #LOG_SPEED
        STA OBS_XLO,X
        BCS mo_log_chk
        DEC OBS_XHI,X
        BMI mo_despawn
mo_log_chk:
        ; Stop cleanly if it rolls into a pit or river
        LDA #8
        JSR obs_x_plus
        LDA #GROUND_Y+4
        JSR tile_at
        LDX obs_idx
        CMP #TILE_GRASS
        BEQ mo_next
        CMP #TILE_EARTH
        BEQ mo_next
mo_despawn:
        LDA #0
        STA OBS_KIND,X
        JMP mo_next
mo_spider:
        ; Patrolling oni-spider scuttles every other frame, turning at edges/fire
        LDA frame_count
        AND #1
        BNE mo_next
        LDA OBS_DIR,X
        BMI mo_sp_l
        LDA #20
        BNE mo_sp_probe
mo_sp_l:
        LDA #3
mo_sp_probe:
        JSR obs_x_plus
        LDX obs_idx
        LDA OBS_Y,X
        CLC
        ADC #21             ; floor tile right ahead of the spider
        JSR tile_at
        JSR is_floor_tile
        LDX obs_idx
        BCC mo_sp_turn
        LDA OBS_Y,X         ; also turn before a flaming brazier
        CLC
        ADC #10
        JSR tile_at
        LDX obs_idx
        CMP #TILE_FIRE
        BEQ mo_sp_turn
        ; Step horizontally
        LDA OBS_DIR,X
        CLC
        ADC OBS_XLO,X
        STA OBS_XLO,X
        LDA OBS_DIR,X
        BMI mo_sp_hi_l
        LDA OBS_XHI,X
        ADC #0
        STA OBS_XHI,X
        JMP mo_next
mo_sp_hi_l:
        LDA OBS_XHI,X
        ADC #$FF
        STA OBS_XHI,X
        JMP mo_next
mo_sp_turn:
        LDA OBS_DIR,X
        EOR #$FE            ; 1 <-> $FF
        STA OBS_DIR,X
mo_next:
        LDX obs_idx
        DEX
        BMI mo_done
        JMP mo_loop
mo_done:
        RTS

; Helper: t_x = obstacle X's world X + A
obs_x_plus:
        CLC
        ADC OBS_XLO,X
        STA t_x
        LDA OBS_XHI,X
        ADC #0
        STA t_x+1
        RTS

; Return kappa X's 0..127 jaw phase in A (0-79 shut, 80-95 warn, 96-127 open).
kappa_phase_x:
        LDA frame_count
        CLC
        ADC OBS_PHASE,X
        AND #$7F
        RTS

; Carry set if obstacle X is horizontally overlapping Shigeru (|dx| < 14 px).
obs_x_near_hero:
        LDA px
        SEC
        SBC OBS_XLO,X
        STA tmp
        LDA px+1
        SBC OBS_XHI,X
        STA tmp2
        LDA tmp
        CLC
        ADC #14
        STA tmp
        LDA tmp2
        ADC #0
        BNE oxn_no
        LDA tmp
        CMP #28
        BCS oxn_no
        SEC
        RTS
oxn_no:
        CLC
        RTS

; Check collisions with all active obstacles:
; - Closed/Warning Kappa: safe stepping platform! Land on its green back!
; - Open Kappa, Rolling Cedar Log, Oni-Spider: lethal obstacle -> HERO_HURT!
check_obstacles:
        LDA hero_state
        ORA on_rope
        BNE co_done
        LDX #MAX_OBS-1
co_loop:
        LDA OBS_KIND,X
        BEQ co_next
        JSR obs_x_near_hero
        BCC co_next
        LDA OBS_KIND,X
        CMP #OBS_KAPPA
        BEQ co_kappa
        ; Rolling log / Oni-spider vertical overlap (forgiving inner box)
        ; Hero feet (py+HERO_FEET-2) >= obs_y+6 AND torso (py+12) < obs_y+18
        LDA OBS_Y,X
        CLC
        ADC #6
        STA tmp
        LDA py
        CLC
        ADC #HERO_FEET-2
        CMP tmp
        BCC co_next
        LDA OBS_Y,X
        CLC
        ADC #18
        STA tmp
        LDA py
        CLC
        ADC #12
        CMP tmp
        BCS co_next
        JMP hero_hurt
co_kappa:
        ; River kappa: check vertical proximity to shell top (KAPPA_Y+8)
        LDA py
        CLC
        ADC #HERO_FEET
        CMP #KAPPA_Y+4
        BCC co_next
        CMP #KAPPA_Y+20
        BCS co_next
        JSR kappa_phase_x
        CMP #96             ; 96..127 = jaws snapped wide open -> OUCH!
        BCS co_kap_bite
        ; Closed or warning shell: if falling onto it, land safely on its back!
        LDA vy_hi
        BMI co_next
        LDA #KAPPA_Y+8-HERO_FEET
        STA py
        LDA #0
        STA py_frac
        STA vy_lo
        STA vy_hi
        STA vault_t
        LDA #1
        STA on_ground
        JMP co_next
co_kap_bite:
        JMP hero_hurt
co_next:
        DEX
        BPL co_loop
co_done:
        RTS

; Convert world positions into hardware sprite tables for UPDATE_SPRITES.
place_sprites:
        LDA #%00000011      ; Karaja hero top & bottom (sprites 0-1) always on
        STA SPR_ON
        ; Hero sprites: right-facing directly from SPRITE_DATA, or mirrored in HERO_L_BUF
        LDA facing
        BNE ps_hero_left
        LDA hero_pose
        ASL
        CLC
        ADC #HERO_SHAPES
        STA SPR_PTR+S_HERO_T
        ADC #1
        STA SPR_PTR+S_HERO_B
        JMP ps_hero_pos
ps_hero_left:
        LDA hero_pose
        CMP HERO_LAST_L
        BEQ ps_l_ready
        JSR mirror_hero
ps_l_ready:
        LDA #HERO_L_PTR
        STA SPR_PTR+S_HERO_T
        LDA #HERO_L_PTR+1
        STA SPR_PTR+S_HERO_B
ps_hero_pos:
        LDA px
        SEC
        SBC cam_x
        STA tmp
        LDA px+1
        SBC cam_x+1
        STA tmp2
        LDA tmp
        CLC
        ADC #24
        STA SPR_XLO+S_HERO_T
        STA SPR_XLO+S_HERO_B
        LDA tmp2
        ADC #0
        STA SPR_XHI+S_HERO_T
        STA SPR_XHI+S_HERO_B
        LDA py
        STA SPR_Y+S_HERO_T
        CLC
        ADC #21
        STA SPR_Y+S_HERO_B
        ; Place up to 4 active obstacles (sprites 2-5)
        LDX #MAX_OBS-1
ps_obs:
        LDA OBS_KIND,X
        BEQ ps_obs_next
        LDA OBS_XLO,X
        SEC
        SBC cam_x
        STA tmp
        LDA OBS_XHI,X
        SBC cam_x+1
        STA tmp2
        LDA tmp
        CLC
        ADC #24
        STA SPR_XLO+S_OBS,X
        LDA tmp2
        ADC #0
        STA SPR_XHI+S_OBS,X
        BMI ps_obs_gone     ; scrolled off the left edge
        CMP #2
        BCS ps_obs_next     ; still far off the right edge
        LDA OBS_Y,X
        STA SPR_Y+S_OBS,X
        LDA OBS_KIND,X
        CMP #OBS_LOG
        BEQ ps_log_ptr
        CMP #OBS_KAPPA
        BEQ ps_kap_ptr
        ; Oni-spider animation
        LDA frame_count
        LSR
        LSR
        LSR
        AND #1
        CLC
        ADC #P_SPIDER1
        BNE ps_obs_set
ps_log_ptr:
        LDA frame_count
        LSR
        LSR
        LSR
        AND #1
        CLC
        ADC #P_LOG1
        BNE ps_obs_set
ps_kap_ptr:
        JSR kappa_phase_x
        CMP #80
        BCC ps_kap_s
        CMP #96
        BCC ps_kap_w
        LDA #P_KAPPA_OPEN
        BNE ps_obs_set
ps_kap_w:
        LDA #P_KAPPA_WARN
        BNE ps_obs_set
ps_kap_s:
        LDA #P_KAPPA_SHUT
ps_obs_set:
        STA SPR_PTR+S_OBS,X
        LDA SPR_ON
        ORA obs_bits,X
        STA SPR_ON
        JMP ps_obs_next
ps_obs_gone:
        LDA #0
        STA OBS_KIND,X
ps_obs_next:
        DEX
        BPL ps_obs
        ; Place active swinging temple rope (sprite 6)
        LDA rope_active
        BEQ ps_spark
        LDA rope_world_lo
        SEC
        SBC cam_x
        STA tmp
        LDA rope_world_hi
        SBC cam_x+1
        STA tmp2
        LDA tmp
        CLC
        ADC #24
        STA SPR_XLO+S_ROPE
        LDA tmp2
        ADC #0
        STA SPR_XHI+S_ROPE
        LDA #ROPE_Y
        STA SPR_Y+S_ROPE
        LDA SPR_ON
        ORA #%01000000
        STA SPR_ON
ps_spark:
        LDA spark_timer
        BEQ ps_done
        LDA spark_x
        SEC
        SBC cam_x
        STA tmp
        LDA spark_x+1
        SBC cam_x+1
        STA tmp2
        LDA tmp
        CLC
        ADC #24
        STA SPR_XLO+S_SPARK
        LDA tmp2
        ADC #0
        STA SPR_XHI+S_SPARK
        LDA spark_y
        STA SPR_Y+S_SPARK
        LDA #P_SPARK
        STA SPR_PTR+S_SPARK
        LDA SPR_ON
        ORA #%10000000
        STA SPR_ON
ps_done:
        RTS

; ---------------------------------------------------------------------------
; SCORE, CLOCK & STATUS BAR
; ---------------------------------------------------------------------------
add_score:
        SED
        CLC
        ADC score
        STA score
        TXA
        ADC score+1
        STA score+1
        LDA #0
        ADC score+2
        STA score+2
        CLD
show_status:
        LDA #<status_text
        LDX #>status_text
        JSR print
        LDX #score+2
        LDY #6
        LDA #3
        JSR print_bcd
        LDX #relics
        LDY #21
        LDA #1
        JSR print_bcd
        JSR show_time
        ; Row 1: stage name on left, LIVES on right (only during gameplay)
        LDA ground_split
        BEQ ss_done
        LDY #0
ss_stg:
        LDA hud_stage_buf,Y
        AND #$3F
        STA SCREEN+40,Y
        LDA #YELLOW
        STA COLORS+40,Y
        INY
        CPY #16
        BNE ss_stg
        LDA #<lives_text
        LDX #>lives_text
        JSR print
        LDA lives
        CMP #10
        BCC ss_liv
        LDA #9
ss_liv:
        ORA #$30
        STA SCREEN+40+37
ss_done:
        RTS

show_time:
        LDA time_hi
        AND #$0F
        ORA #$30
        STA SCREEN+35
        LDX #time_lo
        LDY #36
        LDA #1
        ; fall through to print_bcd

print_bcd:
        STA tmp
pb_byte:
        LDA $00,X
        LSR
        LSR
        LSR
        LSR
        ORA #$30
        STA SCREEN,Y
        INY
        LDA $00,X
        AND #$0F
        ORA #$30
        STA SCREEN,Y
        INY
        DEX
        DEC tmp
        BNE pb_byte
        RTS

update_hiscore:
        LDA score+2
        CMP hiscore+2
        BCC uh_done
        BNE uh_new
        LDA score+1
        CMP hiscore+1
        BCC uh_done
        BNE uh_new
        LDA score
        CMP hiscore
        BCC uh_done
uh_new:
        LDA score
        STA hiscore
        LDA score+1
        STA hiscore+1
        LDA score+2
        STA hiscore+2
uh_done:
        RTS

; ---------------------------------------------------------------------------
; SCREEN & FONT HELPERS
; ---------------------------------------------------------------------------
clear_screen:
        LDX #0
cs_loop:
        LDA #32
        STA SCREEN,X
        STA SCREEN+$100,X
        STA SCREEN+$200,X
        STA SCREEN+$2E8,X
        LDA #WHITE
        STA COLORS,X
        STA COLORS+$100,X
        STA COLORS+$200,X
        STA COLORS+$2E8,X
        INX
        BNE cs_loop
        RTS

clear_field:
        LDA #%00001000
        STA top_d016
        LDA #BLACK
        STA top_d021
        STA mid_d021
        LDA #0
        STA xscroll
        LDX #0
cfl_loop:
        LDA #32
        STA SCREEN+80,X
        STA SCREEN+80+256,X
        STA SCREEN+80+512,X
        STA SCREEN+80+664,X
        LDA #WHITE
        STA COLORS+80,X
        STA COLORS+80+256,X
        STA COLORS+80+512,X
        STA COLORS+80+664,X
        INX
        BNE cfl_loop
        RTS

; Multiply 8-bit tile column A by 16 -> 16-bit world X in (tmp, tmp2). Keeps X, Y.
mul16_a:
        STA tmp
        LDA #0
        STA tmp2
        ASL tmp
        ROL tmp2
        ASL tmp
        ROL tmp2
        ASL tmp
        ROL tmp2
        ASL tmp
        ROL tmp2
        RTS

make_row_table:
        LDA #<SCREEN
        STA ptr
        LDA #>SCREEN
        STA ptr+1
        LDX #0
mrt_loop:
        LDA ptr
        STA ROW_LO,X
        LDA ptr+1
        STA ROW_HI,X
        LDA ptr
        CLC
        ADC #40
        STA ptr
        BCC mrt_next
        INC ptr+1
mrt_next:
        INX
        CPX #25
        BNE mrt_loop
        RTS

copy_font:
        LDA $01
        PHA
        AND #%11111011
        STA $01
        LDY #0
cf_loop:
        LDA $D000,Y
        STA CHARSET,Y
        LDA $D100,Y
        STA CHARSET+$100,Y
        INY
        BNE cf_loop
        PLA
        STA $01
        RTS

print_list:
        STA src
        STX src+1
pl_next:
        LDY #0
        LDA (src),Y
        CMP #$FF
        BEQ pl_done
        JSR print_here
        JMP pl_next
pl_done:
        RTS

print:
        STA src
        STX src+1
print_here:
        LDY #0
        LDA (src),Y
        TAX
        INY
        LDA (src),Y
        CLC
        ADC ROW_LO,X
        STA ptr
        STA cptr
        LDA ROW_HI,X
        ADC #0
        STA ptr+1
        CLC
        ADC #>(COLORS-SCREEN)
        STA cptr+1
        INY
        LDA (src),Y
        STA tmp
        LDA src
        CLC
        ADC #3
        STA src
        BCC ph_text
        INC src+1
ph_text:
        LDY #0
ph_loop:
        LDA (src),Y
        BEQ ph_end
        AND #$3F
        STA (ptr),Y
        LDA tmp
        STA (cptr),Y
        INY
        BNE ph_loop
ph_end:
        INY
        TYA
        CLC
        ADC src
        STA src
        BCC ph_done
        INC src+1
ph_done:
        RTS

; == Three-voice SID music & smooth fade-out ==
; Plays a bright 125 BPM theme on the title screen and a calmer 83 BPM start
; tune before each stage (ending on $FE with a 40-frame SID release tail),
; then hands voice 3 cleanly back to obstacle sound effects during play.
; NOTE: SILENCE_MUSIC clears MUSIC_ON first so the raster IRQ stops touching
; SID registers before we silence all three voices.
STEP_FRAMES = 6
JINGLE_STEP = 9

start_music:
        LDA #<melody_title
        STA mus_mel_ptr
        LDA #>melody_title
        STA mus_mel_ptr+1
        LDA #<chords_title
        STA mus_chd_ptr
        LDA #>chords_title
        STA mus_chd_ptr+1
        LDA #STEP_FRAMES
        STA mus_tempo
        LDA #2
        JMP sm_begin

start_jingle:
        LDA #<melody_start
        STA mus_mel_ptr
        LDA #>melody_start
        STA mus_mel_ptr+1
        LDA #<chords_start
        STA mus_chd_ptr
        LDA #>chords_start
        STA mus_chd_ptr+1
        LDA #JINGLE_STEP
        STA mus_tempo
        LDA #12             ; calm breath before the opening note
sm_begin:
        PHA
        JSR silence_music
        LDA #0
        STA v1_pos
        STA v1_note
        STA v1_age
        STA v1_pw_lo
        STA v1_pw_dir
        STA mus_chd_pos
        STA mus_beat
        STA mus_flt_dir
        STA arp_step
        STA mus_fade
        PLA
        STA v1_wait
        STA mus_step
        LDA #2
        STA arp_tick
        LDA #$06
        STA v1_pw_hi
        LDA #$4E
        STA mus_flt
        LDA #$00
        STA SID+9
        LDA #$05
        STA SID+10
        LDA #$00
        STA SID+$15
        LDA mus_flt
        STA SID+$16
        LDA #$72            ; resonance 7, filter voice 2 (bass) only
        STA SID+$17
        LDA #$1F            ; low-pass filter on, volume 15
        STA SID+$18
        LDA #1
        STA music_on
        RTS

silence_music:
        LDA #0
        STA music_on
        STA mus_fade
        STA SID+4
        STA SID+5
        STA SID+6
        STA SID+11
        STA SID+12
        STA SID+13
        STA SID+18
        STA SID+19
        STA SID+20
        STA SID+$17         ; filter off so gameplay SFX stay bright and dry
        LDA #15
        STA SID+$18
        RTS

music_update:
        LDA music_on
        BNE mu_go
        RTS
mu_go:
        LDA mus_fade
        BEQ mu_play
        JMP mus_fade_tick
mu_play:
        JSR mus_lead
        LDA mus_fade        ; start tune may have just entered smooth fade-out
        BNE mu_done
        JSR mus_rhythm
        JMP mus_filter
mu_done:
        RTS

mus_start_fade:
        LDA #40             ; ~0.8 s smooth release tail into silence
        STA mus_fade
        LDA #$69
        STA SID+6
        LDA #$29
        STA SID+13
        LDA #$39
        STA SID+20
        LDA #64
        STA SID+4
        STA SID+11
        STA SID+18
        RTS

mus_fade_tick:
        LDA frame_count
        AND #1
        BNE mft_dec
        LDA mus_flt
        CMP #$28
        BCC mft_dec
        DEC mus_flt
        LDA mus_flt
        STA SID+$16
mft_dec:
        DEC mus_fade
        BNE mft_done
        JMP silence_music
mft_done:
        RTS

mus_lead:
        DEC v1_wait
        BEQ ml_next
        LDA v1_wait
        CMP #2
        BNE ml_vib
        LDY v1_pos          ; keep the final note ringing into smooth fade-out
        LDA (mus_mel_ptr),Y
        CMP #$FE
        BEQ ml_pwm_j
        LDA #0              ; 2-frame hard-restart clears ADSR cleanly
        STA SID+5
        STA SID+6
        LDA #64
        STA SID+4
ml_pwm_j:
        JMP ml_pwm
ml_next:
        LDY v1_pos
        LDA (mus_mel_ptr),Y
        CMP #$FE
        BEQ ml_stop
        CMP #$FF
        BNE ml_rd
        LDY #0
        LDA (mus_mel_ptr),Y
ml_rd:
        STA v1_note
        INY
        LDA (mus_mel_ptr),Y
        TAX
        LDA #0
        CLC
ml_mul:
        ADC mus_tempo
        DEX
        BNE ml_mul
        STA v1_wait
        INY
        STY v1_pos
        LDA #0
        STA v1_age
        LDA v1_note
        BEQ ml_rest
        TAY
        LDA note_lo-1,Y
        STA v1_flo
        STA SID+0
        LDA note_hi-1,Y
        STA v1_fhi
        STA SID+1
        LDA #65
        STA SID+4
        LDA #$09
        STA SID+5
        LDA #$68
        STA SID+6
        JMP ml_pwm
ml_stop:
        JMP mus_start_fade
ml_rest:
        LDA #64
        STA SID+4
        JMP ml_pwm
ml_vib:
        LDA v1_note
        BEQ ml_pwm
        INC v1_age
        LDA v1_age
        CMP #8
        BCC ml_pwm
        LSR
        AND #3
        TAX
        LDA vib_tab,X
        BPL ml_vpos
        CLC
        ADC v1_flo
        STA SID+0
        LDA v1_fhi
        SBC #0
        STA SID+1
        JMP ml_pwm
ml_vpos:
        CLC
        ADC v1_flo
        STA SID+0
        LDA v1_fhi
        ADC #0
        STA SID+1
ml_pwm:
        LDA v1_pw_dir
        BNE ml_pw_dn
        LDA v1_pw_lo
        CLC
        ADC #$18
        STA v1_pw_lo
        BCC ml_pw_wr
        INC v1_pw_hi
        LDA v1_pw_hi
        CMP #$0B
        BCC ml_pw_wr
        LDA #1
        STA v1_pw_dir
        BNE ml_pw_wr
ml_pw_dn:
        LDA v1_pw_lo
        SEC
        SBC #$18
        STA v1_pw_lo
        BCS ml_pw_wr
        DEC v1_pw_hi
        LDA v1_pw_hi
        CMP #$04
        BCS ml_pw_wr
        LDA #0
        STA v1_pw_dir
ml_pw_wr:
        LDA v1_pw_lo
        STA SID+2
        LDA v1_pw_hi
        STA SID+3
        RTS

mus_rhythm:
        DEC mus_step
        BEQ mr_beat
        LDA mus_step
        CMP #2
        BNE mr_arp_j
        LDA v1_wait         ; let bass & arpeggio ring into smooth fade-out
        CMP #3
        BCS mr_do_hr
        LDY v1_pos
        LDA (mus_mel_ptr),Y
        CMP #$FE
        BEQ mr_arp_j
mr_do_hr:
        LDA #0
        STA SID+12
        STA SID+13
        LDA #64
        STA SID+11
        LDA mus_beat
        AND #3
        BNE mr_arp_j
        LDA #0
        STA SID+19
        STA SID+20
        LDA #64
        STA SID+18
        RTS
mr_arp_j:
        JMP mus_arp
mr_beat:
        LDA mus_tempo
        STA mus_step
        LDA mus_beat
        BNE mr_same_bar
        LDY mus_chd_pos
        LDA (mus_chd_ptr),Y
        CMP #$FF
        BNE mr_chd_rd
        LDY #0
        LDA (mus_chd_ptr),Y
mr_chd_rd:
        STA mus_root
        INY
        LDA (mus_chd_ptr),Y
        STA mus_ctype
        INY
        STY mus_chd_pos
mr_same_bar:
        LDX mus_beat
        LDA bass_pat,X
        CLC
        ADC mus_root
        TAY
        LDA note_lo-1,Y
        STA SID+7
        LDA note_hi-1,Y
        STA SID+8
        LDA #65
        STA SID+11
        LDA #$08
        STA SID+12
        LDA #$26
        STA SID+13
        LDA mus_beat
        AND #3
        BNE mr_inc
        LDA #0
        STA arp_step
        LDA #2
        STA arp_tick
        LDA #$00
        STA SID+16
        LDA #$03
        STA SID+17
        LDA mus_root
        CLC
        ADC #12
        TAY
        LDA note_lo-1,Y
        STA SID+14
        LDA note_hi-1,Y
        STA SID+15
        LDA #65
        STA SID+18
        LDA #$08
        STA SID+19
        LDA #$36
        STA SID+20
mr_inc:
        INC mus_beat
        LDA mus_beat
        AND #7
        STA mus_beat
        RTS

mus_arp:
        DEC arp_tick
        BNE ma_done
        LDA #2
        STA arp_tick
        INC arp_step
        LDA arp_step
        CMP #3
        BCC ma_set
        LDA #0
        STA arp_step
ma_set:
        LDX mus_ctype
        CLC
        ADC times3_chd,X
        TAX
        LDA chord_iv,X
        CLC
        ADC mus_root
        CLC
        ADC #12
        TAY
        LDA note_lo-1,Y
        STA SID+14
        LDA note_hi-1,Y
        STA SID+15
ma_done:
        RTS

mus_filter:
        LDA frame_count
        AND #3
        BNE mf_done
        LDA mus_flt_dir
        BNE mf_dn
        INC mus_flt
        LDA mus_flt
        CMP #$66
        BCC mf_wr
        LDA #1
        STA mus_flt_dir
        BNE mf_wr
mf_dn:
        DEC mus_flt
        LDA mus_flt
        CMP #$4E
        BCS mf_wr
        LDA #0
        STA mus_flt_dir
mf_wr:
        LDA mus_flt
        STA SID+$16
mf_done:
        RTS

; ---------------------------------------------------------------------------
; SOUND EFFECTS on voice 3 (active during gameplay when MUSIC_ON = 0)
; ---------------------------------------------------------------------------
init_sound:
        LDA #0
        LDX #$18
is_clear:
        STA SID,X
        DEX
        BPL is_clear
        LDX #2
is_voices:
        STA sfx_start,X
        STA sfx_time,X
        DEX
        BPL is_voices
        STA music_on
        LDA #15
        STA SID+$18
        RTS

sfx_play:
        TAY
        LDA sfx_table,Y
        STA sfx_wave,X
        LDA sfx_table+1,Y
        STA sfx_ad,X
        LDA sfx_table+2,Y
        STA sfx_sr,X
        LDA sfx_table+3,Y
        STA sfx_flo,X
        LDA sfx_table+4,Y
        STA sfx_fhi,X
        LDA sfx_table+5,Y
        STA sfx_dlo,X
        LDA sfx_table+6,Y
        STA sfx_dhi,X
        LDA sfx_table+7,Y
        STA sfx_time,X
        LDA #1
        STA sfx_start,X
        RTS

sfx_update:
        LDA music_on
        BNE su_done
        LDX #2
        LDY voice_regs,X
        LDA sfx_start,X
        BEQ su_running
        LDA #0
        STA sfx_start,X
        STA SID+4,Y
        LDA sfx_ad,X
        STA SID+5,Y
        LDA sfx_sr,X
        STA SID+6,Y
        LDA #8
        STA SID+3,Y
        LDA sfx_wave,X
        ORA #1
        STA SID+4,Y
        JMP su_freq
su_running:
        LDA sfx_time,X
        BEQ su_done
        DEC sfx_time,X
        BNE su_slide
        LDA sfx_wave,X
        STA SID+4,Y
        RTS
su_slide:
        LDA sfx_flo,X
        CLC
        ADC sfx_dlo,X
        STA sfx_flo,X
        LDA sfx_fhi,X
        ADC sfx_dhi,X
        STA sfx_fhi,X
su_freq:
        LDA sfx_flo,X
        STA SID,Y
        LDA sfx_fhi,X
        STA SID+1,Y
su_done:
        RTS

; ---------------------------------------------------------------------------
; DATA TABLES
; ---------------------------------------------------------------------------
voice_regs:     BYTE 0, 7, 14
obs_bits:       BYTE %00000100, %00001000, %00010000, %00100000
run_poses:      BYTE POSE_RUN1, POSE_RUN2, POSE_RUN3, POSE_RUN2

; 16-step pendulum table mapping rope_tick/4 -> angle (0..6)
rope_frame_tab: BYTE 3, 4, 5, 6, 6, 5, 4, 3, 2, 1, 0, 0, 1, 2, 3, 3

; Scratch & stage runtime bytes
counter_save:   BYTE 0
start_col:      BYTE 0
check_col:      BYTE 0
stage_sky_hi:   BYTE 0
stage_sky_lo:   BYTE 0
rope_world_lo:  BYTE 0
rope_world_hi:  BYTE 0
hud_stage_buf:  TEXT "                "

; Addresses of the 10 rows of LEVEL_MAP ($5000 + row * 128)
map_row_lo:     BYTE <LEVEL_MAP, <(LEVEL_MAP+128), <(LEVEL_MAP+256), <(LEVEL_MAP+384)
                BYTE <(LEVEL_MAP+512), <(LEVEL_MAP+640), <(LEVEL_MAP+768), <(LEVEL_MAP+896)
                BYTE <(LEVEL_MAP+1024), <(LEVEL_MAP+1152)
map_row_hi:     BYTE >LEVEL_MAP, >(LEVEL_MAP+128), >(LEVEL_MAP+256), >(LEVEL_MAP+384)
                BYTE >(LEVEL_MAP+512), >(LEVEL_MAP+640), >(LEVEL_MAP+768), >(LEVEL_MAP+896)
                BYTE >(LEVEL_MAP+1024), >(LEVEL_MAP+1152)

; Screen row addresses for each of the 10 tile rows (rows 5, 7, 9 ... 23)
field_lo:       BYTE <(SCREEN+5*40), <(SCREEN+7*40), <(SCREEN+9*40), <(SCREEN+11*40)
                BYTE <(SCREEN+13*40), <(SCREEN+15*40), <(SCREEN+17*40), <(SCREEN+19*40)
                BYTE <(SCREEN+21*40), <(SCREEN+23*40)
field_hi:       BYTE >(SCREEN+5*40), >(SCREEN+7*40), >(SCREEN+9*40), >(SCREEN+11*40)
                BYTE >(SCREEN+13*40), >(SCREEN+15*40), >(SCREEN+17*40), >(SCREEN+19*40)
                BYTE >(SCREEN+21*40), >(SCREEN+23*40)

; Tile solidity: 0 = background/hazard, 1 = full solid, 2 = one-way pagoda roof
tile_solid:     BYTE 0, 1, 1, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

; Map ASCII symbol lookup (0..16 = tiles, 17..22 = special markers P X V O K S)
NUM_MAP_CHARS = 23
tile_letters:   TEXT "#=~_FR$TIBCM(A)|LPXVOKS"
tile_codes:     BYTE TILE_GRASS, TILE_EARTH, TILE_WATER, TILE_PIT, TILE_FIRE
                BYTE TILE_ROOF, TILE_RELIC, TILE_TORII_T, TILE_TORII_P
                BYTE TILE_BRANCH, TILE_CLOUD, TILE_MOON
                BYTE TILE_FUJI_L, TILE_FUJI_C, TILE_FUJI_R
                BYTE TILE_BAMBOO, TILE_LANTERN

; Animated tile frames copied into CHARSET every 8 frames (water & fire)
water_anim_0:
        BYTE $00,$2A,$AA,$A2,$AA,$8A,$AA,$A8
        BYTE $00,$0A,$AA,$A8,$AA,$8A,$AA,$AA
        BYTE $AA,$A2,$AA,$8A,$AA,$AA,$A2,$AA
        BYTE $AA,$A8,$AA,$A2,$AA,$2A,$AA,$AA
water_anim_1:
        BYTE $00,$0A,$AA,$2A,$AA,$A2,$AA,$8A
        BYTE $00,$82,$AA,$8A,$AA,$A2,$AA,$A8
        BYTE $AA,$2A,$AA,$A8,$AA,$A2,$AA,$AA
        BYTE $AA,$8A,$AA,$A8,$AA,$AA,$2A,$AA
fire_anim_0:
        BYTE $03,$0F,$0E,$3E,$3A,$3A,$EB,$AB
        BYTE $00,$0C,$FC,$BC,$AC,$EB,$EB,$EA
        BYTE $2A,$55,$59,$15,$05,$15,$54,$50
        BYTE $A8,$55,$65,$54,$50,$54,$15,$05
fire_anim_1:
        BYTE $00,$30,$3F,$3E,$3A,$EB,$EB,$AB
        BYTE $C0,$F0,$B0,$BC,$AC,$AC,$EB,$EA
        BYTE $2A,$55,$59,$15,$05,$15,$54,$50
        BYTE $A8,$55,$65,$54,$50,$54,$15,$05
rope_tip_dx:    BYTE 0, 6, 14, 23, 32, 40, 46
rope_tip_dy:    BYTE 30, 34, 37, 38, 37, 34, 30

; Text messages
status_text:
        BYTE 0, 0, WHITE
        ASCIIZ "SCORE 000000  RELICS 00       TIME 000  "
lives_text:
        BYTE 1, 30, WHITE
        ASCIIZ "LIVES   "
ready_text:
        BYTE 10, 15, YELLOW
        ASCIIZ "STAGE 1"
ready_name:
        BYTE 12, 14, WHITE
        TEXT "                    "
        BYTE 0
over_text:
        BYTE 12, 15, WHITE
        ASCIIZ "GAME OVER"
title_text:
        BYTE 3, 13, YELLOW
        ASCIIZ "S H I G E R U"
        BYTE 12, 7, WHITE
        ASCIIZ "JUMP LOGS, BRAZIERS & PITS"
        BYTE 14, 5, CYAN
        ASCIIZ "SWING ON ROPES OVER KOI RIVERS"
        BYTE 16, 9, LIGHT_GREEN
        ASCIIZ "STEP ON CLOSED KAPPAS"
        BYTE 18, 9, YELLOW
        ASCIIZ "COLLECT SACRED RELICS"
        BYTE 21, 11, WHITE
        ASCIIZ "PRESS FIRE TO PLAY"
        BYTE 23, 11, GREY
        ASCIIZ "JOYSTICK IN PORT 2"
        BYTE 1, 12, GREY
        ASCIIZ "HI-SCORE"
        BYTE $FF

; Sound effects (8 bytes each: wave, AD, SR, freq lo/hi, delta lo/hi, frames)
SFX_JUMP   = 0
SFX_GRAB   = 8
SFX_RELIC  = 16
SFX_HURT   = 24
SFX_CLEAR  = 32
SFX_ONE_UP = 40
sfx_table:
        BYTE 16,  $06, $00, $00, $12, $00, $02, 10   ; jump: crisp rising arc
        BYTE 64,  $04, $00, $00, $1E, $80, $01, 5    ; rope grab: taut vine snap
        BYTE 16,  $08, $00, $00, $3C, $00, $04, 10   ; relic: golden chime
        BYTE 32,  $09, $00, $00, $28, $00, $FF, 28   ; hurt: falling slide
        BYTE 64,  $00, $F8, $00, $18, $40, $01, 40   ; Torii gate cleared!
        BYTE 16,  $00, $F6, $00, $20, $80, $02, 22   ; extra life chime

; Title theme (125 BPM) & calm stage-start tune (83 BPM, ends on $FE fade-out)
G2  = 8
A2  = 10
B2  = 12
C3  = 13
D3  = 15
E3  = 17
F3  = 18
G3  = 20
A3  = 22
B3  = 24
C4  = 25
D4  = 27
E4  = 29
F4  = 30
G4  = 32
A4  = 34
B4  = 36
C5  = 37
D5  = 39
E5  = 41
F5  = 42
G5  = 44

CH_MAJ = 0
CH_MIN = 1
CH_DOM = 2

vib_tab:        BYTE 0, 2, 0, $FE
bass_pat:       BYTE 0, 12, 7, 12, 0, 12, 7, 12
times3_chd:     BYTE 0, 3, 6
chord_iv:       BYTE 0, 4, 7
                BYTE 0, 3, 7
                BYTE 0, 4, 10

chords_title:
        BYTE C3,CH_MAJ, C3,CH_MAJ, F2,CH_MAJ, G2,CH_DOM
        BYTE A2,CH_MIN, F2,CH_MAJ, D3,CH_MIN, G2,CH_DOM
        BYTE C3,CH_MAJ, E3,CH_MIN, A2,CH_MIN, F2,CH_MAJ
        BYTE D3,CH_MIN, G2,CH_DOM, C3,CH_MAJ, G2,CH_DOM
        BYTE $FF

F2 = 6

melody_title:
        BYTE E5,1, G5,1, E5,1, C5,1, D5,2, E5,2
        BYTE C5,2, G4,2, A4,2, G4,2
        BYTE A4,1, C5,1, F5,2, E5,1, D5,1, C5,2
        BYTE D5,2, G5,2, B4,2, 0,2
        BYTE C5,1, E5,1, A4,2, C5,1, E5,1, A4,2
        BYTE F5,2, E5,1, D5,1, C5,2, A4,2
        BYTE D5,1, F5,1, A4,2, B4,1, D5,1, G4,2
        BYTE G4,2, B4,1, D5,1, G5,2, 0,2
        BYTE G5,2, E5,1, C5,1, G4,2, C5,2
        BYTE B4,2, E5,2, G5,2, E5,2
        BYTE A4,1, C5,1, E5,2, C5,2, A4,2
        BYTE F5,2, E5,1, D5,1, C5,4
        BYTE D5,1, F5,1, A4,2, F5,2, D5,2
        BYTE G5,2, F5,1, E5,1, D5,2, B4,2
        BYTE C5,2, E5,2, G5,2, E5,2
        BYTE C5,4, 0,4
        BYTE $FF

chords_start:
        BYTE C3,CH_MAJ, G2,CH_MAJ, $FF
melody_start:
        BYTE C5,2, E5,1, G5,1, A4,1, C5,2, $FE

note_lo:
        BYTE $5A,$9C,$E2,$2D,$7B,$CF,$27,$85,$E8,$51,$C1,$37
        BYTE $B4,$38,$C4,$59,$F7,$9D,$4E,$0A,$D0,$A2,$81,$6D
        BYTE $67,$70,$89,$B2,$ED,$3B,$9C,$13,$A0,$45,$02,$DA
        BYTE $CE,$E0,$11,$64,$DA,$76,$39,$26,$40,$89,$04,$B4
note_hi:
        BYTE $04,$04,$04,$05,$05,$05,$06,$06,$06,$07,$07,$08
        BYTE $08,$09,$09,$0A,$0A,$0B,$0C,$0D,$0D,$0E,$0F,$10
        BYTE $11,$12,$13,$14,$15,$17,$18,$1A,$1B,$1D,$1F,$20
        BYTE $22,$24,$27,$29,$2B,$2E,$31,$34,$37,$3A,$3E,$41

; == Karaja hero sprites (1x2 multicolour: 24x42 pixels) ==
; Seven right-facing poses stored at SPRITE_DATA ($2C00, pointers 176-189).
; Each pose is two stacked sprites: top (head, gi, black belt) + bottom
; (legs, bare feet, ground shadow). MIRROR_HERO mirrors them on demand
; into HERO_L_BUF ($2F80, pointers 190-191) whenever Shigeru faces left.
        ORG SPRITE_DATA+0*64   ; 176: stand (top)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000011,%11111111,%11000000
        BYTE %00000011,%11110101,%01000000
        BYTE %00000011,%11010111,%01000000
        BYTE %00000011,%11010101,%01000000
        BYTE %00000000,%11010101,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00001010,%10110110,%10000000
        BYTE %00101010,%10010110,%10100000
        BYTE %00101010,%10111010,%10100000
        BYTE %00101010,%10111010,%10100100
        BYTE %00101010,%11010110,%10100100
        BYTE %00001010,%11010110,%10100000
        BYTE %00001010,%10101010,%10100000
        BYTE %00001010,%10101010,%10100000
        BYTE %00001010,%10101010,%10100000
        BYTE %00001111,%11111111,%11110000
        BYTE %00001111,%11101011,%11110000
        BYTE %00101010,%11101011,%10101000
        ORG SPRITE_DATA+1*64   ; 177: stand (bottom)
        BYTE %00101010,%11000011,%10101000
        BYTE %00101010,%10000010,%10101000
        BYTE %00101010,%10000010,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00101010,%00000000,%10101000
        BYTE %00001010,%00000000,%10100000
        BYTE %00001010,%00000000,%10100000
        BYTE %00000101,%00000000,%01010000
        BYTE %00010101,%00000000,%01010100
        BYTE %00010101,%00000000,%01010100
        BYTE %00111111,%11000011,%11111100
        BYTE %00001111,%11000011,%11110000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+2*64   ; 178: run1 (top)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%11111111,%11110000
        BYTE %00000000,%11111101,%01010000
        BYTE %00000000,%11110101,%11010000
        BYTE %00000000,%11110101,%01010000
        BYTE %00000000,%00110101,%01000000
        BYTE %00000000,%00000101,%00000000
        BYTE %00000010,%10101101,%10100000
        BYTE %00001010,%10100101,%10101000
        BYTE %00101010,%10101110,%10101001
        BYTE %00010110,%10111010,%10100101
        BYTE %00010100,%00101010,%10101000
        BYTE %00000000,%10101010,%10101000
        BYTE %00000000,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000011,%11111111,%11111100
        ORG SPRITE_DATA+3*64   ; 179: run1 (bottom)
        BYTE %00001111,%11111010,%11110000
        BYTE %00110010,%10101010,%11101000
        BYTE %11000010,%10101000,%00101010
        BYTE %00001010,%10100000,%00101010
        BYTE %00001010,%10000000,%00101010
        BYTE %00101010,%10000000,%00101010
        BYTE %00101010,%00000000,%00001010
        BYTE %00101010,%00000000,%00001010
        BYTE %10101010,%00000000,%00001010
        BYTE %10101000,%00000000,%00001010
        BYTE %10101000,%00000000,%00001010
        BYTE %10100000,%00000000,%00001010
        BYTE %10100000,%00000000,%00000101
        BYTE %01010000,%00000000,%00010101
        BYTE %01010100,%00000000,%00010101
        BYTE %01010100,%00000000,%00000101
        BYTE %00111111,%00000000,%11111111
        BYTE %00001111,%00000000,%00111100
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+4*64   ; 180: run2 (top)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000011,%11111111,%11000000
        BYTE %00000011,%11110101,%01000000
        BYTE %00000011,%11010111,%01000000
        BYTE %00000011,%11010101,%01000000
        BYTE %00000000,%11010101,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000010,%10110110,%10000000
        BYTE %00001010,%10010110,%10100000
        BYTE %00001010,%10111010,%10100000
        BYTE %00001010,%10111010,%10100100
        BYTE %00001010,%11010110,%10100100
        BYTE %00000010,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000011,%11111111,%11110000
        BYTE %00001111,%11101011,%11110000
        ORG SPRITE_DATA+5*64   ; 181: run2 (bottom)
        BYTE %00110010,%10111010,%11101000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000010,%10100010,%10100000
        BYTE %00000010,%10100010,%10100000
        BYTE %00000010,%10100000,%10100000
        BYTE %00000010,%10100000,%10100000
        BYTE %00000010,%10100000,%10100000
        BYTE %00000010,%10000000,%10100000
        BYTE %00000010,%10000000,%10100000
        BYTE %00000010,%10000000,%10100000
        BYTE %00000001,%01000000,%01010000
        BYTE %00000001,%01010000,%01010000
        BYTE %00000001,%01010000,%01010100
        BYTE %00000101,%01010000,%01010100
        BYTE %00001111,%11110011,%11111100
        BYTE %00000011,%11111111,%11110000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+6*64   ; 182: run3 (top)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%11111111,%11110000
        BYTE %00000000,%11111101,%01010000
        BYTE %00000000,%11110101,%11010000
        BYTE %00000000,%11110101,%01010000
        BYTE %00000000,%00110101,%01000000
        BYTE %00000000,%00000101,%00000000
        BYTE %00000010,%10101101,%10100000
        BYTE %00001010,%10100101,%10101000
        BYTE %00001010,%10101110,%10101010
        BYTE %00001010,%10110101,%10101001
        BYTE %00001010,%11010110,%10101000
        BYTE %00000010,%10101010,%10101000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000011,%11111111,%11111100
        ORG SPRITE_DATA+7*64   ; 183: run3 (bottom)
        BYTE %00001111,%11111010,%11110000
        BYTE %00110010,%10101010,%11101000
        BYTE %00001010,%10100000,%10101010
        BYTE %00001010,%10000000,%00101010
        BYTE %00001010,%10000000,%00101010
        BYTE %00101010,%00000000,%00001010
        BYTE %00101010,%00000000,%00001010
        BYTE %00101010,%00000000,%00001010
        BYTE %00101010,%00000000,%00001010
        BYTE %00101000,%00000000,%00001010
        BYTE %00101000,%00000000,%00001010
        BYTE %00101000,%00000000,%00001010
        BYTE %00010100,%00000000,%00000101
        BYTE %01010100,%00000000,%00010101
        BYTE %01010100,%00000000,%00010101
        BYTE %01010000,%00000000,%00000101
        BYTE %00111111,%00000000,%11111111
        BYTE %00001111,%00000000,%00111100
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+8*64   ; 184: jump (top)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%11111111,%11110000
        BYTE %00000000,%11111101,%01010000
        BYTE %00000000,%11110101,%11010000
        BYTE %00000000,%11110101,%01010000
        BYTE %00000000,%00110101,%01000000
        BYTE %00000000,%00000101,%00000000
        BYTE %00000010,%10101101,%10100000
        BYTE %00001010,%10100101,%10100100
        BYTE %00101010,%10101110,%10100101
        BYTE %00010110,%10111010,%10100000
        BYTE %00010100,%10101010,%10100000
        BYTE %00000000,%10101010,%10100000
        BYTE %00000010,%10101010,%10100000
        BYTE %00000011,%11111111,%11111100
        BYTE %00001111,%11111010,%11110000
        BYTE %00110000,%10101011,%10101010
        BYTE %11000010,%10101000,%10101010
        ORG SPRITE_DATA+9*64   ; 185: jump (bottom)
        BYTE %00001010,%10100000,%00101010
        BYTE %00001010,%10000000,%00101010
        BYTE %00101010,%10000000,%00101010
        BYTE %00101010,%00000000,%00101000
        BYTE %00101010,%00000000,%00101000
        BYTE %00101000,%00000000,%01010000
        BYTE %01010000,%00000000,%01010100
        BYTE %01010100,%00000000,%00010100
        BYTE %01010000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+10*64   ; 186: swing (top)
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%01010101,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000010,%10111110,%10000000
        BYTE %00000010,%11111111,%10000000
        BYTE %00000010,%11110101,%10000000
        BYTE %00000010,%11110101,%10000000
        BYTE %00000010,%10110101,%10000000
        BYTE %00000010,%10101010,%10000000
        BYTE %00000010,%10101010,%10000000
        BYTE %00000010,%10101010,%10000000
        BYTE %00000010,%10101010,%10000000
        BYTE %00000010,%10101010,%10000000
        BYTE %00000010,%10101010,%10000000
        BYTE %00000011,%11111111,%11000000
        BYTE %00001111,%11101011,%11000000
        BYTE %00110000,%10101010,%10100000
        BYTE %11000010,%10101010,%10101000
        BYTE %00000010,%10101010,%10101000
        BYTE %00000000,%10101010,%10101000
        BYTE %00000000,%10101010,%10101000
        ORG SPRITE_DATA+11*64   ; 187: swing (bottom)
        BYTE %00000000,%10101000,%10101000
        BYTE %00000010,%10100000,%10101000
        BYTE %00000010,%10100000,%10101000
        BYTE %00001010,%10000000,%10100000
        BYTE %00001010,%00000001,%01000000
        BYTE %00000101,%00000001,%01010000
        BYTE %00010101,%00000000,%01010000
        BYTE %00010100,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+12*64   ; 188: hurt (top)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00111111,%11111100,%00000000
        BYTE %00111111,%01010100,%00000000
        BYTE %00111101,%01110100,%00000000
        BYTE %00111101,%01010100,%00000000
        BYTE %00001101,%01010000,%00000101
        BYTE %00000001,%01000000,%00101010
        BYTE %00001010,%10110110,%10101000
        BYTE %00101010,%10010110,%10100000
        BYTE %01011010,%10111010,%10000000
        BYTE %01010000,%10101010,%10100000
        BYTE %00000000,%10101010,%10100000
        BYTE %00000000,%10101010,%10100000
        BYTE %00000000,%11111111,%11110000
        BYTE %00000011,%11111010,%11110000
        ORG SPRITE_DATA+13*64   ; 189: hurt (bottom)
        BYTE %00001100,%10101010,%10101000
        BYTE %00000000,%10101010,%00101010
        BYTE %00000010,%10101000,%00001010
        BYTE %00000010,%10100000,%00001010
        BYTE %00001010,%10000000,%00001010
        BYTE %00001010,%10000000,%00001010
        BYTE %00101010,%00000000,%00000101
        BYTE %00101000,%00000000,%00010101
        BYTE %00010100,%00000000,%00000101
        BYTE %01010100,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000

; == Obstacle & sparkle sprites (multicolour, 24x21) ==
; Pointers 192-199 ($3000-$31FF): rolling cedar logs, three-state snapping
; river kappas (safe shell, warning, open jaws), oni-spiders and relic glow.
        ORG SPRITE_DATA+16*64  ; 192: log1
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00001111,%10101010,%10110000
        BYTE %00111010,%10011010,%10101100
        BYTE %00111010,%01110111,%10101100
        BYTE %11101001,%11101010,%01101011
        BYTE %11101010,%11011110,%10111011
        BYTE %11101010,%10111010,%10111011
        BYTE %11101010,%01101010,%10111011
        BYTE %11101011,%10101010,%10011011
        BYTE %00111010,%10111010,%10101100
        BYTE %00111010,%10101010,%10101100
        BYTE %00001111,%10101010,%10110000
        BYTE %00000011,%11111111,%11000000
        BYTE %00001111,%11111111,%11110000
        BYTE %00000011,%11111111,%11000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+17*64  ; 193: log2
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00001111,%10101010,%10110000
        BYTE %00111010,%10111010,%10101100
        BYTE %00111010,%11010111,%10101100
        BYTE %11101010,%10010111,%10101011
        BYTE %11101010,%11011101,%11101011
        BYTE %11101001,%10101010,%10101011
        BYTE %11101010,%11101010,%11101011
        BYTE %11101010,%10101110,%10101011
        BYTE %00111010,%10011010,%10101100
        BYTE %00111010,%10101010,%10101100
        BYTE %00001111,%10101010,%10110000
        BYTE %00000011,%11111111,%11000000
        BYTE %00001111,%11111111,%11110000
        BYTE %00000011,%11111111,%11000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+18*64  ; 194: kappa_shut
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000011,%11111111,%11000000
        BYTE %00001110,%10101010,%10110000
        BYTE %00111010,%10111110,%10101100
        BYTE %00111010,%10101010,%10101011
        BYTE %11101011,%10101010,%10111011
        BYTE %11101010,%10101010,%10101011
        BYTE %11101011,%01010101,%11101011
        BYTE %11101010,%10101010,%10101011
        BYTE %11111111,%11111111,%11111111
        BYTE %00110000,%11111111,%00001100
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+19*64  ; 195: kappa_open
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00111111,%00000000,%11111100
        BYTE %11101010,%11000011,%10101011
        BYTE %11100111,%11000011,%11011011
        BYTE %11101010,%10101010,%10101011
        BYTE %11100101,%01010101,%01011011
        BYTE %11010101,%01010101,%01010111
        BYTE %11110111,%01010101,%11011111
        BYTE %11100101,%01010101,%01011011
        BYTE %11101001,%01010101,%01101011
        BYTE %11101010,%10101010,%10101011
        BYTE %11101011,%10101010,%10111011
        BYTE %11111111,%11111111,%11111111
        BYTE %00110000,%11111111,%00001100
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+20*64  ; 196: spider1
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00001111,%10101010,%11110000
        BYTE %00111010,%10101010,%10101011
        BYTE %11111010,%01111101,%10101011
        BYTE %11001110,%10101010,%10110011
        BYTE %11000011,%10010110,%11000011
        BYTE %11001111,%10101010,%10110011
        BYTE %00110011,%00111100,%11001100
        BYTE %11000011,%00000000,%11000011
        BYTE %11001100,%00000000,%00110011
        BYTE %00001111,%00000000,%11110000
        BYTE %00111111,%11000011,%11111100
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+21*64  ; 197: spider2
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00001111,%10101010,%11110000
        BYTE %00111010,%10101010,%10101011
        BYTE %00111010,%01111101,%10101100
        BYTE %11001110,%10101010,%10110011
        BYTE %11000011,%10010110,%11000011
        BYTE %00111111,%10101010,%10111100
        BYTE %00110011,%00111100,%11001100
        BYTE %11000000,%11000011,%00000011
        BYTE %00110000,%11000011,%00001100
        BYTE %00001111,%11111111,%11110000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+22*64  ; 198: spark
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%01101001,%00000000
        BYTE %00000001,%10101010,%01000000
        BYTE %00000110,%10111110,%10010000
        BYTE %00011010,%10111110,%10100100
        BYTE %00011010,%10111110,%10100100
        BYTE %00000110,%10111110,%10010000
        BYTE %00000001,%10101010,%01000000
        BYTE %00000000,%01101001,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+23*64  ; 199: kappa_warn
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00001111,%00000000,%11110000
        BYTE %00111001,%11000011,%01101100
        BYTE %00111010,%10101010,%10101011
        BYTE %11101011,%10101010,%10111011
        BYTE %11101010,%10101010,%10101011
        BYTE %11101011,%01010101,%11101011
        BYTE %11101011,%10101010,%10111011
        BYTE %11101010,%10101010,%10101011
        BYTE %11111111,%11111111,%11111111
        BYTE %00110000,%11111111,%00001100
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000

; == Swinging bamboo temple rope (hires, X+Y expanded to 48x42) ==
; Seven pendulum angles from -38 to +38 degrees (pointers 200-206).
        ORG SPRITE_DATA+24*64  ; 200: rope angle -38 deg
        BYTE %00000000,%00011100,%00000000
        BYTE %00000000,%00111000,%00000000
        BYTE %00000000,%00110000,%00000000
        BYTE %00000000,%01100000,%00000000
        BYTE %00000000,%11100000,%00000000
        BYTE %00000001,%11000000,%00000000
        BYTE %00000001,%10000000,%00000000
        BYTE %00000011,%00000000,%00000000
        BYTE %00000110,%00000000,%00000000
        BYTE %00001110,%00000000,%00000000
        BYTE %00011100,%00000000,%00000000
        BYTE %00011000,%00000000,%00000000
        BYTE %00110000,%00000000,%00000000
        BYTE %01110000,%00000000,%00000000
        BYTE %11100000,%00000000,%00000000
        BYTE %11100000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+25*64  ; 201: rope angle -26 deg
        BYTE %00000000,%00011100,%00000000
        BYTE %00000000,%00011000,%00000000
        BYTE %00000000,%00111000,%00000000
        BYTE %00000000,%00110000,%00000000
        BYTE %00000000,%01110000,%00000000
        BYTE %00000000,%01100000,%00000000
        BYTE %00000000,%11100000,%00000000
        BYTE %00000000,%11000000,%00000000
        BYTE %00000000,%11000000,%00000000
        BYTE %00000001,%10000000,%00000000
        BYTE %00000001,%10000000,%00000000
        BYTE %00000011,%00000000,%00000000
        BYTE %00000111,%00000000,%00000000
        BYTE %00000110,%00000000,%00000000
        BYTE %00000110,%00000000,%00000000
        BYTE %00001100,%00000000,%00000000
        BYTE %00011100,%00000000,%00000000
        BYTE %00111100,%00000000,%00000000
        BYTE %00011000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+26*64  ; 202: rope angle -13 deg
        BYTE %00000000,%00011100,%00000000
        BYTE %00000000,%00011000,%00000000
        BYTE %00000000,%00011000,%00000000
        BYTE %00000000,%00011000,%00000000
        BYTE %00000000,%00011000,%00000000
        BYTE %00000000,%00110000,%00000000
        BYTE %00000000,%00110000,%00000000
        BYTE %00000000,%00110000,%00000000
        BYTE %00000000,%00110000,%00000000
        BYTE %00000000,%01100000,%00000000
        BYTE %00000000,%01100000,%00000000
        BYTE %00000000,%01100000,%00000000
        BYTE %00000000,%01100000,%00000000
        BYTE %00000000,%11100000,%00000000
        BYTE %00000000,%11000000,%00000000
        BYTE %00000000,%11000000,%00000000
        BYTE %00000000,%11000000,%00000000
        BYTE %00000000,%11000000,%00000000
        BYTE %00000001,%10000000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000001,%10000000,%00000000
        ORG SPRITE_DATA+27*64  ; 203: rope angle +0 deg
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00011110,%00000000
        BYTE %00000000,%00001100,%00000000
        ORG SPRITE_DATA+28*64  ; 204: rope angle +13 deg
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00000110,%00000000
        BYTE %00000000,%00000110,%00000000
        BYTE %00000000,%00000110,%00000000
        BYTE %00000000,%00000110,%00000000
        BYTE %00000000,%00000011,%00000000
        BYTE %00000000,%00000011,%00000000
        BYTE %00000000,%00000011,%00000000
        BYTE %00000000,%00000011,%00000000
        BYTE %00000000,%00000011,%10000000
        BYTE %00000000,%00000001,%10000000
        BYTE %00000000,%00000001,%10000000
        BYTE %00000000,%00000001,%10000000
        BYTE %00000000,%00000001,%10000000
        BYTE %00000000,%00000000,%11000000
        BYTE %00000000,%00000001,%11100000
        BYTE %00000000,%00000000,%11000000
        ORG SPRITE_DATA+29*64  ; 205: rope angle +26 deg
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001110,%00000000
        BYTE %00000000,%00000110,%00000000
        BYTE %00000000,%00000111,%00000000
        BYTE %00000000,%00000011,%00000000
        BYTE %00000000,%00000011,%10000000
        BYTE %00000000,%00000001,%10000000
        BYTE %00000000,%00000001,%10000000
        BYTE %00000000,%00000000,%11000000
        BYTE %00000000,%00000000,%11000000
        BYTE %00000000,%00000000,%01100000
        BYTE %00000000,%00000000,%01110000
        BYTE %00000000,%00000000,%00110000
        BYTE %00000000,%00000000,%00110000
        BYTE %00000000,%00000000,%00011000
        BYTE %00000000,%00000000,%00011100
        BYTE %00000000,%00000000,%00011110
        BYTE %00000000,%00000000,%00001100
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+30*64  ; 206: rope angle +38 deg
        BYTE %00000000,%00001100,%00000000
        BYTE %00000000,%00001110,%00000000
        BYTE %00000000,%00000110,%00000000
        BYTE %00000000,%00000011,%00000000
        BYTE %00000000,%00000011,%10000000
        BYTE %00000000,%00000001,%11000000
        BYTE %00000000,%00000000,%11000000
        BYTE %00000000,%00000000,%01100000
        BYTE %00000000,%00000000,%00110000
        BYTE %00000000,%00000000,%00111000
        BYTE %00000000,%00000000,%00011100
        BYTE %00000000,%00000000,%00001100
        BYTE %00000000,%00000000,%00000110
        BYTE %00000000,%00000000,%00000111
        BYTE %00000000,%00000000,%00000011
        BYTE %00000000,%00000000,%00000011
        BYTE %00000000,%00000000,%00000001
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000

; == Multicolour Japanese scenery & terrain tiles ==
; Tile 0 (sky) is four blank characters (codes 64-67). Tiles 1-17 start at
; code 68 (CHARSET + 68*8). Each tile is four 8x8 characters: TL, TR, BL, BR.
        ORG CHARSET+(TILE_CHARS+4)*8
; tile 1: grass
        BYTE %11111111,%11111111,%11110011,%11011111,%01010111,%01010101,%01000101,%01010101
        BYTE %11111111,%11111111,%11110011,%01111101,%01010101,%01000101,%01010101,%01010101
        BYTE %01010101,%01010101,%01010001,%01010101,%01010101,%01000101,%01010101,%01010100
        BYTE %00010101,%01010101,%01010100,%01010101,%01000101,%01010101,%01010101,%01010101
; tile 2: earth
        BYTE %01010101,%01010101,%01000101,%01010101,%01010100,%01010101,%01010101,%01010001
        BYTE %00010101,%01010101,%01010101,%01010001,%01010101,%01010101,%01000101,%01010101
        BYTE %01010101,%01010101,%01000101,%01010101,%01010101,%01010001,%01010101,%01010101
        BYTE %01010101,%00010101,%01010101,%01010101,%01010001,%01010101,%01010101,%00010101
; tile 3: water
        BYTE %00000000,%00101010,%10101010,%10100010,%10101010,%10001010,%10101010,%10101000
        BYTE %00000000,%00001010,%10101010,%10101000,%10101010,%10001010,%10101010,%10101010
        BYTE %10101010,%10100010,%10101010,%10001010,%10101010,%10101010,%10100010,%10101010
        BYTE %10101010,%10101000,%10101010,%10100010,%10101010,%00101010,%10101010,%10101010
; tile 4: pit
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
; tile 5: fire
        BYTE %00000011,%00001111,%00001110,%00111110,%00111010,%00111010,%11101011,%10101011
        BYTE %00000000,%00001100,%11111100,%10111100,%10101100,%11101011,%11101011,%11101010
        BYTE %00101010,%01010101,%01011001,%00010101,%00000101,%00010101,%01010100,%01010000
        BYTE %10101000,%01010101,%01100101,%01010100,%01010000,%01010100,%00010101,%00000101
; tile 6: roof
        BYTE %10101010,%10111010,%10101010,%01101010,%01011001,%01010101,%00011100,%00000100
        BYTE %10101010,%10111010,%10101010,%10101001,%01100101,%01010101,%00110100,%00010000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
; tile 7: relic
        BYTE %00000000,%00000000,%00000011,%00001111,%00111111,%00111110,%00111110,%00111110
        BYTE %00000000,%00000000,%11000000,%11110000,%11111100,%10111100,%11111100,%10111100
        BYTE %00111111,%00001111,%00000011,%00000010,%00001000,%00000000,%00000000,%00000000
        BYTE %11111100,%11110000,%11000000,%10000000,%00100000,%00000000,%00000000,%00000000
; tile 8: torii_t
        BYTE %10110000,%10101010,%10101011,%01101010,%00001011,%10101011,%10101010,%00011000
        BYTE %00001110,%10101010,%11101010,%10101001,%11100000,%11101010,%10101010,%00100100
        BYTE %00001000,%00001000,%00001000,%00001000,%00001000,%00001000,%00001000,%00001000
        BYTE %00100000,%00100000,%00100000,%00100000,%00100000,%00100000,%00100000,%00100000
; tile 9: torii_p
        BYTE %00001000,%00001000,%00001000,%00001000,%00001100,%00001000,%00001000,%00001000
        BYTE %00100000,%00100000,%00100000,%00100000,%00110000,%00100000,%00100000,%00100000
        BYTE %00001000,%00001000,%00001000,%00001000,%00011000,%00010100,%01010100,%01010100
        BYTE %00100000,%00100000,%00100000,%00100000,%00100100,%00010100,%00010101,%00010101
; tile 10: branch
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%10101010,%01101011,%01010110,%00000011,%00000011
        BYTE %00000000,%00000000,%00000000,%10101010,%11101001,%10010101,%11000000,%11000000
; tile 11: cloud
        BYTE %00000000,%00000000,%00000011,%00001111,%00111111,%11111111,%11111111,%00111111
        BYTE %00000000,%00000000,%11000000,%11110000,%11111100,%11111111,%11111111,%11111100
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
; tile 12: moon
        BYTE %00000000,%00110000,%00000000,%00000011,%00000011,%00000011,%00000011,%00000000
        BYTE %00000000,%00111100,%11111100,%11110000,%11000000,%11000000,%11110000,%11111100
        BYTE %00000000,%00000000,%00000000,%00000000,%00001100,%00000000,%00000000,%00000000
        BYTE %00111100,%00000000,%00001100,%00000000,%00000000,%00000000,%00000000,%00000000
; tile 13: fuji_l
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000,%00000000,%00000001,%00000101,%00010101,%01010101
        BYTE %00000001,%00000001,%00000101,%00000101,%00010101,%00010101,%01010101,%01010101
        BYTE %01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101
; tile 14: fuji_c
        BYTE %00001111,%00111111,%00111111,%11111111,%11111111,%11111101,%11010101,%01010101
        BYTE %11110000,%11111100,%11111100,%11111111,%11111111,%11111111,%01110111,%01010101
        BYTE %01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101
        BYTE %01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101
; tile 15: fuji_r
        BYTE %00000000,%00000000,%00000000,%00000000,%01000000,%01010000,%01010100,%01010101
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000
        BYTE %01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101,%01010101
        BYTE %01000000,%01000000,%01010000,%01010000,%01010100,%01010100,%01010101,%01010101
; tile 16: bamboo
        BYTE %00000001,%00000001,%00000001,%00000101,%00000001,%00110001,%00001101,%00000001
        BYTE %11000000,%11001100,%11110000,%01010000,%11000000,%11000000,%11000000,%11000000
        BYTE %00000101,%00000001,%00000001,%00000001,%00000001,%00000101,%00000001,%00000001
        BYTE %01010000,%11000000,%11110000,%11001100,%11000000,%01010000,%11000000,%11000000
; tile 17: lantern
        BYTE %00000001,%00000101,%01010101,%00010101,%00000111,%00011111,%00011110,%00000111
        BYTE %01000000,%01010000,%01010101,%01010100,%11010000,%10110100,%10110100,%11010000
        BYTE %00010101,%00000101,%00000001,%00000001,%00000101,%00010101,%01010101,%01010101
        BYTE %01010100,%01010000,%01000000,%01000000,%01010000,%01010100,%01010101,%01010101

; == Levels ==
; Each stage is 2 sky colours, a title, and 4 strips of 32x10 ASCII art:
;   # mossy grass  = earth    ~ koi river   _ pit chasm   F flaming brazier
;   R pagoda roof  $ relic    B rope beam   V temple rope O rolling cedar log
;   K river kappa  S spider   T/I Torii     P start       X checkpoint
;   C cloud        M moon     (A) Mt. Fuji  | bamboo      L garden lantern
; TRY: Move a V (rope) or K (kappa) or add extra $ relics and press Run!
level_list:
        WORD level_1, level_2, level_3

level_1:
        BYTE LIGHT_BLUE, BLUE
        ASCIIZ "KYOTO GROVE"
        ; columns 0-31
        TEXT "    CC              CC          "
        TEXT "             CC                 "
        TEXT "         (A)                    "
        TEXT "                                "
        TEXT " |    |      |       |          "
        TEXT " |    |      |   $   |   $$   $ "
        TEXT " |    |    $ |       |      RRRR"
        TEXT " | P  | L    |   O   | O       F"
        TEXT "#########################__#####"
        TEXT "=========================__====="
        ; columns 32-63
        TEXT "        CC                  CC  "
        TEXT " CC               CC            "
        TEXT "        (A)                     "
        TEXT "           BBVBB                "
        TEXT "     |              |           "
        TEXT "$    |       $      |   $       "
        TEXT "RRR  |              |           "
        TEXT "     | L            |   F S   X "
        TEXT "##########~~~~~~################"
        TEXT "==========~~~~~~================"
        ; columns 64-95
        TEXT "              CC                "
        TEXT "      CC                 CC     "
        TEXT "             (A)                "
        TEXT "                                "
        TEXT " |                  |  $ $      "
        TEXT " |        $ $       |  S        "
        TEXT " |                  |RRRRRR     "
        TEXT " |O  L              |   F       "
        TEXT "########~~K~K~~#############__##"
        TEXT "========~~~~~~~=============__=="
        ; columns 96-127
        TEXT "  CC              CC            "
        TEXT "           CC                   "
        TEXT "                (A)             "
        TEXT "     BBVBB                      "
        TEXT "|                 |          |  "
        TEXT "|      $         $|      T   |  "
        TEXT "|                 |      I   |  "
        TEXT "|L            O  F| O L  I   |  "
        TEXT "####~~~~~~######################"
        TEXT "====~~~~~~======================"

level_2:
        BYTE BLACK, BLUE
        ASCIIZ "EDO TWILIGHT"
        ; columns 0-31
        TEXT "      M                   CC    "
        TEXT "               CC               "
        TEXT "          (A)                   "
        TEXT "                              BB"
        TEXT "  |       |                     "
        TEXT "  |       |   $ $    $          "
        TEXT "  |       | RRRRRRR             "
        TEXT "  |P   L  |    FO        OL     "
        TEXT "####################___######~~~"
        TEXT "====================___======~~~"
        ; columns 32-63
        TEXT "             M                  "
        TEXT "  CC                   CC       "
        TEXT "         (A)                    "
        TEXT "VBB                             "
        TEXT "   |                      |     "
        TEXT "$  |      $ $       $     |     "
        TEXT "   |              RRRRR   |     "
        TEXT "   | S          L   F     | X O "
        TEXT "~~~#####~~K~K~~########___######"
        TEXT "~~~=====~~~~~~~========___======"
        ; columns 64-95
        TEXT " CC                 M           "
        TEXT "           CC                 CC"
        TEXT "             (A)                "
        TEXT "                                "
        TEXT "                      |         "
        TEXT "    $ $ $      $ S$   |         "
        TEXT "             RRRRRRRR |         "
        TEXT "           L    F     |   O    S"
        TEXT "##~~K~K~K~#################___##"
        TEXT "==~~~~~~~~=================___=="
        ; columns 96-127
        TEXT "        CC                      "
        TEXT "                  M             "
        TEXT "                (A)             "
        TEXT "  BBVBB                         "
        TEXT "                    |        |  "
        TEXT "    $          $    |    T   |  "
        TEXT "                    |    I   |  "
        TEXT "          O L  F  O | L  I   |  "
        TEXT "#~~~~~~#########################"
        TEXT "=~~~~~~========================="

level_3:
        BYTE LIGHT_RED, PURPLE
        ASCIIZ "FUJI SUNSET"
        ; columns 0-31
        TEXT "   CC             CC            "
        TEXT "         CC                 CC  "
        TEXT "       (A)                     ("
        TEXT "                      BBVBB     "
        TEXT " |      |                       "
        TEXT " |      |   $    $      $       "
        TEXT " |      | RRRRR                 "
        TEXT " | P  L |   F O             L O "
        TEXT "################___##~~~~~~####~"
        TEXT "================___==~~~~~~====~"
        ; columns 32-63
        TEXT "   CC                CC         "
        TEXT "              CC                "
        TEXT "A)                      (A)     "
        TEXT "                                "
        TEXT "    |     $                  |  "
        TEXT " $ $|     S     $      $     |  "
        TEXT "    |   RRRRRR      RRRRRR   |  "
        TEXT "    |      F       O  SFL  X | O"
        TEXT "~K~K~~#########___##############"
        TEXT "~~~~~~=========___=============="
        ; columns 64-95
        TEXT "       CC               CC      "
        TEXT "CC                CC            "
        TEXT "                 (A)            "
        TEXT " BBVBB          BBVBB           "
        TEXT "                        |       "
        TEXT "   $       $      $     |     $ "
        TEXT "                        |       "
        TEXT "        O             L | O     "
        TEXT "~~~~~~~###___##~~~~~~#######~~K~"
        TEXT "~~~~~~~===___==~~~~~~=======~~~~"
        ; columns 96-127
        TEXT "          CC                    "
        TEXT "  CC                            "
        TEXT "           (A)                  "
        TEXT "                                "
        TEXT "                    |        |  "
        TEXT "$ $            S$   |    T   |  "
        TEXT "             RRRRRRR|    I   |  "
        TEXT "       O        F  O| L  I   |  "
        TEXT "K~K~#####___####################"
        TEXT "~~~~=====___===================="
