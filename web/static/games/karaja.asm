; == Karaja ==
; A one-on-one karate contest at sunset. Written in 6502 assembly for the
; Commodore 64; everything is in this one file.
;
; == How to play ==
; Joystick in port 2 (on this page: arrow keys, and Space for fire).
; Left and right step. Up blocks, down crouches under high & flying kicks.
; With fire held:  no direction - quick punch    towards - front kick (mid)
;                  up - high kick (2 points)     up+towards - flying kick (2 pts)
;                  down - leg sweep (beats block) away - acrobatic backflip
; A clean hit scores; first to 3 points wins the bout. Simultaneous strikes
; clash! Each win brings a tougher opponent with a higher belt. If time runs
; out, the fighter ahead wins. A missed or blocked attack leaves an opening.
;
; == What to look for ==
; - One raster interrupt runs 15 times a frame: it paints the sunset sky and
;   twilight bay row by row, then at row 15 (line 171) sets the clean blank
;   grey arena floor and multiplexes all eight hardware sprites — switching
;   from the setting sun and gliding crane in the upper sky to the two 2x2
;   (48x42 pixel) multicolour fighters below.
; - Each fighter stands on a clean, uncluttered grey arena with crisp black
;   ground shadows (plus dynamic floor shadows during flying kicks and flips).
; - Only the right-facing 2x2 shapes are stored in memory: BUILD_MIRROR_LUT
;   and MIRROR_P2_POSE mirror the red fighter's current pose on demand into
;   a four-sprite buffer at $3100.
; - The sunset backdrop is stored run-length encoded (RLE) at $3300 and
;   unpacked once per bout by DRAW_SCENE.
; - Moves are rows in a table (MOVES): pose, length, when it lands, how
;   far it reaches and what defends it - the code only reads the table.
; - A three-voice East-Asian SID theme plays on the title screen, followed by
;   a calm, smoothly fading pentatonic koto tune during the opening bow;
;   bouts themselves use crisp multi-voice karate sound effects.
;
; == Memory map ==
; $0400-$07FF  screen
; $0810-       the program
; $2000-$30FF  17 fighter poses facing right (2x2 sprites, pointers 128-195)
; $3100-$31FF  red fighter's live mirrored pose buffer (pointers 196-199)
; $3200-$32BF  setting sun and gliding crane sprites (pointers 200-202)
; $3300-$36FF  run-length encoded sunset bay, Torii, Mt. Fuji & pagoda scene
; $3800-$39FF  letters and digits, copied from the character ROM
; $3A00-$3BAF  scenery & airborne shadow characters (codes 64-117)
; $C000-$C1FF  tables, sprite buffers and 256-byte multicolour mirror LUT
;
; == Changing the game ==
; The settings below are constants: change a number and press Run. Each
; run starts on a freshly reset C64.
; TRY: Face a black belt from the start: set START_BELT to 6.
; TRY: Paint a different sky or floor: BAND_COLORS has one colour per row.
; TRY: Make a move reach further or land sooner in MOVES.
; TRY: Give the opponent a favourite move: it picks from CPU_ATTACKS up
; close and from CPU_FAR_ATTACKS at kicking range.
; TRY: Longer bouts: POINTS_TO_WIN (up to 9) and BOUT_TIME are in the
; settings below.
; WATCH: Pause, then Step through the code. In the memory viewer, Zero page
; shows the variables change: the opponent's belt is at $13, the time at $1A.
; NOTE: Labels are not case-sensitive: SCORE and score are the same name.
; NOTE: A branch reaches 127 bytes forward (128 back). To go further, branch
; over a JMP.
; NOTE: File saves the source or a .prg. To play the .prg in another C64
; emulator, type LOAD"GAME",8,1 and then SYS 2064.

; ---------------------------------------------------------------------------
; Settings
; ---------------------------------------------------------------------------
START_BELT   = 0            ; 0 white ... 6 black
POINTS_TO_WIN = 3           ; up to 9 fit on the status line
BOUT_TIME    = $30          ; seconds, in BCD
WALK_SPEED   = 2
CLOSEST      = 16           ; how close the fighters can stand
CPU_RANGE    = 34           ; fighting range where the opponent strikes
SEEN_RANGE   = 50           ; reacts to attacks from nearer than this
LEFT_EDGE    = 12           ; the ends of the floor
RIGHT_EDGE   = 240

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

; ---------------------------------------------------------------------------
; Fighters: poses, actions and the sprites
; ---------------------------------------------------------------------------
SPRITE_DATA = $2000
SHAPES      = SPRITE_DATA/64 ; 128: each pose is 4 shapes (2x2: TL, TR, BL, BR)
P2_BUF      = $3100          ; dynamic mirrored 2x2 buffer for fighter 2
P2_SHAPES   = P2_BUF/64      ; 196..199 (TL, TR, BL, BR facing left)
POSE_GUARD  = 0              ; pose numbers (0..16)
POSE_GUARD2 = 1
POSE_STEP1  = 2
POSE_STEP2  = 3
POSE_CHAMBER = 4
POSE_PUNCH  = 5
POSE_KICK   = 6
POSE_HIGH   = 7
POSE_SWEEP  = 8
POSE_FLY    = 9
POSE_FLIP1  = 10
POSE_FLIP2  = 11
POSE_BLOCK  = 12
POSE_CROUCH = 13
POSE_BOW    = 14
POSE_HIT    = 15
POSE_WIN    = 16

A_IDLE      = 0              ; what a fighter is doing
A_PUNCH     = 1              ; actions 1-5 are attacks, rows of MOVES
A_KICK      = 2
A_HIGH      = 3
A_SWEEP     = 4
A_FLY       = 5              ; flying jump kick (2 points, leaps forward)
A_FLIP      = 6              ; acrobatic backflip away from danger
A_BLOCK     = 7
A_CROUCH    = 8
A_HIT       = 9
A_WIN       = 10
A_STEP      = 11

HIGH        = 1              ; how an attack is defended: crouching ducks it
LOW         = 2              ; blocking does not stop it
FIGHTER_Y   = 192            ; top sprite Y: 42 px tall -> feet & shadows on row 22
P1          = 0              ; fighter numbers: you, and the opponent
P2          = 1

C_FADE_IN   = 68             ; sky band blend characters
C_FADE_OUT  = 69
C_POINT     = 80             ; status bar point circles
C_NOPOINT   = 81
C_AIR_SHAD  = 115            ; 115-117: dynamic ground shadow under airborne leaps
SKY_TOP     = 2              ; the first row of sky, and of BAND_COLORS
MESSAGE_ROW = 4              ; the referee speaks across the upper sky
MUX_BAND    = 13             ; row 15 (line 171): set GREY floor & switch to 2x2 fighters
S_CRANE     = 5              ; distant sunset crane (sky pass only)
S_SUN       = 7              ; setting sun (sky pass only, behind Torii & horizon)
SUN_SHAPE   = 200            ; $3200
CRANE_SHAPE = 201            ; 201-202 ($3240-$32BF)
SCENE_ADDR  = $3300          ; RLE backdrop data between sprites and charset
SUN_X       = 224            ; centred between the grand Torii gate pillars
SUN_Y       = 114            ; glowing sphere cleanly below row 7 dither, resting on horizon

; ---------------------------------------------------------------------------
; Zero page
; ---------------------------------------------------------------------------
frame_count = $02
joy         = $03
fire_armed  = $04
ptr         = $05           ; $05-$06
cptr        = $07           ; $07-$08
tmp         = $09
tmp2        = $0A
tmp3        = $0B
counter     = $0C
src         = $0D           ; $0D-$0E
dst         = $0F           ; $0F-$10
opening     = $11           ; your attack has just missed: a chance to hit back
band        = $12           ; which colour band the interrupt does next
belt        = $13           ; the opponent's belt, 0-6
score       = $14           ; $14-$16 BCD
hiscore     = $17           ; $17-$19
time        = $1A           ; BCD seconds
second      = $1B
pause       = $1C           ; frames the referee holds the fight
outcome     = $1D           ; what the pause is for
music_on    = $1F
dist        = $28           ; how far apart the fighters are
fighter     = $29           ; which fighter a routine is working on
attack_now  = $2A           ; the player started an attack this frame
seed        = $2B           ; $2B-$2C, for RANDOM
sfx_start   = $30
sfx_time    = $33
sfx_wave    = $36
sfx_ad      = $39
sfx_sr      = $3C
sfx_flo     = $3F
sfx_fhi     = $42
sfx_dlo     = $45
sfx_dhi     = $48
mus_tempo   = $50           ; frames per 16th-note step (7 title, 10 calm bow)
mus_step    = $51           ; frames left in this 16th-note step
mus_beat    = $52           ; next 16th-note step in the 2/4 bar (0-7)
mus_chd_pos = $53           ; byte offset in chord list
mus_root    = $54           ; current bar's root note (1-48)
v1_wait     = $55           ; frames until next koto melody note
v1_pos      = $56           ; byte offset in melody list
v1_note     = $57           ; current melody note (0 = rest)
v1_age      = $58           ; frames held (for vibrato)
v1_pw_lo    = $59           ; per-note koto pluck pulse width sweep
v1_pw_hi    = $5A
v1_flo      = $5B           ; voice 1 base frequency
v1_fhi      = $5C
mus_flt     = $5D           ; 6581 filter cutoff ($D416) LFO
mus_flt_dir = $5E
taiko_t     = $5F           ; frames left of taiko noise attack (2 -> 0)
arp_tick    = $60           ; frames until open-fifth koto toggle
arp_step    = $61           ; 0 = root+12, 1 = root+19
v3_koto     = $63           ; 1 while voice 3 is playing koto fifths
mus_mel_ptr = $64           ; $64-$65: active melody list (title or start tune)
mus_chd_ptr = $66           ; $66-$67: active chord list
mus_fade    = $68           ; frames remaining in smooth jingle fade-out
spark_t     = $69           ; frames remaining for impact / clash starburst
spark_col_x = $6A           ; screen column of active starburst ($FF = none)
spark_ink   = $6B           ; starburst colour
crane_xlo   = $6C           ; distant sunset crane position
crane_xhi   = $6D
crane_ptr   = $6E           ; crane wing animation frame
sky_spr_on  = $6F           ; $D015 mask during upper sky (sun + optional crane)
spark_row   = $70           ; screen row of active starburst (18 high, 19 mid, 21 low)

ROW_LO      = $C000
ROW_HI      = $C020
F_X         = $C040         ; each fighter's arena anchor X (12-240; 2x2 sprites
                            ; span F_X+32..F_X+80, centred at F_X+56)
F_ACT       = $C042         ; what it is doing
F_TIMER     = $C044         ; frames left of it
F_POSE      = $C046
F_POINTS    = $C048
F_COLOR     = $C04C
AI_WAIT     = $C050         ; the opponent's thinking time
AI_BACK     = $C051         ; frames it has left of backing off
F_Y         = $C054         ; vertical jump lift above FIGHTER_Y (2 bytes)
F_HIT_DONE  = $C056         ; 1 once this attack's impact has resolved (2 bytes)
F_FLASH     = $C058         ; hit-flash frames remaining (2 bytes)
F_KNOCK     = $C05A         ; smooth multi-frame knockback slide remaining (2 bytes)
ARENA_XLO   = $C060         ; 8 multiplexed arena fighter sprite X lows
ARENA_Y     = $C068         ; 8 multiplexed arena fighter sprite Ys
ARENA_PTR   = $C070         ; 8 multiplexed arena fighter sprite pointers
ARENA_COL   = $C078         ; 8 multiplexed arena fighter sprite colours
ARENA_MSB   = $C080         ; $D010 X bit-8 mask for arena fighters
P2_LAST_POSE = $C081        ; cached pose currently mirrored into P2_BUF
SHADOW_COL  = $C082         ; previous airborne shadow column per fighter (2 bytes)
MIRROR_LUT  = $C100         ; 256-byte multicolour horizontal mirror lookup table

; ---------------------------------------------------------------------------
; START
; ---------------------------------------------------------------------------
        ORG $0810           ; SYS 2064

start:
        SEI
        CLD
        LDA #$7F
        STA $DC0D
        LDA $DC0D
        LDA #$FF
        STA JOYSTICK
        JSR make_row_table
        JSR copy_font
        JSR build_mirror_lut
        JSR init_sound
        LDA #BLACK
        STA VIC+$20
        STA VIC+$21
        LDA #$1E            ; screen $0400, characters $3800
        STA VIC+$18
        LDA #LIGHT_RED      ; fighter skin
        STA VIC+$25
        LDA #BLACK          ; fighter hair, eyes, belt, lapel folds & ground shadows
        STA VIC+$26
        LDA #240
        STA crane_xlo
        LDA #0
        STA crane_xhi
        STA spark_t
        LDA #$FF
        STA P2_LAST_POSE
        STA SHADOW_COL
        STA SHADOW_COL+1
        STA spark_col_x
        LDA #CRANE_SHAPE
        STA crane_ptr
        LDA #%10000000      ; sun visible in sky pass (crane joins during bouts)
        STA sky_spr_on
        LDA #0
        STA band
        STA score
        STA score+1
        STA score+2
        STA hiscore
        STA hiscore+1
        STA hiscore+2
        JSR reset_fighters
        JSR place_fighters
        JSR mux_sky_sprites
        LDA #<irq
        STA $0314
        LDA #>irq
        STA $0315
        LDY band_line       ; a line before the first band (see IRQ)
        DEY
        STY VIC+$12
        LDA VIC+$11
        AND #$7F
        STA VIC+$11
        LDA #1
        STA VIC+$1A
        STA VIC+$19
        LDA VIC+$12
        ORA #1
        STA seed
        STA seed+1
        CLI

main_loop:
        JSR title_screen
        JSR play_game
        JMP main_loop

; == Sunset raster bands & mid-screen sprite multiplexer ==
; Runs 15 times a frame (14 colour bands across rows 2-15, plus IRQ_FRAME at
; line 251). Because rows 15-24 are one uniform grey arena floor, one final
; band (MUX_BAND = 13, line 171) sets $D021 to GREY and immediately switches
; all 8 hardware sprites from the upper-sky sun and crane over to the two
; 2x2 (48x42) multicolour fighters — leaving 76 scanlines of headroom before
; IRQ_FRAME switches back to the sky sprites for the next frame.
; NOTE: PLACE_FIGHTERS writes the ARENA_* tables right after WAIT_FRAME (line
; 251), long before the beam reaches line 171, so the IRQ never sees half an
; update.
irq:
        CLD                 ; the 6502 keeps decimal mode for an interrupt
        LDA #1
        STA VIC+$19
        LDX band
        CPX #BANDS
        BEQ irq_frame
        LDA band_colors,X
        LDY band_line,X     ; wait while the raster is above the band's line:
        DEY                 ; then Y >= $D012 sets the carry
irq_wait:
        CPY VIC+$12
        BCS irq_wait
        STA VIC+$21
        CPX #MUX_BAND       ; row 15 (line 171): switch sprites from sky -> 2x2 fighters
        BNE irq_adv
        JSR mux_arena_sprites
        LDX band
irq_adv:
        INX
        STX band
        LDY band_line,X     ; the line before the next band, or line 251
        CPX #BANDS          ; for the frame's work, which needs no wait
        BEQ irq_next
        DEY
irq_next:
        STY VIC+$12
        JMP $EA81
irq_frame:
        LDA #BLACK          ; the status lines at the top of the next frame
        STA VIC+$21
        JSR mux_sky_sprites
        LDA #0
        STA band
        LDY band_line
        DEY
        STY VIC+$12
        INC frame_count
        JSR music_update
        JSR sfx_update
        JMP $EA81

; Switch VIC-II sprites to upper sky mode: setting sun (7) + sunset crane (5).
mux_sky_sprites:
        LDA #0
        STA VIC+$15
        STA VIC+$1C         ; single-colour hires for sun & crane
        LDA #%10000000      ; sun stretched 2x wide & tall
        STA VIC+$17
        STA VIC+$1D
        LDA #%10100000      ; behind the Torii gate, Mt. Fuji & clouds
        STA VIC+$1B
        LDA #SUN_X
        STA VIC+S_SUN*2
        LDA #SUN_Y
        STA VIC+S_SUN*2+1
        LDA #YELLOW
        STA VIC+$27+S_SUN
        LDA #SUN_SHAPE
        STA SPRITE_PTRS+S_SUN
        LDA crane_xlo
        STA VIC+S_CRANE*2
        LDA #74             ; glides calmly across row 3 twilight sky
        STA VIC+S_CRANE*2+1
        LDA #BLACK
        STA VIC+$27+S_CRANE
        LDA crane_ptr
        STA SPRITE_PTRS+S_CRANE
        LDA crane_xhi
        BEQ mss_msb
        LDA #%00100000
mss_msb:
        STA VIC+$10
        LDA sky_spr_on
        STA VIC+$15
        RTS

; Switch VIC-II sprites to arena fighter mode: all 8 sprites = two 2x2 fighters.
; NOTE: Stepping Y down by 2 alongside X avoids TXA/ASL/TAY on every sprite,
; saving 48 cycles inside the time-critical raster interrupt.
mux_arena_sprites:
        LDA #0
        STA VIC+$15
        STA VIC+$17         ; 1x crisp resolution for fighters
        STA VIC+$1D
        STA VIC+$1B         ; fighters in front of the clean grey arena
        LDA #$FF            ; all 8 sprites multicolour
        STA VIC+$1C
        LDX #7
        LDY #14
mas_loop:
        LDA ARENA_XLO,X
        STA VIC,Y
        LDA ARENA_Y,X
        STA VIC+1,Y
        LDA ARENA_PTR,X
        STA SPRITE_PTRS,X
        LDA ARENA_COL,X
        STA VIC+$27,X
        DEY
        DEY
        DEX
        BPL mas_loop
        LDA ARENA_MSB
        STA VIC+$10
        LDA #$FF            ; enable all 8 fighter sprites
        STA VIC+$15
        RTS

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
        JSR place_fighters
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

; A random number in A. A 16-bit shift register stepped 8 times, so that
; one number says nothing about the next. Keeps X and Y.
random:
        TYA
        PHA
        LDY #8
        LDA seed
rnd_bit:
        ASL
        ROL seed+1
        BCC rnd_next
        EOR #$2D
rnd_next:
        DEY
        BNE rnd_bit
        STA seed
        PLA
        TAY
        LDA seed
        RTS

; == On-the-fly 2x2 sprite mirroring ==
; All 17 poses (68 shapes = 4 KB) live facing right at $2000-$30FF.
; BUILD_MIRROR_LUT builds a 256-byte table at $C100 that reverses the four
; 2-bit multicolour pixels of any byte. Whenever fighter 2 changes pose,
; MIRROR_P2_POSE mirrors its 4 sprites (swapping left/right halves TL<->TR
; and BL<->BR) into the 4-sprite buffer at P2_BUF ($3100-$31FF).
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

; Mirror fighter 2's pose A (0..16) from SPRITE_DATA into P2_BUF ($3100..$31FF).
; Each 2x2 pose is exactly 256 bytes, so its page high byte is >SPRITE_DATA + A.
; P2_SRC_OFF swaps left/right sprite halves (TL<-TR, TR<-TL, BL<-BR, BR<-BL).
mirror_p2_pose:
        STA P2_LAST_POSE
        CLC
        ADC #>SPRITE_DATA
        STA tmp3
        LDA #>P2_BUF
        STA dst+1
        LDA #3
        STA tmp2
mpp_part:
        LDX tmp2
        LDA p2_src_off,X
        STA src
        LDA tmp3
        STA src+1
        LDA p2_dst_off,X
        STA dst
        JSR mirror_one_sprite
        DEC tmp2
        BPL mpp_part
        RTS

mirror_one_sprite:
        LDY #0              ; Y = 0, 3, 6 ... 60 (21 rows of 3 bytes)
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
        JSR draw_scene
        LDA #BOUT_TIME
        STA time
        LDA #0
        STA fire_armed
        STA pause
        STA belt
        STA F_POINTS
        STA F_POINTS+1
        LDA #<title_text
        LDX #>title_text
        JSR print_list
        JSR reset_fighters
        LDA #%10000000      ; sun only on title (keep upper title text clear of the crane)
        STA sky_spr_on
        JSR show_status
        JSR start_music
ts_loop:
        JSR wait_frame
        JSR place_fighters
        LDA frame_count     ; the two fighters breathe and poise for battle
        AND #31
        CMP #16
        LDA #POSE_GUARD
        BCC ts_pose
        LDA #POSE_GUARD2
ts_pose:
        STA F_POSE
        EOR #1              ; slightly out of phase so they look alive
        STA F_POSE+1
        JSR fire_pressed
        BCC ts_loop
        LDA frame_count
        EOR seed
        ORA #1
        STA seed
        JMP silence_music

; ---------------------------------------------------------------------------
; THE GAME
; ---------------------------------------------------------------------------
play_game:
        LDA #0
        STA score
        STA score+1
        STA score+2
        LDA #START_BELT
        STA belt
pg_bout:
        JSR draw_scene
        LDA #0
        STA F_POINTS
        STA F_POINTS+1
        LDA #BOUT_TIME
        STA time
        JSR reset_fighters
        JSR show_status
        JSR start_jingle    ; calm 75 BPM koto start tune with smooth fade-out
        LDA #<begin_text
        LDX #>begin_text
        JSR say
        ; Respectful standing bow (rei) while the koto intro plays & fades out
        LDA #POSE_BOW
        STA F_POSE
        STA F_POSE+1
        LDA #52
        JSR wait_frames
        LDA #POSE_GUARD
        STA F_POSE
        STA F_POSE+1
        LDA #76
        JSR wait_frames
        JSR silence_music   ; SID filter off for crisp gong & bout SFX
        LDA #SFX_GONG
        LDX #2
        JSR sfx_play
        LDA #30
        JSR wait_frames
        JSR clear_message

; One pass per frame: the fighters are drawn, then everyone moves.
pg_loop:
        JSR wait_frame
        JSR place_fighters
        JSR read_joystick
        LDA #0
        STA attack_now
        LDX #P1
        JSR control_player
        LDX #P2
        JSR control_cpu
        LDA #0
        STA opening         ; set again if your attack misses now
        LDX #P1
        JSR update_fighter
        LDX #P2
        JSR update_fighter
        JSR clock
        LDA pause           ; the referee has stopped the fight
        BEQ pg_loop
        DEC pause
        BNE pg_loop
        LDA outcome
        CMP #O_POINT
        BEQ pg_point
        CMP #O_TIME
        BEQ pg_time_up
        JMP pg_loop
pg_point:
        JSR clear_message
        LDA F_POINTS        ; first to POINTS_TO_WIN
        CMP #POINTS_TO_WIN
        BCS pg_won
        LDA F_POINTS+1
        CMP #POINTS_TO_WIN
        BCS pg_lost
        JSR reset_fighters  ; back to the marks, and carry on
        JMP pg_loop
pg_time_up:
        LDA F_POINTS        ; out of time: the leader wins, a draw goes again
        CMP F_POINTS+1
        BEQ pg_draw
        BCS pg_won
        JMP pg_lost
pg_draw:
        LDA #<draw_text
        LDX #>draw_text
        JSR say
        LDA #100
        JSR wait_frames
        JMP pg_bout
pg_won:
        JSR silence_music
        LDX #P1
        JSR fighter_wins
        LDA #<white_wins_text
        LDX #>white_wins_text
        JSR say
        LDX time            ; time left x 100 points
        LDA #0
        JSR add_score
        LDA #150
        JSR wait_frames
        LDA belt            ; a tougher opponent next
        CMP #6
        BCS pg_next
        INC belt
pg_next:
        JMP pg_bout
pg_lost:
        JSR silence_music
        LDX #P2
        JSR fighter_wins
        LDA #<red_wins_text
        LDX #>red_wins_text
        JSR say
        LDA #150
        JSR wait_frames
        LDA #<over_text
        LDX #>over_text
        JSR say
        JSR update_hiscore
        JSR show_status     ; a new high score shows at once
        LDA #35             ; brief pause, then fire returns straight to the title
        JSR wait_frames
        LDA #0
        STA fire_armed
        LDA #90
        STA counter
pg_over_wait:
        JSR wait_frame
        JSR place_fighters
        JSR fire_pressed
        BCS pg_over_done
        DEC counter
        BNE pg_over_wait
pg_over_done:
        RTS

O_POINT     = 1             ; why the referee stopped the fight
O_TIME      = 2

; Both fighters back on their marks, on guard.
reset_fighters:
        LDA #86
        STA F_X
        LDA #174
        STA F_X+1
        LDA #WHITE
        STA F_COLOR
        LDA #RED
        STA F_COLOR+1
        LDX #1
rf_loop:
        LDA #A_IDLE
        STA F_ACT,X
        LDA #0
        STA F_TIMER,X
        STA F_POSE,X
        STA F_Y,X
        STA F_HIT_DONE,X
        STA F_FLASH,X
        STA F_KNOCK,X
        DEX
        BPL rf_loop
        JSR clear_air_shadows
        JSR clear_spark_char
        LDA #0
        STA spark_t
        LDA #14
        STA AI_WAIT
        LDA #0
        STA AI_BACK
        LDA #50
        STA second
        LDA #%10100000      ; sun (7) and sunset crane (5) in upper sky pass
        STA sky_spr_on
        RTS

fighter_wins:               ; fighter X raises his arms
        LDA #A_WIN
        STA F_ACT,X
        LDA #POSE_WIN
        STA F_POSE,X
        TXA
        EOR #1
        TAY
        LDA #A_HIT
        STA F_ACT,Y
        LDA #POSE_HIT
        STA F_POSE,Y
        LDA #SFX_WIN
        LDX #2
        JMP sfx_play

; The bout clock: a second every 50 frames, stopped while the referee talks.
clock:
        LDA pause
        BNE ck_done
        DEC second
        BNE ck_done
        LDA #50
        STA second
        SED
        LDA time
        SEC
        SBC #1
        STA time
        CLD
        JSR show_time
        LDA time
        BNE ck_done
        LDA #O_TIME
        STA outcome
        LDA #60
        STA pause
        LDA #<time_text
        LDX #>time_text
        JMP say
ck_done:
        RTS

; == Run-length encoded sunset scene ==
; The 920 cells of rows 2-24 (sky, Mt. Fuji, Torii gate, pagoda, bay and
; blank grey floor) would take 1,840 bytes uncompressed. Storing consecutive
; identical cells as (count, char, colour) triples packs the whole backdrop
; into 655 bytes at SCENE_RLE, ending on a zero count.
; NOTE: SCREEN+80 ($0450) and COLORS+80 ($D850) share the same low byte, so
; advancing both pointers once per run keeps them in lockstep and avoids
; 16-bit increments inside the inner fill loop.
draw_scene:
        LDX #79             ; clear the two status rows at the top
ds_status_clr:
        LDA #32
        STA SCREEN,X
        LDA #WHITE
        STA COLORS,X
        DEX
        BPL ds_status_clr
        LDA #<scene_rle
        STA src
        LDA #>scene_rle
        STA src+1
        LDA #<(SCREEN+80)   ; row 2, column 0
        STA ptr
        STA cptr
        LDA #>(SCREEN+80)
        STA ptr+1
        LDA #>(COLORS+80)
        STA cptr+1
ds_rle_run:
        LDY #0
        LDA (src),Y         ; run length 1-255 (0 = end of scene)
        BEQ ds_rle_done
        STA counter
        INY
        LDA (src),Y         ; character code
        STA tmp2
        INY
        LDA (src),Y         ; colour RAM byte
        STA tmp3
        LDA src             ; advance src by 3 bytes
        CLC
        ADC #3
        STA src
        BCC ds_rle_fill_init
        INC src+1
ds_rle_fill_init:
        LDY counter         ; fill offsets counter-1 down to 0 (safe for 1..255)
ds_rle_fill:
        DEY
        LDA tmp2
        STA (ptr),Y
        LDA tmp3
        STA (cptr),Y
        CPY #0
        BNE ds_rle_fill
        LDA ptr             ; advance both pointers once per run
        CLC
        ADC counter
        STA ptr
        STA cptr
        BCC ds_rle_run
        INC ptr+1
        INC cptr+1
        JMP ds_rle_run
ds_rle_done:
        RTS

; ---------------------------------------------------------------------------
; STATUS AND MESSAGES
; ---------------------------------------------------------------------------
show_status:
        LDA #<status_text
        LDX #>status_text
        JSR print_list
        LDY belt            ; the opponent's belt, in its colour
        LDA belt_colors,Y
        STA tmp
        TYA
        ASL
        ASL
        ASL
        ASL                 ; 16 bytes a name
        TAX
        LDY #0
ss_belt:
        LDA belt_names,X
        AND #$3F
        STA SCREEN+40+28,Y
        LDA tmp
        STA COLORS+40+28,Y
        INX
        INY
        CPY #12
        BNE ss_belt
        LDX #hiscore+2
        LDY #40+17
        LDA #3
        JSR print_bcd
        JSR show_points
        JSR show_time
show_score:
        LDX #score+2
        LDY #40+6
        LDA #3
        ; fall through

print_bcd:                  ; A bytes of BCD from zero page X down, at SCREEN + Y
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

show_time:
        LDX #time
        LDY #21
        LDA #1
        JMP print_bcd

; Each fighter's points as filled or empty circles: white's after WHITE,
; red's in light red, ending just before RED.
show_points:
        LDX #POINTS_TO_WIN-1
sp_loop:
        LDA #C_NOPOINT
        CPX F_POINTS
        BCS sp_white
        LDA #C_POINT
sp_white:
        STA SCREEN+6,X
        LDA #C_NOPOINT
        CPX F_POINTS+1
        BCS sp_red
        LDA #C_POINT
sp_red:
        STA SCREEN+33-POINTS_TO_WIN,X
        LDA #LIGHT_RED
        STA COLORS+33-POINTS_TO_WIN,X
        DEX
        BPL sp_loop
        RTS

add_score:                  ; score += A (tens, units) + X (thousands, hundreds), BCD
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
        JMP show_score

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

; The referee's words, across a row of the sky.
say:
        PHA
        TXA
        PHA
        JSR clear_message
        PLA
        TAX
        PLA
        JMP print
clear_message:
        LDY #35             ; restore purple/blue dither across cols 7..35 (preserve pagoda spire at col 4)
cm_loop:
        LDA #C_FADE_OUT
        STA SCREEN+MESSAGE_ROW*40,Y
        LDA #BLUE
        STA COLORS+MESSAGE_ROW*40,Y
        DEY
        CPY #7
        BCS cm_loop
        RTS

; ---------------------------------------------------------------------------
; THE FIGHTERS
; ---------------------------------------------------------------------------
; Is fighter X busy with something that cannot be interrupted?
; Carry set if so.
busy:
        LDA F_ACT,X
        BEQ by_free         ; idle
        CMP #A_FLIP+1       ; attacks (1-5) and backflip (6) cannot be interrupted
        BCC by_busy
        CMP #A_HIT
        BCC by_free         ; blocking or crouching
        CMP #A_STEP
        BEQ by_free
by_busy:
        SEC
        RTS
by_free:
        CLC
        RTS

; Start attack or flip A for fighter X.
start_attack:
        STA F_ACT,X
        LDA #0
        STA F_HIT_DONE,X
        STA F_Y,X
        LDA F_ACT,X
        CMP #A_FLIP
        BNE sa_move
        LDA #14             ; backflip lasts 14 frames
        STA F_TIMER,X
        TXA
        PHA
        LDA #SFX_LEAP       ; voice 0 for P1, voice 1 for P2
        JSR sfx_play
        PLA
        TAX
        RTS
sa_move:
        JSR move_row        ; Y = the attack's row in MOVES
        LDA moves+1,Y       ; snappy, consistent strike timing at every belt
        STA F_TIMER,X
        TXA
        PHA
        LDA F_ACT,X
        CMP #A_FLY
        BEQ sa_leap_sfx
        LDA #SFX_WHOOSH
        BNE sa_sfx
sa_leap_sfx:
        LDA #SFX_LEAP
sa_sfx:
        JSR sfx_play        ; voice X (0 for P1, 1 for P2) -> never cuts off voice 2 hits
        PLA
        TAX
        RTS

; Y = 6 x (action - 1): the row of MOVES for fighter X's attack.
move_row:
        LDA F_ACT,X
        SEC
        SBC #1
        STA tmp
        ASL
        ADC tmp             ; x 3
        ASL                 ; x 6
        TAY
        RTS

; You: 8-way + Fire controls in the style of International Karate.
control_player:
        LDA joy
        AND #JOY_FIRE
        BNE cp_live
        LDA #1              ; let go, even in a pause or a move: ready again
        STA fire_armed
cp_live:
        LDA pause
        BNE cp_done
        JSR busy
        BCS cp_done
        LDA joy
        AND #JOY_FIRE
        BEQ cp_move
        LDA fire_armed      ; an attack needs a fresh press of fire; while
        BEQ cp_move         ; still held, keep walking, blocking and ducking
        LDA #0
        STA fire_armed
        LDA joy
        AND #JOY_UP+JOY_RIGHT
        CMP #JOY_UP+JOY_RIGHT
        BNE cp_chk_dirs
        LDY #A_FLY          ; up + towards + fire: flying jump kick (2 pts)!
        BNE cp_attack
cp_chk_dirs:
        LDA joy             ; LSR moves out up, down, left, right in turn
        LDY #A_HIGH
        LSR                 ; up: high kick (2 pts)
        BCS cp_attack
        LDY #A_SWEEP
        LSR                 ; down: foot sweep (beats block)
        BCS cp_attack
        LDY #A_FLIP
        LSR                 ; left (away): acrobatic backflip evade!
        BCS cp_flip
        LDY #A_KICK
        LSR                 ; right (towards): front kick (beats crouch)
        BCS cp_attack
        LDY #A_PUNCH        ; no direction: quick jab
cp_attack:
        TYA
        STA attack_now      ; the opponent may react
        JMP start_attack
cp_flip:
        TYA
        JMP start_attack
cp_move:
        LDA joy
        LDY #A_BLOCK
        LSR
        BCS cp_hold
        LDY #A_CROUCH
        LSR
        BCS cp_hold
        LSR
        BCS cp_back
        LSR
        BCS cp_forward
        LDA #A_IDLE
        STA F_ACT,X
cp_done:
        RTS
cp_hold:
        TYA
        STA F_ACT,X
        RTS
cp_back:
        LDA F_X
        CMP #LEFT_EDGE+WALK_SPEED
        BCC cp_still
        SEC
        SBC #WALK_SPEED
        STA F_X
        JMP cp_stepping
cp_forward:
        LDA F_X+1
        SEC
        SBC F_X
        CMP #CLOSEST+WALK_SPEED
        BCC cp_still
        LDA F_X
        CLC
        ADC #WALK_SPEED
        STA F_X
cp_stepping:
        LDA #A_STEP
        STA F_ACT,X
        RTS
cp_still:
        LDA #A_IDLE
        STA F_ACT,X
        RTS

; == The opponent ==
; Fights actively from White Belt up: closes in at full speed, mixes punches,
; front kicks, sweeps, high kicks and mid-range flying kicks, reads your guard,
; backflips out of tight corners, and punishes whiffs and blocked strikes.
control_cpu:
        LDA pause
        BNE cc_done
        JSR busy
        BCS cc_done
        LDA F_X+1
        SEC
        SBC F_X
        STA dist
        LDA attack_now      ; you just threw an attack: react?
        BNE cc_seen
        LDA opening         ; you just missed or got blocked: counter-attack!
        BEQ cc_no_chance
        LDA dist
        CMP #CPU_RANGE+2
        BCS cc_no_chance
        JSR random
        LDY belt
        CMP belt_counter,Y
        BCS cc_no_chance
        LDA #A_PUNCH        ; quick jab up close, front kick at range
        LDY dist
        CPY #24
        BCC cc_strike
        LDA #A_KICK
cc_strike:
        JSR start_attack
        LDY belt
        LDA belt_wait,Y
        STA AI_WAIT
        RTS
cc_seen:
        LDA dist
        CMP #SEEN_RANGE
        BCS cc_no_chance
        JSR random
        LDY belt
        CMP belt_react,Y
        BCS cc_no_chance
        LDA attack_now
        LDY #A_CROUCH       ; duck punches, high kicks and flying kicks
        CMP #A_PUNCH
        BEQ cc_defend
        CMP #A_HIGH
        BEQ cc_defend
        CMP #A_FLY
        BEQ cc_defend
        LDY #A_BLOCK        ; block front kicks
        CMP #A_KICK
        BEQ cc_defend
        LDA dist            ; sweep coming: beat it with a quick punch or backflip!
        CMP #25
        BCS cc_flip_away
        LDA #A_PUNCH
        JMP start_attack
cc_flip_away:
        LDA #A_FLIP
        JMP start_attack
cc_defend:
        TYA
        STA F_ACT,X
cc_done:
        RTS
cc_no_chance:
        LDA F_ACT,X         ; defending: hold only while player is still mid-attack
        CMP #A_BLOCK
        BEQ cc_hold
        CMP #A_CROUCH
        BNE cc_think
cc_hold:
        LDA F_ACT
        BEQ cc_post_def
        CMP #A_FLY+1
        BCC cc_done
cc_post_def:
        LDA #0              ; player finished: drop guard and think immediately!
        STA AI_WAIT
        LDA #A_IDLE
        STA F_ACT,X
cc_think:
        LDA AI_BACK         ; short tactical step-back for footsies
        BEQ cc_wait
        DEC AI_BACK
        LDA F_X+1
        CMP #RIGHT_EDGE-WALK_SPEED
        BCS cc_stop_back
        CLC
        ADC #WALK_SPEED
        STA F_X+1
        JMP cc_step
cc_stop_back:
        LDA #0
        STA AI_BACK
        JMP cc_idle
cc_wait:
        LDA AI_WAIT
        BEQ cc_decide
        DEC AI_WAIT
        ; Even while waiting between strikes, keep closing if far away!
        LDA dist
        CMP #CPU_RANGE+14
        BCS cc_walk_in
cc_idle:
        LDA #A_IDLE
        STA F_ACT,X
        RTS
cc_decide:
        LDA dist
        CMP #CPU_RANGE      ; inside fighting range (< 34)? Strike!
        BCC cc_close
        CMP #48             ; mid-range (34-47): chance for a dramatic flying kick!
        BCS cc_walk_in
        JSR random
        LDY belt
        CMP belt_fly,Y
        BCS cc_walk_in
        LDA #A_FLY
        JMP cc_do_strike
cc_walk_in:
        LDA F_X+1
        SEC
        SBC F_X
        CMP #CLOSEST+WALK_SPEED
        BCC cc_idle
        LDA F_X+1
        SEC
        SBC #WALK_SPEED
        STA F_X+1
cc_step:
        LDA #A_STEP
        STA F_ACT,X
        RTS
cc_close:
        JSR random          ; in striking range: attack frequently!
        LDY belt
        CMP belt_attack,Y
        BCS cc_crowded
        JSR random          ; pick a range-appropriate karate move
        AND #7
        TAY
        LDA dist
        CMP #24
        BCC cc_pick_close
        LDA cpu_far_attacks,Y
        BNE cc_got_move
cc_pick_close:
        LDA cpu_attacks,Y
cc_got_move:
        STA tmp3
        LDA F_ACT           ; punish blocking with sweep, crouching with front kick
        LDY #A_SWEEP
        CMP #A_BLOCK
        BEQ cc_notice
        LDY #A_KICK
        CMP #A_CROUCH
        BNE cc_throw
cc_notice:
        JSR random
        STY tmp2
        LDY belt
        CMP belt_react,Y
        BCS cc_throw
        LDA tmp2
        STA tmp3
cc_throw:
        LDA tmp3
cc_do_strike:
        JSR start_attack
        LDY belt
        LDA belt_wait,Y
        STA AI_WAIT
        RTS
cc_crowded:
        LDA dist            ; very close: occasional crisp backstep or backflip
        CMP #CLOSEST+6
        BCS cc_walk_or_idle
        JSR random
        CMP #28
        BCC cc_cr_act
        JMP cc_idle
cc_cr_act:
        CMP #8
        BCC cc_flip_out
        AND #7
        CLC
        ADC #5              ; brief 5-12 frame footsie step-back
        STA AI_BACK
        JMP cc_idle
cc_flip_out:
        LDA #A_FLIP
        JMP cc_do_strike
cc_walk_or_idle:
        LDA dist
        CMP #26
        BCC cc_cr_idle
        JMP cc_walk_in
cc_cr_idle:
        JMP cc_idle

; Move fighter X's action on a frame, update jump arcs, knockback slide, hit flash & active strike windows.
update_fighter:
        LDA F_FLASH,X
        BEQ uf_no_flash
        DEC F_FLASH,X
uf_no_flash:
        LDA F_KNOCK,X       ; smooth multi-frame recoil slide instead of teleporting
        BEQ uf_no_knock
        DEC F_KNOCK,X
        JSR push_back_2
uf_no_knock:
        LDA F_ACT,X
        BEQ uf_guard
        CMP #A_FLIP
        BEQ uf_flip
        CMP #A_FLY+1
        BCC uf_attack
        TAY
        LDA action_pose,Y   ; still poses: block, crouch, hit, win
        CPY #A_STEP
        BNE uf_set
        LDA pause           ; stepping: fluid 4-phase martial footwork cycle
        BNE uf_guard
        LDA frame_count
        LSR
        LSR
        AND #3
        TAY
        LDA walk_poses,Y
        JMP uf_set
uf_guard:
        LDA #0
        STA F_Y,X
        LDA pause           ; calm breathing guard rhythm while active
        BNE uf_guard_still
        TXA
        ASL
        ASL
        ASL
        CLC
        ADC frame_count
        AND #16
        BEQ uf_guard_still
        LDA #POSE_GUARD2
        JMP uf_set
uf_guard_still:
        LDA #POSE_GUARD
uf_set:
        STA F_POSE,X
        LDA F_ACT,X
        CMP #A_HIT          ; a hit fighter slides back briefly & recovers
        BNE uf_done
        LDA pause
        BNE uf_done
        DEC F_TIMER,X
        BNE uf_done
        LDA #A_IDLE
        STA F_ACT,X
uf_done:
        RTS

; Acrobatic backflip: hops in a parabolic arc with inverted mid-air somersault!
uf_flip:
        LDY F_TIMER,X
        LDA flip_arc-1,Y
        STA F_Y,X
        LDA #POSE_FLIP1     ; launch / landing tuck
        CPY #5
        BCC uf_flip_pose
        CPY #11
        BCS uf_flip_pose
        LDA #POSE_FLIP2     ; inverted peak of the somersault!
uf_flip_pose:
        STA F_POSE,X
        LDA pause
        BNE uf_flip_cnt
        JSR push_back_2
uf_flip_cnt:
        DEC F_TIMER,X
        BNE uf_done
        LDA #0
        STA F_Y,X
        LDA #A_IDLE
        STA F_ACT,X
        RTS

uf_attack:
        JSR move_row
        LDA F_ACT,X
        CMP #A_FLY
        BNE uf_ground_atk
        ; Flying jump kick: follow parabolic arc & lunge forward through the air
        TYA
        PHA
        LDY F_TIMER,X
        LDA fly_arc-1,Y
        STA F_Y,X
        LDA pause
        BNE uf_fly_nomove
        LDA F_TIMER,X
        CMP #5
        BCC uf_fly_nomove
        JSR lunge_fwd_2
uf_fly_nomove:
        PLA
        TAY
uf_ground_atk:
        ; Brief chamber/wind-up, then forward snap-lunge into full strike extension
        LDA moves+2,Y
        CLC
        ADC #2
        CMP F_TIMER,X
        BCS uf_strike_snap
        LDA F_ACT,X         ; Y still has to point at this move's row
        CMP #A_SWEEP
        BEQ uf_coil
        CMP #A_FLY
        BEQ uf_coil
        LDA #POSE_CHAMBER
        BNE uf_set_atk_pose
uf_coil:
        LDA #POSE_CROUCH
        BNE uf_set_atk_pose
uf_strike_snap:
        BNE uf_strike_pose  ; on the exact snap frame, lunge forward 2 px!
        LDA F_ACT,X
        CMP #A_FLY
        BEQ uf_strike_pose
        LDA pause
        BNE uf_strike_pose
        TYA
        PHA
        JSR lunge_fwd_2
        PLA
        TAY
uf_strike_pose:
        LDA moves,Y
uf_set_atk_pose:
        STA F_POSE,X
        ; 3-frame active hit window: hit_start, hit_start-1, hit_start-2
        LDA F_HIT_DONE,X
        BNE uf_count
        LDA F_TIMER,X
        CMP moves+2,Y
        BEQ uf_do_hit
        BCS uf_count
        LDA moves+2,Y
        SEC
        SBC #2
        CMP F_TIMER,X
        BEQ uf_do_hit
        BCC uf_do_hit
        JMP uf_count
uf_do_hit:
        STY tmp3
        JSR resolve_attack
uf_count:
        DEC F_TIMER,X
        BNE uf_cnt_done
        LDA #0
        STA F_Y,X
        STA F_ACT,X
uf_cnt_done:
        RTS

; Move fighter X forward by 2 pixels (without passing through the opponent).
lunge_fwd_2:
        LDA F_X+1
        SEC
        SBC F_X
        CMP #CLOSEST+2
        BCC lf_done
        CPX #P1
        BNE lf_p2
        LDA F_X
        CLC
        ADC #2
        STA F_X
        RTS
lf_p2:
        LDA F_X+1
        SEC
        SBC #2
        STA F_X+1
lf_done:
        RTS

; Push fighter X backward by 2 pixels (clamped to arena edges).
push_back_2:
        CPX #P1
        BNE pb_p2
        LDA F_X
        CMP #LEFT_EDGE+2
        BCC pb_done
        SEC
        SBC #2
        STA F_X
        RTS
pb_p2:
        LDA F_X+1
        CMP #RIGHT_EDGE-2
        BCS pb_done
        CLC
        ADC #2
        STA F_X+1
pb_done:
        RTS

; Fighter X's attack checks reach, mutual clash, block, crouch, backflip evade, or clean hit!
resolve_attack:
        STX fighter
        LDA pause
        BEQ ra_live
        JMP ra_done         ; the referee is already talking
ra_live:
        LDA F_X+1
        SEC
        SBC F_X
        LDY tmp3
        CMP moves+3,Y       ; out of reach?
        BCC ra_in_reach
        JMP ra_missed
ra_in_reach:
        LDA #1
        STA F_HIT_DONE,X
        TXA
        EOR #1
        TAX                 ; X = the defender now
        LDA F_ACT,X
        CMP #A_HIT          ; already down?
        BEQ ra_done_j
        CMP #A_WIN
        BNE ra_chk_flip
ra_done_j:
        JMP ra_done
ra_chk_flip:
        ; Mid-air backflip cleanly evades ground attacks
        CMP #A_FLIP
        BNE ra_not_flip
        LDA F_Y,X
        CMP #6
        BCC ra_not_flip
        JMP ra_missed
ra_not_flip:
        ; Simultaneous strike clash! If defender is also throwing an attack, CLANG!
        LDA F_ACT,X
        BEQ ra_not_clash
        CMP #A_FLY+1
        BCS ra_not_clash
        LDA #A_IDLE         ; both attacks bounce off in a dramatic IK clash!
        STA F_ACT
        STA F_ACT+1
        LDA #0
        STA F_Y
        STA F_Y+1
        LDA #6
        STA F_FLASH
        STA F_FLASH+1
        LDX #P1             ; immediate 2-px recoil + smooth 3-frame slide apart
        JSR push_back_2
        LDA #3
        STA F_KNOCK
        LDX #P2
        JSR push_back_2
        LDA #3
        STA F_KNOCK+1
        LDA #WHITE          ; bright white clash spark burst (mid height)
        LDY #19
        JSR trigger_spark
        LDA #SFX_CLASH
        LDX #2
        JSR sfx_play
        JMP ra_done
ra_not_clash:
        LDA F_ACT,X
        CMP #A_CROUCH
        BNE ra_not_ducking
        LDA moves+4,Y       ; ducking: high & flying attacks sail right over!
        AND #HIGH
        BNE ra_missed
        JMP ra_hit
ra_not_ducking:
        CMP #A_BLOCK
        BNE ra_hit
        LDA moves+4,Y       ; blocking stops all but a sweep
        AND #LOW
        BNE ra_hit
        ; Clean block: smooth knockback on attacker and a counter opening!
        LDX fighter
        JSR push_back_2
        LDA #2
        STA F_KNOCK,X
        LDA #CYAN           ; crisp blue-white guard spark (mid height)
        LDY #19
        JSR trigger_spark
        LDA #SFX_BLOCK
        LDX #2
        JSR sfx_play
ra_missed:
        LDX fighter         ; player missed or was blocked: CPU gets a counter window
        BNE ra_done
        INC opening
ra_done:
        LDX fighter
        RTS
ra_hit:
        LDA #A_HIT
        STA F_ACT,X
        LDA #40
        STA F_TIMER,X
        LDA #0
        STA F_Y,X
        LDA #8              ; bright yellow impact flash!
        STA F_FLASH,X
        ; Smooth knockback recoil (2 px immediately + 4 frames x 2 px = 10 px)
        JSR push_back_2
        LDA #4
        STA F_KNOCK,X
        ; Impact spark row matches high (18), mid (19) or low sweep (21) strike
        LDY tmp3
        LDA moves+4,Y
        AND #HIGH
        BEQ ra_chk_low_spk
        LDY #18
        BNE ra_do_spk
ra_chk_low_spk:
        LDA moves+4,Y
        AND #LOW
        BEQ ra_mid_spk
        LDY #21
        BNE ra_do_spk
ra_mid_spk:
        LDY #19
ra_do_spk:
        LDA #YELLOW
        JSR trigger_spark
        LDY tmp3            ; restore move row index after trigger_spark
        LDX fighter         ; points to the attacker
        LDA F_POINTS,X
        CLC
        ADC moves+5,Y
        STA F_POINTS,X
        CPX #P1
        BNE ra_announce
        LDA moves+5,Y       ; you scored: 500, or 1000 for a 2-point move
        CMP #2
        LDA #$00
        LDX #$05
        BCC ra_points
        LDX #$10
ra_points:
        JSR add_score
        LDX fighter
ra_announce:
        JSR show_points
        LDA #SFX_HIT
        LDX #2
        JSR sfx_play
        LDA #O_POINT
        STA outcome
        LDA #70
        STA pause
        LDA fighter
        BNE ra_red
        LDY tmp3
        LDA moves+5,Y
        CMP #2
        BCS ra_white2
        LDA #<white_point_text
        LDX #>white_point_text
        JMP ra_say
ra_white2:
        LDA #<white_two_text
        LDX #>white_two_text
        JMP ra_say
ra_red:
        LDY tmp3
        LDA moves+5,Y
        CMP #2
        BCS ra_red2
        LDA #<red_point_text
        LDX #>red_point_text
        JMP ra_say
ra_red2:
        LDA #<red_two_text
        LDX #>red_two_text
ra_say:
        JSR say
        LDX fighter
        RTS

; Spawn a brief impact / clash starburst on screen row Y (colour in A)
; between the two fighters on the clean grey arena.
trigger_spark:
        STA spark_ink
        STY tmp
        JSR clear_spark_char
        LDA tmp
        STA spark_row
        LDA F_X             ; screen column of midpoint = ((F_X + F_X+1)/2 + 56 - 24) / 8
        CLC
        ADC F_X+1
        ROR
        LSR
        LSR
        LSR
        CLC
        ADC #4              ; the 32 pixels, in columns
        CMP #38
        BCC ts_col_ok
        LDA #38
ts_col_ok:
        STA spark_col_x
        LDX spark_row
        LDA ROW_LO,X
        STA ptr
        STA cptr
        LDA ROW_HI,X
        STA ptr+1
        CLC
        ADC #>(COLORS-SCREEN)
        STA cptr+1
        LDY spark_col_x
        LDA #'*'
        STA (ptr),Y
        LDA spark_ink
        STA (cptr),Y
        LDA #6
        STA spark_t
        RTS

clear_spark_char:
        LDY spark_col_x
        BMI csc_done
        LDX spark_row
        LDA ROW_LO,X
        STA ptr
        STA cptr
        LDA ROW_HI,X
        STA ptr+1
        CLC
        ADC #>(COLORS-SCREEN)
        STA cptr+1
        LDA #32
        STA (ptr),Y
        LDA #BLACK
        STA (cptr),Y
        LDA #$FF
        STA spark_col_x
csc_done:
        RTS

clear_air_shadows:
        LDX #1
cas_loop:
        LDY SHADOW_COL,X
        BMI cas_next
        LDA #32
        STA SCREEN+22*40,Y
        STA SCREEN+22*40+1,Y
        STA SCREEN+22*40+2,Y
        LDA #$FF
        STA SHADOW_COL,X
cas_next:
        DEX
        BPL cas_loop
        RTS

; == Four sprites (2x2) per fighter + dynamic airborne shadows + sky crane ==
; P1 uses arena sprites 0..3 (TL, TR, BL, BR); P2 uses arena sprites 4..7.
; The raster interrupt switches all 8 VIC-II sprites to ARENA_* at row 15.
place_fighters:
        ; Mirror P2's current pose on demand into P2_BUF (shapes 196..199)
        LDA F_POSE+1
        CMP P2_LAST_POSE
        BEQ pf_p2_ready
        JSR mirror_p2_pose
pf_p2_ready:
        ; Expire character starburst when its timer runs out
        LDA spark_t
        BEQ pf_build
        DEC spark_t
        BNE pf_build
        JSR clear_spark_char
pf_build:
        JSR clear_air_shadows ; both, before either new one is drawn
        LDA #0
        STA tmp2            ; $D010 bit-8 mask across arena sprites 0..7
        LDX #1
pf_fighter:
        ; Choose base sprite index: 0 for P1, 4 for P2
        TXA
        ASL
        ASL
        STA tmp3            ; base sprite slot (0 or 4)
        ; Set the 4 sprite shape pointers (TL, TR, BL, BR)
        CPX #P1
        BNE pf_p2_ptrs
        LDA F_POSE          ; P1 pose * 4 + SHAPES (128..195)
        ASL
        ASL
        CLC
        ADC #SHAPES
        BNE pf_store_ptrs
pf_p2_ptrs:
        LDA #P2_SHAPES      ; P2 mirrored buffer (196..199)
pf_store_ptrs:
        LDY tmp3
        STA ARENA_PTR,Y
        CLC
        ADC #1
        STA ARENA_PTR+1,Y
        ADC #1
        STA ARENA_PTR+2,Y
        ADC #1
        STA ARENA_PTR+3,Y
        ; Colour (with crisp YELLOW <-> gi impact flash)
        LDA F_COLOR,X
        LDY F_FLASH,X
        BEQ pf_col_ok
        TYA
        AND #2
        BEQ pf_col_norm
        LDA #YELLOW
        BNE pf_col_ok
pf_col_norm:
        LDA F_COLOR,X
pf_col_ok:
        LDY tmp3
        STA ARENA_COL,Y
        STA ARENA_COL+1,Y
        STA ARENA_COL+2,Y
        STA ARENA_COL+3,Y
        ; Left column X = F_X + 32 (sprites +0 and +2)
        LDA F_X,X
        CLC
        ADC #32
        STA ARENA_XLO,Y
        STA ARENA_XLO+2,Y
        BCC pf_right_x
        LDA tmp2
        ORA left_msb_mask,X
        STA tmp2
pf_right_x:
        ; Right column X = F_X + 56 (sprites +1 and +3)
        LDA F_X,X
        CLC
        ADC #56
        STA ARENA_XLO+1,Y
        STA ARENA_XLO+3,Y
        BCC pf_set_y
        LDA tmp2
        ORA right_msb_mask,X
        STA tmp2
pf_set_y:
        ; Top row Y = FIGHTER_Y - F_Y; bottom row Y = top + 21
        LDA #FIGHTER_Y
        SEC
        SBC F_Y,X
        STA ARENA_Y,Y
        STA ARENA_Y+1,Y
        CLC
        ADC #21
        STA ARENA_Y+2,Y
        STA ARENA_Y+3,Y
        ; Dynamic airborne ground shadow on row 22 whenever fighter leaps!
        LDA F_Y,X
        BEQ pf_next_f
        ; Column centred under the 48-px fighter: (F_X + 20) / 8
        LDA F_X,X
        CLC
        ADC #20
        ROR                 ; brings in the carry: the sum can pass 255
        LSR
        LSR
        CMP #36
        BCC pf_sh_ok
        LDA #36
pf_sh_ok:
        STA SHADOW_COL,X
        TAY
        LDA #C_AIR_SHAD
        STA SCREEN+22*40,Y
        LDA #C_AIR_SHAD+1
        STA SCREEN+22*40+1,Y
        LDA #C_AIR_SHAD+2
        STA SCREEN+22*40+2,Y
        LDA #BLACK
        STA COLORS+22*40,Y
        STA COLORS+22*40+1,Y
        STA COLORS+22*40+2,Y
pf_next_f:
        DEX
        BMI pf_done_f
        JMP pf_fighter
pf_done_f:
        LDA tmp2
        STA ARENA_MSB
        ; Distant sunset crane (sky sprite 5): drifts slowly right-to-left across the sky
        LDA frame_count
        AND #3
        BNE pf_crane_anim
        LDA crane_xlo
        BNE pf_crane_dec
        DEC crane_xhi
pf_crane_dec:
        DEC crane_xlo
        LDA crane_xhi
        BPL pf_crane_anim
        LDA #<344           ; wrap back to the right edge
        STA crane_xlo
        LDA #>344
        STA crane_xhi
pf_crane_anim:
        LDA frame_count
        LSR
        LSR
        LSR
        LSR
        AND #1
        CLC
        ADC #CRANE_SHAPE
        STA crane_ptr
        RTS

; ---------------------------------------------------------------------------
; HELPERS
; ---------------------------------------------------------------------------
make_row_table:             ; the address of each screen row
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

copy_font:                  ; letters and digits from the character ROM
        LDA $01
        PHA
        AND #%11111011      ; the ROM appears at $D000 while bit 2 is off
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

print_list:                 ; print messages until a row of $FF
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

print:                      ; row, column, colour, text, zero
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
        AND #$3F            ; PETSCII letters to screen codes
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

; == Three-voice East-Asian SID music & smooth fade-out ==
; Plays Sunset Katana (107 BPM) on the title screen and a calmer pentatonic
; koto bow tune (75 BPM, ending on $FE) before each bout:
; - Voice 1: plucked koto lead (narrow->wide pulse sweep + held-note vibrato)
; - Voice 2: syncopated martial bass through the 6581 low-pass filter
; - Voice 3: taiko drum (2-frame noise hit -> deep triangle) & koto fifths
; NOTE: SILENCE_MUSIC clears MUSIC_ON first so the raster IRQ stops touching
; SID registers before we zero them and hand all 3 voices back to bout SFX.
start_music:
        LDA #<melody
        STA mus_mel_ptr
        LDA #>melody
        STA mus_mel_ptr+1
        LDA #<dojo_chords
        STA mus_chd_ptr
        LDA #>dojo_chords
        STA mus_chd_ptr+1
        LDA #7              ; 7 frames/16th (~107 BPM) for Sunset Katana
        STA mus_tempo
        LDA #2
        BNE sm_begin

start_jingle:
        LDA #<dojo_start_mel
        STA mus_mel_ptr
        LDA #>dojo_start_mel
        STA mus_mel_ptr+1
        LDA #<dojo_start_chd
        STA mus_chd_ptr
        LDA #>dojo_start_chd
        STA mus_chd_ptr+1
        LDA #10             ; calm 75 BPM ceremonial koto intro
        STA mus_tempo
        LDA #12             ; unhurried breath before the first koto note
sm_begin:
        PHA
        JSR silence_music   ; clear ADSR & gate on all voices for clean hard-restart
        LDA #0
        STA v1_pos
        STA v1_note
        STA v1_age
        STA v1_pw_lo
        STA mus_chd_pos
        STA mus_beat
        STA mus_flt_dir
        STA taiko_t
        STA arp_step
        STA v3_koto
        STA mus_fade
        PLA
        STA v1_wait
        STA mus_step
        LDA #2
        STA arp_tick
        LDA #$02
        STA v1_pw_hi
        LDA #$48            ; warm 6581 low-pass filter on voice 2 (bass)
        STA mus_flt
        LDA #$00
        STA SID+9           ; voice 2 bass pulse width ($0500)
        LDA #$05
        STA SID+10
        LDA #$00
        STA SID+$15
        LDA mus_flt
        STA SID+$16
        LDA #$62            ; resonance 6, filter voice 2 only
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
        STA SID+$17         ; filter off so all 3 voices play bout SFX dry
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
        JSR mus_koto
        LDA mus_fade        ; a one-shot start tune may have entered fade-out
        BNE mu_done
        JSR mus_rhythm
        JMP mus_filter
mu_done:
        RTS

mus_start_fade:
        LDA #40             ; ~0.8 s smooth release fade-out before the gong
        STA mus_fade
        LDA #$09            ; generous SID release (9 = 750 ms) on koto & v3
        STA SID+6
        STA SID+20
        LDA #$29
        STA SID+13
        LDA #64             ; gate off pulse voices without zeroing release
        STA SID+4
        STA SID+11
        LDA v3_koto
        BEQ msf_tri
        LDA #64
        BNE msf_v3
msf_tri:
        LDA #16
msf_v3:
        STA SID+18
        RTS

mus_fade_tick:
        LDA frame_count
        AND #1
        BNE mft_dec
        LDA mus_flt
        CMP #$26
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

; Voice 1: plucked koto lead with 2-frame hard-restart, PW pluck decay, and vibrato.
mus_koto:
        DEC v1_wait
        BEQ mk_next
        LDA v1_wait
        CMP #2
        BNE mk_fx
        LDY v1_pos          ; keep the final note ringing into smooth fade-out
        LDA (mus_mel_ptr),Y
        CMP #$FE
        BEQ mk_fx
        LDA #0              ; 2-frame hard-restart clears ADSR cleanly
        STA SID+5
        STA SID+6
        LDA #64
        STA SID+4
        RTS
mk_next:
        LDY v1_pos
        LDA (mus_mel_ptr),Y
        CMP #$FE            ; $FE = smoothly fade out one-shot start tune
        BEQ mk_stop
        CMP #$FF            ; $FF = loop title theme
        BNE mk_rd
        LDY #0
        LDA (mus_mel_ptr),Y
mk_rd:
        STA v1_note
        INY
        LDA (mus_mel_ptr),Y ; steps in 16th notes -> x mus_tempo
        TAX
        LDA #0
        CLC
mk_mul:
        ADC mus_tempo
        DEX
        BNE mk_mul
        STA v1_wait
        INY
        STY v1_pos
        LDA #0
        STA v1_age
        STA v1_pw_lo
        LDA #$02            ; sharp metallic pluck at note start ($0200)
        STA v1_pw_hi
        LDA #$00
        STA SID+2
        LDA #$02
        STA SID+3
        LDA v1_note
        BEQ mk_rest
        TAY
        LDA note_lo-1,Y
        STA v1_flo
        STA SID+0
        LDA note_hi-1,Y
        STA v1_fhi
        STA SID+1
        LDA #65             ; gate on while AD/SR are still $00 (zero ADSR delay)
        STA SID+4
        LDA #$0A            ; plucked koto decay
        STA SID+5
        LDA #$00
        STA SID+6
        RTS
mk_stop:
        JMP mus_start_fade
mk_rest:
        LDA #64
        STA SID+4
        RTS
mk_fx:
        ; Warm the pulse width as the plucked koto string rings ($0200 -> $0700)
        LDA v1_pw_hi
        CMP #$07
        BCS mk_vib
        LDA v1_pw_lo
        CLC
        ADC #$28
        STA v1_pw_lo
        BCC mk_pw_wr
        INC v1_pw_hi
mk_pw_wr:
        LDA v1_pw_lo
        STA SID+2
        LDA v1_pw_hi
        STA SID+3
mk_vib:
        ; Subtle string-bend vibrato on sustained notes after 10 frames
        LDA v1_note
        BEQ mk_done
        INC v1_age
        LDA v1_age
        CMP #10
        BCC mk_done
        LSR
        AND #3
        TAX
        LDA vib_tab,X
        BPL mk_vpos
        CLC
        ADC v1_flo
        STA SID+0
        LDA v1_fhi
        SBC #0
        STA SID+1
        RTS
mk_vpos:
        CLC
        ADC v1_flo
        STA SID+0
        LDA v1_fhi
        ADC #0
        STA SID+1
mk_done:
        RTS

; Voices 2 & 3: bar clock, filtered martial bass, taiko drums, and koto fifths.
mus_rhythm:
        DEC mus_step
        BEQ mr_beat
        LDA mus_step
        CMP #2
        BNE mr_v3_tick_j
        LDA v1_wait         ; keep bass & koto/taiko ringing into smooth fade-out
        CMP #3
        BCS mr_do_hr
        LDY v1_pos
        LDA (mus_mel_ptr),Y
        CMP #$FE
        BEQ mr_v3_tick_j
mr_do_hr:
        ; Hard-restart voice 2 only if the upcoming beat strikes a fresh bass note
        LDX mus_beat
        LDA dojo_bass_pat,X
        CMP #$FF
        BEQ mr_hr_v3
        LDA #0
        STA SID+12
        STA SID+13
        LDA #64
        STA SID+11
mr_hr_v3:
        ; Hard-restart voice 3 two frames before beats 0, 2, 4, 6
        LDA mus_beat
        AND #1
        BNE mr_v3_tick_j
        LDA #0
        STA taiko_t
        STA v3_koto
        STA SID+19
        STA SID+20
        LDA #64
        STA SID+18
mr_done:
        RTS
mr_v3_tick_j:
        JMP mus_v3_tick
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
        STY mus_chd_pos
mr_same_bar:
        ; Voice 2: syncopated filtered bass groove (root, 5th, octave)
        LDX mus_beat
        LDA dojo_bass_pat,X
        CMP #$FF
        BEQ mr_v3
        CLC
        ADC mus_root
        TAY
        LDA note_lo-1,Y
        STA SID+7
        LDA note_hi-1,Y
        STA SID+8
        LDA #65             ; gate on while AD/SR are $00
        STA SID+11
        LDA #$09
        STA SID+12
        LDA #$26
        STA SID+13
mr_v3:
        ; Voice 3: taiko drum on beats 0 & 4, open-fifth koto on beats 2 & 6
        LDA mus_beat
        AND #1
        BNE mr_inc
        LDA mus_beat
        AND #3
        BNE mr_koto_5th
        ; Taiko drum: 2 frames of low noise attack -> deep triangle boom
        STA v3_koto
        LDA #2
        STA taiko_t
        LDA #$00
        STA SID+14
        LDA #$14
        STA SID+15
        LDA #129            ; noise + gate on while AD/SR are $00
        STA SID+18
        LDA #$08
        STA SID+19
        LDA #$00
        STA SID+20
        JMP mr_inc
mr_koto_5th:
        ; Open-fifth koto shimmer (root+12 <-> root+19)
        LDA #0
        STA taiko_t
        STA arp_step
        LDA #1
        STA v3_koto
        LDA #2
        STA arp_tick
        LDA #$80
        STA SID+16
        LDA #$02            ; thin koto pulse ($0280)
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
        LDA #$00
        STA SID+20
mr_inc:
        INC mus_beat
        LDA mus_beat
        AND #7
        STA mus_beat
        RTS

; Voice 3 per-frame updates: taiko noise->triangle transition & koto 5th toggle.
mus_v3_tick:
        LDA taiko_t
        BEQ mv3_koto
        DEC taiko_t
        BNE mv3_done
        LDA #$20            ; switch taiko transient to deep triangle body (~65 Hz)
        STA SID+14
        LDA #$04
        STA SID+15
        LDA #17             ; triangle + gate on
        STA SID+18
        RTS
mv3_koto:
        LDA v3_koto
        BEQ mv3_done
        DEC arp_tick
        BNE mv3_done
        LDA #2
        STA arp_tick
        LDA arp_step
        EOR #1
        STA arp_step
        BEQ mv3_root
        LDA mus_root
        CLC
        ADC #19             ; octave + fifth
        BNE mv3_wr
mv3_root:
        LDA mus_root
        CLC
        ADC #12             ; octave
mv3_wr:
        TAY
        LDA note_lo-1,Y
        STA SID+14
        LDA note_hi-1,Y
        STA SID+15
mv3_done:
        RTS

; Slow breathing 6581 low-pass cutoff sweep on voice 2 (bass).
mus_filter:
        LDA frame_count
        AND #3
        BNE mf_done
        LDA mus_flt_dir
        BNE mf_dn
        INC mus_flt
        LDA mus_flt
        CMP #$60
        BCC mf_wr
        LDA #1
        STA mus_flt_dir
        BNE mf_wr
mf_dn:
        DEC mus_flt
        LDA mus_flt
        CMP #$48
        BCS mf_wr
        LDA #0
        STA mus_flt_dir
mf_wr:
        LDA mus_flt
        STA SID+$16
mf_done:
        RTS

; ---------------------------------------------------------------------------
; SOUND EFFECTS across all 3 SID voices during bouts (voices 1 & 2 for P1/P2
; whooshes and leaps, voice 3 for heavy hits, blocks, clashes, gong & fanfare)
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

sfx_play:                   ; effect A (an offset into SFX_TABLE) on voice X (0-2)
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
        LDA music_on        ; title / start tune owns the SID while playing
        BNE su_all_done
        LDX #2
su_voice:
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
        BEQ su_next
        DEC sfx_time,X
        BNE su_slide
        LDA sfx_wave,X
        STA SID+4,Y
        JMP su_next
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
su_next:
        DEX
        BPL su_voice
su_all_done:
        RTS

; ---------------------------------------------------------------------------
; DATA
; ---------------------------------------------------------------------------
voice_regs:     BYTE 0, 7, 14
left_msb_mask:  BYTE %00000101, %01010000   ; TL+BL sprites (0,2 for P1; 4,6 for P2)
right_msb_mask: BYTE %00001010, %10100000   ; TR+BR sprites (1,3 for P1; 5,7 for P2)
p2_src_off:     BYTE $40, $00, $C0, $80     ; swap TL<->TR and BL<->BR when mirroring P2
p2_dst_off:     BYTE $00, $40, $80, $C0

; == Moves are rows in a table ==
; One row of six bytes for each attack: the pose; how many frames it lasts;
; the frame it lands on, counting down; how close the other fighter must
; be; how it is defended; points. The code only reads the table, so a
; move changes here, not in the code. (A flying kick of more than 22 frames
; needs a longer FLY_ARC too.)
; NOTE: crouching ducks a HIGH attack, and blocking stops all but a LOW one.
; TRY: give the punch a reach of 32 in place of 25, or make it land sooner:
; raise its third number closer to its length (12).
moves:
        BYTE POSE_PUNCH, 12,  8, 25, HIGH, 1    ; punch: lightning-fast jab
        BYTE POSE_KICK,  16, 10, 31, 0,    1    ; front kick: longest reach, beats crouch
        BYTE POSE_HIGH,  19, 12, 29, HIGH, 2    ; high kick: 2 points
        BYTE POSE_SWEEP, 18, 12, 29, LOW,  1    ; leg sweep: trips a blocker
        BYTE POSE_FLY,   22, 13, 31, HIGH, 2    ; flying jump kick: leaps forward, 2 points

; Fluid 4-phase martial footwork cycle when stepping
walk_poses:     BYTE POSE_GUARD, POSE_STEP1, POSE_STEP2, POSE_STEP1

; Parabolic jump arcs (height in pixels above FIGHTER_Y, indexed by F_TIMER-1)
fly_arc:
        BYTE 0,0,1,2,4,6,8,10,12,14,15,16,16,16,15,13,11,8,5,2,0,0
flip_arc:
        BYTE 0,0,2,5,8,10,11,12,11,10,8,5,2,0

; The pose for each action (attacks take theirs from MOVES)
action_pose:
        BYTE POSE_GUARD, POSE_PUNCH, POSE_KICK, POSE_HIGH, POSE_SWEEP
        BYTE POSE_FLY, POSE_FLIP1, POSE_BLOCK, POSE_CROUCH, POSE_HIT
        BYTE POSE_WIN, POSE_STEP1

; What the opponent likes to throw up close (< 24 px) and at kick range (24-33 px)
cpu_attacks:
        BYTE A_PUNCH, A_PUNCH, A_SWEEP, A_KICK, A_HIGH, A_PUNCH, A_SWEEP, A_HIGH
cpu_far_attacks:
        BYTE A_KICK, A_KICK, A_SWEEP, A_HIGH, A_KICK, A_SWEEP, A_HIGH, A_KICK

; == The belts ==
; The opponent gets a higher belt each time you win. Even White Belt fights
; actively; higher belts attack faster, launch flying kicks, and read your guard.
; TRY: START_BELT = 6, in the settings, starts you against a black belt.
belt_names:
        TEXT "  WHITE BELT    "
        TEXT " YELLOW BELT    "
        TEXT " ORANGE BELT    "
        TEXT "  GREEN BELT    "
        TEXT "   BLUE BELT    "
        TEXT "  BROWN BELT    "
        TEXT "  BLACK BELT    "
belt_colors:    BYTE WHITE, YELLOW, ORANGE, GREEN, LIGHT_BLUE, BROWN, DARK_GREY
; Chance in 256 each frame that it strikes when inside fighting range
belt_attack:    BYTE 36, 48, 62, 78, 96, 118, 144
; Frames it waits between strikes (never frozen when far away)
belt_wait:      BYTE 14, 12, 10, 8, 6, 4, 2
; Chance in 256 that it blocks/ducks your attack or counters your guard
belt_react:     BYTE 48, 72, 98, 128, 158, 188, 216
; Chance in 256 that it punishes a missed or blocked player attack
belt_counter:   BYTE 64, 96, 128, 160, 192, 220, 244
; Chance in 256 each frame to launch a mid-range flying jump kick (34-47 px)
belt_fly:       BYTE 10, 16, 22, 30, 40, 52, 64

; ---------------------------------------------------------------------------
; THE SCENE
; ---------------------------------------------------------------------------
; == The sunset & arena colours ==
; Fourteen raster bands across rows 2-15: nine sunset sky rows, four twilight
; bay rows, and one final GREY band at row 15 (MUX_BAND = 13, line 171) that
; covers the entire uncluttered arena floor (rows 15-24) and switches the
; hardware sprites from sky to fighters.
; TRY: paint a different sky or floor by changing BAND_COLORS.
BANDS = 14
band_colors:
        BYTE BLUE, BLUE, PURPLE, PURPLE, RED, RED
        BYTE LIGHT_RED, LIGHT_RED, LIGHT_RED    ; sunset sky (rows 2-10)
        BYTE LIGHT_BLUE, BLUE, BLUE, BLUE       ; twilight bay & rocky rim (rows 11-14)
        BYTE GREY                               ; clean blank arena floor (rows 15-24)
band_line:
        BYTE 67, 75, 83, 91, 99, 107, 115, 123
        BYTE 131, 139, 147, 155, 163, 171
        BYTE 251

; ---------------------------------------------------------------------------
; TEXT: row, column, colour, then the words
; ---------------------------------------------------------------------------
title_text:
        BYTE 2, 14, YELLOW
        ASCIIZ "K A R A J A"
        BYTE 3, 6, WHITE
        ASCIIZ "FIRE:PUNCH +FWD:KICK +BACK:FLIP"
        BYTE 4, 6, WHITE
        ASCIIZ "+UP:HIGH +UP+FWD:FLY +DOWN:SWEEP"
        BYTE 5, 10, WHITE
        ASCIIZ "UP: BLOCK   DOWN: DUCK"
        BYTE 23, 10, BLACK
        ASCIIZ "PRESS FIRE TO BOW IN"
        BYTE $FF
status_text:
        BYTE 0, 0, WHITE
        ASCIIZ "WHITE"
        BYTE 0, 16, GREY
        ASCIIZ "TIME"
        BYTE 0, 21, YELLOW
        ASCIIZ "  "
        BYTE 0, 34, LIGHT_RED
        ASCIIZ "RED"
        BYTE 1, 0, GREY
        ASCIIZ "SCORE"
        BYTE 1, 13, GREY
        ASCIIZ "HI"
        BYTE $FF
begin_text:
        BYTE MESSAGE_ROW, 16, WHITE
        ASCIIZ "HAJIME!"
white_point_text:
        BYTE MESSAGE_ROW, 10, WHITE
        ASCIIZ "WAZA-ARI! WHITE SCORES"
white_two_text:
        BYTE MESSAGE_ROW, 9, WHITE
        ASCIIZ "IPPON! TWO PTS TO WHITE"
red_point_text:
        BYTE MESSAGE_ROW, 11, WHITE
        ASCIIZ "WAZA-ARI! RED SCORES"
red_two_text:
        BYTE MESSAGE_ROW, 10, WHITE
        ASCIIZ "IPPON! TWO PTS TO RED"
white_wins_text:
        BYTE MESSAGE_ROW, 10, WHITE
        ASCIIZ "WHITE WINS THE BOUT"
red_wins_text:
        BYTE MESSAGE_ROW, 11, WHITE
        ASCIIZ "RED WINS THE BOUT"
draw_text:
        BYTE MESSAGE_ROW, 10, WHITE
        ASCIIZ "A DRAW - FIGHT AGAIN"
time_text:
        BYTE MESSAGE_ROW, 17, WHITE
        ASCIIZ "TIME!"
over_text:
        BYTE MESSAGE_ROW, 15, WHITE
        ASCIIZ "GAME OVER"

; ---------------------------------------------------------------------------
; Sound effects (voices 0 & 1 for P1/P2 whooshes & leaps, voice 2 for hits,
; blocks, clashes, gong & win): waveform, AD, SR, freq lo/hi, delta lo/hi,
; length in frames.
; ---------------------------------------------------------------------------
SFX_WHOOSH  = 0
SFX_HIT     = 8
SFX_BLOCK   = 16
SFX_GONG    = 24
SFX_WIN     = 32
SFX_LEAP    = 40
SFX_CLASH   = 48
sfx_table:
        BYTE 128, $00, $90, $00, $18, $00, $06, 6    ; whoosh: sharp martial snap
        BYTE 128, $09, $00, $00, $0C, $80, $FF, 14   ; hit: heavy falling thump
        BYTE 64,  $04, $00, $00, $12, $00, $FF, 5    ; block: wooden tock
        BYTE 64,  $0A, $0A, $00, $09, $FF, $FF, 50   ; gong: deep, slow bong
        BYTE 32,  $00, $F8, $00, $10, $40, $00, 50   ; win: rising call
        BYTE 128, $03, $00, $00, $10, $00, $05, 9    ; leap: flying kick / flip swoosh
        BYTE 64,  $05, $00, $00, $2A, $00, $FD, 7    ; clash: crisp strike clang

; ---------------------------------------------------------------------------
; Sunset Katana: 16-bar pentatonic duel theme (A C D E G, with F/B sunset lift).
; Notes are semitones from C2 = 1; melody lengths are in 16th-note steps.
; DOJO_CHORDS gives one root note per bar for the bass groove and koto drone.
; ---------------------------------------------------------------------------
E2 = 5
F2 = 6
G2 = 8
A2 = 10
C3 = 13
D3 = 15
D4 = 27
E4 = 29
F4 = 30
G4 = 32
A4 = 34
B4 = 36
C5 = 37
D5 = 39
E5 = 41

vib_tab:        BYTE 0, 3, 0, $FD
dojo_bass_pat:  BYTE 0, $FF, 7, 12, 0, $FF, 7, $FF

dojo_chords:
        BYTE A2, E2, D3, A2
        BYTE A2, G2, D3, E2
        BYTE F2, G2, A2, E2
        BYTE D3, C3, E2, A2
        BYTE $FF

melody:
        BYTE A4,2, C5,1, A4,1, E4,2, A4,2
        BYTE G4,2, E4,1, D4,1, E4,4
        BYTE D4,1, E4,1, G4,1, A4,1, D5,2, A4,2
        BYTE E4,4, A4,2, 0,2
        BYTE A4,2, C5,1, D5,1, E5,2, D5,1, C5,1
        BYTE D5,2, B4,1, G4,1, D5,4
        BYTE A4,1, G4,1, E4,1, D4,1, A4,2, G4,2
        BYTE E4,4, B4,2, 0,2
        BYTE C5,2, A4,1, F4,1, C5,2, A4,2
        BYTE D5,2, B4,1, G4,1, D5,2, B4,2
        BYTE E5,2, D5,1, C5,1, A4,2, E5,2
        BYTE B4,4, G4,2, E4,2
        BYTE D5,2, A4,1, G4,1, A4,2, D5,2
        BYTE E5,2, C5,1, G4,1, C5,2, G4,2
        BYTE E5,1, D5,1, B4,1, G4,1, E4,2, B4,2
        BYTE A4,6, 0,2
        BYTE $FF

; Calm ceremonial HAJIME! start tune (75 BPM, smooth fade-out into the gong)
dojo_start_chd:
        BYTE A2, $FF
dojo_start_mel:
        BYTE E4,2, A4,1, C5,1, D5,1, E5,2, $FE

; The SID frequency of each note from C2 (PAL)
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

; == The fighters' shapes ==
; Each pose is four multicolour sprites (2x2: 24 double-wide pixels across
; by 42 rows tall): %01 skin ($D025), %10 the fighter's colour, %11 black
; ($D026: hair, eyes, lapel/arm folds, belt and ground shadow). Only the
; right-facing poses are stored; MIRROR_P2_POSE mirrors fighter 2 on demand.
        ORG SPRITE_DATA+0*64   ; 128: guard (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%11111111
        BYTE %00000000,%00000000,%11111101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%00110101
        BYTE %00000000,%00000000,%00000101
        BYTE %00000000,%00000010,%10101101
        BYTE %00000000,%00001010,%10100101
        BYTE %00000000,%00101010,%10101110
        BYTE %00000000,%00101010,%10111010
        BYTE %00000000,%00101010,%10111010
        BYTE %00000000,%00101010,%11010110
        BYTE %00000000,%00001010,%11010110
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000011,%11111111
        BYTE %00000000,%00000011,%11111010
        ORG SPRITE_DATA+1*64   ; 129: guard (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %11010000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%01000000,%00000000
        BYTE %10101010,%01010000,%00000000
        BYTE %10101010,%01010000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        ORG SPRITE_DATA+2*64   ; 130: guard (BL)
        BYTE %00000000,%00001010,%10111010
        BYTE %00000000,%00001010,%10111010
        BYTE %00000000,%00101010,%10110000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+3*64   ; 131: guard (BR)
        BYTE %11101010,%00000000,%00000000
        BYTE %11101010,%00000000,%00000000
        BYTE %11101010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%00101000,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+4*64   ; 132: guard2 (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%11111111
        BYTE %00000000,%00000000,%11111101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%00110101
        BYTE %00000000,%00000000,%00000101
        BYTE %00000000,%00000010,%10101101
        BYTE %00000000,%00001010,%10100101
        BYTE %00000000,%00101010,%10101110
        BYTE %00000000,%00101010,%10111010
        BYTE %00000000,%00101010,%11010110
        BYTE %00000000,%00001010,%11010110
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000011,%11111111
        ORG SPRITE_DATA+5*64   ; 133: guard2 (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %11010000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%01000000,%00000000
        BYTE %10101010,%01010000,%00000000
        BYTE %10101010,%01010000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        ORG SPRITE_DATA+6*64   ; 134: guard2 (BL)
        BYTE %00000000,%00000011,%11111010
        BYTE %00000000,%00001010,%10111010
        BYTE %00000000,%00101010,%10110000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+7*64   ; 135: guard2 (BR)
        BYTE %11111100,%00000000,%00000000
        BYTE %11101010,%00000000,%00000000
        BYTE %11101010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%00101000,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+8*64   ; 136: step1 (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00001111
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%00111101
        BYTE %00000000,%00000000,%00111101
        BYTE %00000000,%00000000,%00001101
        BYTE %00000000,%00000000,%00000001
        BYTE %00000000,%00000000,%10101011
        BYTE %00000000,%00000010,%10101001
        BYTE %00000000,%00001010,%10101011
        BYTE %00000000,%00001010,%10101110
        BYTE %00000000,%00001010,%10110101
        BYTE %00000000,%00000010,%10110101
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%11111111
        BYTE %00000000,%00000011,%11111110
        ORG SPRITE_DATA+9*64   ; 137: step1 (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %01010100,%00000000,%00000000
        BYTE %01110100,%00000000,%00000000
        BYTE %01010100,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %01101000,%00000000,%00000000
        BYTE %01101010,%00000000,%00000000
        BYTE %10101010,%10000000,%00000000
        BYTE %10101010,%10010100,%00000000
        BYTE %10101010,%10010100,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %11111111,%00000000,%00000000
        BYTE %10111100,%00000000,%00000000
        ORG SPRITE_DATA+10*64   ; 138: step1 (BL)
        BYTE %00000000,%00001110,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00000101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00111111,%11000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+11*64   ; 139: step1 (BR)
        BYTE %11101010,%00000000,%00000000
        BYTE %11101010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00001010,%00000000
        BYTE %00000000,%00001010,%00000000
        BYTE %00000000,%00000101,%00000000
        BYTE %00000000,%00000101,%01000000
        BYTE %00000000,%00000101,%01000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000000,%00111100,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+12*64   ; 140: step2 (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%11111111
        BYTE %00000000,%00000000,%11111101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%00110101
        BYTE %00000000,%00000000,%00000101
        BYTE %00000000,%00000010,%10101101
        BYTE %00000000,%00001010,%10100101
        BYTE %00000000,%00101010,%10101110
        BYTE %00000000,%00101010,%10111010
        BYTE %00000000,%00101010,%11010110
        BYTE %00000000,%00001010,%11010110
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000011,%11111111
        BYTE %00000000,%00000011,%11111010
        ORG SPRITE_DATA+13*64   ; 141: step2 (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %11010000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101001,%01000000,%00000000
        BYTE %10101001,%01000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        ORG SPRITE_DATA+14*64   ; 142: step2 (BL)
        BYTE %00000000,%00000010,%10111010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101000
        BYTE %00000000,%00000010,%10100000
        BYTE %00000000,%00000010,%10100000
        BYTE %00000000,%00001010,%10100000
        BYTE %00000000,%00001010,%10000000
        BYTE %00000000,%00001010,%10000000
        BYTE %00000000,%00001010,%10000000
        BYTE %00000000,%00001010,%10000000
        BYTE %00000000,%00001010,%10000000
        BYTE %00000000,%00001010,%00000000
        BYTE %00000000,%00001010,%00000000
        BYTE %00000000,%00000101,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%00001111,%11111111
        BYTE %00000000,%00000011,%11000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+15*64   ; 143: step2 (BR)
        BYTE %11101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %00101000,%00000000,%00000000
        BYTE %00101000,%00000000,%00000000
        BYTE %00010100,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %11111111,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+16*64   ; 144: chamber (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000011,%11111100
        BYTE %00000000,%00001111,%11111111
        BYTE %00000000,%00001111,%11010101
        BYTE %00000000,%00001111,%01011101
        BYTE %00000000,%00001111,%01010101
        BYTE %00000000,%00000011,%01010100
        BYTE %00000000,%00000000,%01010000
        BYTE %00000000,%00101010,%11011010
        BYTE %00000000,%10101010,%01011010
        BYTE %00000010,%10101010,%11101010
        BYTE %00000001,%01101011,%10101010
        BYTE %00000001,%01101110,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00111111,%11111111
        BYTE %00000000,%00111111,%10101111
        ORG SPRITE_DATA+17*64   ; 145: chamber (TR)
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
        BYTE %10000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        ORG SPRITE_DATA+18*64   ; 146: chamber (BL)
        BYTE %00000000,%10101010,%11101011
        BYTE %00000000,%10101010,%11000011
        BYTE %00000000,%10101010,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00000101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00111111,%11000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+19*64   ; 147: chamber (BR)
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %00101010,%00000000,%00000000
        BYTE %00101010,%00000000,%00000000
        BYTE %00101010,%00000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00111111,%11000000,%00000000
        BYTE %00001111,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+20*64   ; 148: punch (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00001111
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%00111101
        BYTE %00000000,%00000000,%00111101
        BYTE %00000000,%00000000,%00001101
        BYTE %00000000,%00000000,%00000001
        BYTE %00000000,%00000010,%10101011
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00010111,%10101010
        BYTE %00000000,%00010100,%11101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000011,%11111111
        BYTE %00000000,%00001111,%11111010
        ORG SPRITE_DATA+21*64   ; 149: punch (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %01010100,%00000000,%00000000
        BYTE %01110100,%00000000,%00000000
        BYTE %01010100,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %01101000,%00000000,%00000000
        BYTE %01101010,%10101000,%00000000
        BYTE %10101010,%10101010,%01010000
        BYTE %10101010,%10101011,%01010000
        BYTE %10101010,%10101010,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        ORG SPRITE_DATA+22*64   ; 150: punch (BL)
        BYTE %00000000,%00110010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00000101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00111111,%11000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+23*64   ; 151: punch (BR)
        BYTE %11101010,%00000000,%00000000
        BYTE %11101010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00001010,%00000000
        BYTE %00000000,%00001010,%00000000
        BYTE %00000000,%00000101,%00000000
        BYTE %00000000,%00000101,%01000000
        BYTE %00000000,%00000101,%01000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000000,%00111100,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+24*64   ; 152: kick (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00001111,%11110000
        BYTE %00000000,%00111111,%11111100
        BYTE %00000000,%00111111,%01010100
        BYTE %00000000,%00111101,%01110100
        BYTE %00000000,%00111101,%01010100
        BYTE %00000000,%00001101,%01010000
        BYTE %00000000,%00000001,%01000000
        BYTE %00000000,%00101011,%01101000
        BYTE %00000000,%10101010,%01011010
        BYTE %00000001,%01101011,%10101010
        BYTE %00000001,%01101110,%10101001
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00111111,%11111111
        BYTE %00000000,%00111111,%10101111
        ORG SPRITE_DATA+25*64   ; 153: kick (TR)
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
        BYTE %01000000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+26*64   ; 154: kick (BL)
        BYTE %00000000,%10101010,%10101010
        BYTE %00000000,%10101010,%10101010
        BYTE %00000000,%10101010,%10101010
        BYTE %00000000,%10101010,%00000010
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10100000,%00000000
        BYTE %00000000,%10100000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000000,%00111100,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+27*64   ; 155: kick (BR)
        BYTE %10101010,%10101000,%00000000
        BYTE %10101010,%10101001,%01010000
        BYTE %10101010,%10101001,%01010000
        BYTE %10101010,%10101001,%01000000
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+28*64   ; 156: high (TL)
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
        BYTE %00000000,%00000101,%00000010
        BYTE %00000000,%10101101,%10101010
        BYTE %00000001,%01101011,%10101010
        BYTE %00000001,%01101110,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101000
        BYTE %00000000,%00101010,%10101000
        BYTE %00000000,%00101010,%10101000
        BYTE %00000000,%00111111,%11111100
        BYTE %00000000,%00111111,%10101100
        ORG SPRITE_DATA+29*64   ; 157: high (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%01010100
        BYTE %00000000,%00000010,%01010100
        BYTE %00000000,%00101010,%01010000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+30*64   ; 158: high (BL)
        BYTE %00000000,%00101010,%10101000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101010,%00000000
        BYTE %00000000,%00101000,%00000000
        BYTE %00000000,%00101000,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%01010100,%00000000
        BYTE %00000000,%01010100,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%00001111,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+31*64   ; 159: high (BR)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+32*64   ; 160: sweep (TL)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000011,%11111100
        BYTE %00000000,%00001111,%11111111
        BYTE %00000000,%00001111,%11010101
        BYTE %00000000,%00001111,%01011101
        BYTE %00000000,%00001111,%01010101
        BYTE %00000000,%00000011,%01010100
        ORG SPRITE_DATA+33*64   ; 161: sweep (TR)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+34*64   ; 162: sweep (BL)
        BYTE %00000000,%00101010,%11011010
        BYTE %00000000,%10101010,%01011010
        BYTE %00000010,%10101010,%11101010
        BYTE %00000010,%10100010,%10101010
        BYTE %00001010,%10000010,%10101010
        BYTE %00000101,%00000011,%11111111
        BYTE %00000101,%00000011,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10000010
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10100000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00000011,%11111111,%11111111
        BYTE %00000000,%11111111,%11111111
        BYTE %00000000,%00111111,%11000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+35*64   ; 163: sweep (BR)
        BYTE %00000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%10100000,%00000000
        BYTE %10101010,%10101000,%00000000
        BYTE %00101010,%10101001,%01010000
        BYTE %00000010,%10101001,%01010000
        BYTE %00000000,%00101001,%01010000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11111111,%11111111,%11000000
        BYTE %11111111,%11111111,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+36*64   ; 164: fly (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00001111,%11110000
        BYTE %00000000,%00111111,%11111100
        BYTE %00000000,%00111111,%01010100
        BYTE %00000000,%00111101,%01110100
        BYTE %00000000,%00111101,%01010100
        BYTE %00000000,%00001101,%01010000
        BYTE %00000000,%00000001,%01000000
        BYTE %00000010,%10101011,%01101000
        BYTE %00000101,%10101010,%01011010
        BYTE %00000101,%00101011,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%00111111,%11111111
        BYTE %00000000,%11111111,%10101111
        ORG SPRITE_DATA+37*64   ; 165: fly (TR)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %10010100,%00000000,%00000000
        BYTE %10010100,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+38*64   ; 166: fly (BL)
        BYTE %00000011,%10101010,%10101010
        BYTE %00000010,%10101010,%10101010
        BYTE %00000010,%10101010,%10101010
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000001,%01010000,%00000000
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
        ORG SPRITE_DATA+39*64   ; 167: fly (BR)
        BYTE %10101010,%10101000,%00000000
        BYTE %10101010,%10101001,%01010000
        BYTE %10101010,%10101001,%01010000
        BYTE %10101010,%10101001,%01000000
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+40*64   ; 168: flip1 (TL)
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
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00101010,%10101010
        BYTE %00000000,%10101010,%10101111
        BYTE %00000010,%10101010,%10001111
        BYTE %00001010,%10101010,%00001111
        BYTE %00001010,%10100000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00101010,%00000000,%00000000
        ORG SPRITE_DATA+41*64   ; 169: flip1 (TR)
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
        BYTE %10101000,%00000000,%00000000
        BYTE %10101010,%10000000,%00000000
        BYTE %11111010,%10100000,%00000000
        BYTE %11110010,%10101000,%00000000
        BYTE %11110000,%10101010,%00000000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00001010,%10000000
        BYTE %00000000,%00001010,%10000000
        ORG SPRITE_DATA+42*64   ; 170: flip1 (BL)
        BYTE %00101000,%00000000,%00001111
        BYTE %00010100,%00000000,%00111111
        BYTE %00010100,%00000000,%00111101
        BYTE %01010100,%00000000,%00000101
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+43*64   ; 171: flip1 (BR)
        BYTE %11110000,%00001010,%10000000
        BYTE %11111100,%00001010,%00000000
        BYTE %01010100,%00000101,%00000000
        BYTE %01010000,%00000101,%01000000
        BYTE %00000000,%00000101,%01000000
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+44*64   ; 172: flip2 (TL)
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
        BYTE %00000000,%00000000,%00010101
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000001,%01101010
        BYTE %00000000,%00000000,%01011010
        BYTE %00000000,%00000000,%00110101
        BYTE %00000000,%00000000,%00111101
        ORG SPRITE_DATA+45*64   ; 173: flip2 (TR)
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
        BYTE %00000101,%01000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %10101010,%10000000,%00000000
        BYTE %10101010,%10000000,%00000000
        BYTE %11111111,%11000000,%00000000
        BYTE %11101010,%10000000,%00000000
        BYTE %10101010,%10100000,%00000000
        BYTE %10101001,%01000000,%00000000
        BYTE %10100101,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01110100,%00000000,%00000000
        ORG SPRITE_DATA+46*64   ; 174: flip2 (BL)
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%00001111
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+47*64   ; 175: flip2 (BR)
        BYTE %11111100,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+48*64   ; 176: block (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%11111111
        BYTE %00000000,%00000011,%11111111
        BYTE %00000000,%00000011,%11110101
        BYTE %00000000,%00000011,%11010111
        BYTE %00000000,%00000011,%11010101
        BYTE %00000000,%00000000,%11010101
        BYTE %00000000,%00000000,%00010100
        BYTE %00000000,%00001010,%10110110
        BYTE %00000000,%00101010,%10010110
        BYTE %00000000,%10101010,%10111010
        BYTE %00000000,%10101010,%11101010
        BYTE %00000000,%10101011,%01011010
        BYTE %00000000,%00101011,%01011010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001111,%11111111
        BYTE %00000000,%00001111,%11101011
        ORG SPRITE_DATA+49*64   ; 177: block (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %01000001,%01000000,%00000000
        BYTE %01000001,%01000000,%00000000
        BYTE %01001010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        ORG SPRITE_DATA+50*64   ; 178: block (BL)
        BYTE %00000000,%00101010,%11101011
        BYTE %00000000,%00101010,%11000011
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00001010,%00000000,%00000000
        BYTE %00000101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00010101,%00000000,%00000000
        BYTE %00111111,%11000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+51*64   ; 179: block (BR)
        BYTE %10101000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000000,%10100000,%00000000
        BYTE %00000000,%10100000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %00000000,%01010100,%00000000
        BYTE %00000000,%01010100,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+52*64   ; 180: crouch (TL)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00111111
        BYTE %00000000,%00000000,%11111111
        BYTE %00000000,%00000000,%11111101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%11110101
        BYTE %00000000,%00000000,%00110101
        BYTE %00000000,%00000010,%10101101
        ORG SPRITE_DATA+53*64   ; 181: crouch (TR)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %11000000,%00000000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %11010000,%00000000,%00000000
        BYTE %01010000,%00000000,%00000000
        BYTE %01000000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        ORG SPRITE_DATA+54*64   ; 182: crouch (BL)
        BYTE %00000000,%00001010,%10100101
        BYTE %00000000,%00101010,%10101110
        BYTE %00000000,%00101010,%11010110
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001111,%11111111
        BYTE %00000000,%00101010,%11101011
        BYTE %00000000,%10101010,%10101010
        BYTE %00000000,%10101010,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+55*64   ; 183: crouch (BR)
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%01000000,%00000000
        BYTE %10101010,%01010000,%00000000
        BYTE %10101010,%01010000,%00000000
        BYTE %11110000,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %10101010,%00000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00001010,%10000000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00000001,%01010000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00111111,%11000000,%00000000
        BYTE %00001111,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+56*64   ; 184: bow (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000011
        BYTE %00000000,%00000000,%00000011
        BYTE %00000000,%00000000,%00000011
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00101010
        BYTE %00000000,%00000000,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001111,%11111111
        BYTE %00000000,%00001111,%11101011
        ORG SPRITE_DATA+57*64   ; 185: bow (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %11111111,%00000000,%00000000
        BYTE %11111111,%11000000,%00000000
        BYTE %11110101,%01000000,%00000000
        BYTE %11010101,%01000000,%00000000
        BYTE %01010101,%00000000,%00000000
        BYTE %10010101,%00000000,%00000000
        BYTE %10101001,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %10000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+58*64   ; 186: bow (BL)
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101010
        BYTE %00000000,%00001010,%10101000
        BYTE %00000000,%00001010,%10101000
        BYTE %00000000,%00001010,%10101000
        BYTE %00000000,%00001010,%10101000
        BYTE %00000000,%00001010,%10101000
        BYTE %00000000,%00001010,%10101000
        BYTE %00000000,%00001010,%10100000
        BYTE %00000000,%00001010,%10100000
        BYTE %00000000,%00001010,%10100000
        BYTE %00000000,%00000101,%01010000
        BYTE %00000000,%00010101,%01010000
        BYTE %00000000,%00010101,%01010000
        BYTE %00000000,%00111111,%11111100
        BYTE %00000000,%00001111,%11111100
        BYTE %00000000,%00000011,%11110000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+59*64   ; 187: bow (BR)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+60*64   ; 188: hit (TL)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+61*64   ; 189: hit (TR)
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
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+62*64   ; 190: hit (BL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%01000000,%00000100
        BYTE %00000100,%00000001,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00001111,%11000000,%00000000
        BYTE %00111111,%11010100,%10101010
        BYTE %00111111,%01010110,%10101010
        BYTE %00111101,%01010110,%10101010
        BYTE %00111111,%01010110,%10101010
        BYTE %00001111,%11010110,%10101010
        BYTE %00000011,%11111110,%10101010
        BYTE %00001111,%11111111,%11111111
        BYTE %00001111,%11111111,%11111111
        BYTE %00000011,%11111111,%11111111
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+63*64   ; 191: hit (BR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00010000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %10101111,%10101010,%10100000
        BYTE %10101111,%10101010,%10101001
        BYTE %10101111,%10101010,%10100101
        BYTE %10101111,%10101010,%10100101
        BYTE %10101111,%10101010,%10100000
        BYTE %10101111,%10101010,%10100000
        BYTE %11111111,%11111111,%11110000
        BYTE %11111111,%11111111,%11110000
        BYTE %11111111,%11111111,%11000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+64*64   ; 192: win (TL)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %00000000,%10100000,%00111111
        BYTE %00000000,%10100000,%11111111
        BYTE %00000000,%00101000,%11111101
        BYTE %00000000,%00101000,%11110101
        BYTE %00000000,%00001010,%11110101
        BYTE %00000000,%00001010,%10110110
        BYTE %00000000,%00000010,%10100101
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000010,%10101010
        BYTE %00000000,%00000011,%11111111
        BYTE %00000000,%00000011,%11111010
        ORG SPRITE_DATA+65*64   ; 193: win (TR)
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %00000000,%01010000,%00000000
        BYTE %11000000,%10100000,%00000000
        BYTE %11110000,%10100000,%00000000
        BYTE %01010010,%10000000,%00000000
        BYTE %11010010,%10000000,%00000000
        BYTE %01011010,%00000000,%00000000
        BYTE %10101000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %10100000,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        BYTE %11111100,%00000000,%00000000
        ORG SPRITE_DATA+66*64   ; 194: win (BL)
        BYTE %00000000,%00001010,%10111010
        BYTE %00000000,%00001010,%10110000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%00101010,%10000000
        BYTE %00000000,%10101010,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000010,%10000000,%00000000
        BYTE %00000001,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00000101,%01000000,%00000000
        BYTE %00001111,%11110000,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SPRITE_DATA+67*64   ; 195: win (BR)
        BYTE %11101010,%00000000,%00000000
        BYTE %11101010,%00000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00101010,%10000000,%00000000
        BYTE %00001010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10100000,%00000000
        BYTE %00000010,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%10101000,%00000000
        BYTE %00000000,%00101000,%00000000
        BYTE %00000000,%00101000,%00000000
        BYTE %00000000,%00010100,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%00010101,%00000000
        BYTE %00000000,%11111111,%00000000
        BYTE %00000011,%11111100,%00000000
        BYTE %00000000,%11110000,%00000000
        BYTE %00000000,%00000000,%00000000
        ORG SUN_SHAPE*64        ; 200: the setting sun, stretched in upper sky
        BYTE %00000000,%11111111,%00000000
        BYTE %00000011,%11111111,%11000000
        BYTE %00000111,%11111111,%11100000
        BYTE %00001111,%11111111,%11110000
        BYTE %00011111,%11111111,%11111000
        BYTE %00011111,%11111111,%11111000
        BYTE %00111111,%11111111,%11111100
        BYTE %00111111,%11111111,%11111100
        BYTE %00111111,%11111111,%11111100
        BYTE %00011111,%11111111,%11111000
        BYTE %00011111,%11111111,%11111000
        BYTE %00001111,%11111111,%11110000
        BYTE %00000111,%11111111,%11100000
        ORG CRANE_SHAPE*64        ; 201: sunset crane wing up
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00001110,%00000000,%00000000
        BYTE %00000011,%11000000,%00000000
        BYTE %00000000,%11100000,%00000000
        BYTE %00000000,%01111111,%00000000
        BYTE %00000000,%00001111,%11110000
        BYTE %00000000,%00000001,%11000000
        BYTE %00000000,%00000000,%00000000
        ORG (CRANE_SHAPE+1)*64        ; 202: sunset crane wing down
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00000000,%00000000
        BYTE %00000000,%00111100,%00000000
        BYTE %00000011,%11111111,%10000000
        BYTE %00001110,%00001111,%11000000
        BYTE %00000000,%00011100,%00000000
        BYTE %00000000,%00110000,%00000000

; == Sunset scene (run-length encoded) ==
; Triples of (count, screen code, colour RAM) unpacked by DRAW_SCENE into
; rows 2-24 (920 cells packed into 655 bytes), terminated by 0.
        ORG SCENE_ADDR
scene_rle:
        BYTE 3,32,1,1,67,15,2,32,1,1,79,12,2,32,1
        BYTE 1,67,15,21,32,1,1,67,15,2,32,1,1,79,12
        BYTE 2,32,1,1,67,15,2,32,1,40,68,4,4,69,6
        BYTE 1,82,0,35,69,6,3,68,2,1,83,0,1,85,0
        BYTE 1,84,0,34,68,2,4,69,4,1,88,0,5,69,4
        BYTE 1,99,10,4,100,10,1,74,1,1,75,1,1,76,1
        BYTE 6,69,4,1,92,0,6,93,0,1,94,0,3,100,10
        BYTE 1,101,10,1,69,4,1,89,0,2,69,4,1,68,10
        BYTE 1,89,0,1,83,0,3,85,0,1,84,0,7,68,10
        BYTE 1,77,4,3,64,4,1,78,4,6,68,10,1,95,0
        BYTE 4,68,10,1,96,0,4,68,10,1,89,0,1,68,10
        BYTE 1,90,0,2,68,10,1,99,7,1,90,0,1,101,7
        BYTE 1,86,0,1,88,0,1,87,0,2,69,2,1,89,0
        BYTE 3,69,2,1,70,4,1,71,4,5,64,4,1,72,4
        BYTE 1,73,4,4,69,2,1,95,0,4,69,2,1,96,0
        BYTE 2,69,2,1,99,7,1,100,7,1,90,0,1,100,7
        BYTE 1,91,0,1,101,7,1,69,2,1,64,0,1,91,0
        BYTE 1,83,0,3,85,0,1,84,0,1,72,0,1,90,0
        BYTE 1,32,1,1,70,4,1,71,4,9,64,4,1,72,4
        BYTE 1,73,4,2,32,1,1,95,0,4,32,1,1,96,0
        BYTE 4,32,1,1,70,0,1,71,0,12,64,0,1,73,0
        BYTE 1,65,4,12,64,4,1,72,4,1,73,4,1,95,0
        BYTE 4,113,0,1,96,0,2,113,0,1,70,0,6,64,0
        BYTE 1,32,6,1,102,6,5,104,6,1,32,6,1,102,6
        BYTE 3,32,6,1,102,6,3,32,6,1,102,6,3,32,6
        BYTE 1,102,6,4,32,6,1,95,0,1,105,7,2,106,7
        BYTE 1,107,7,1,96,0,2,32,6,1,102,6,1,32,6
        BYTE 4,104,6,1,32,6,2,32,14,1,103,14,3,104,4
        BYTE 3,32,14,1,103,14,4,32,14,1,103,14,3,32,14
        BYTE 1,103,14,3,32,14,1,103,14,2,32,14,1,95,0
        BYTE 1,105,7,2,106,7,1,107,7,1,96,0,1,32,14
        BYTE 1,103,14,3,32,14,2,104,4,1,103,14,6,32,14
        BYTE 1,102,14,5,32,14,1,102,14,4,32,14,1,102,14
        BYTE 4,32,14,1,102,14,3,32,14,1,97,0,1,32,14
        BYTE 1,108,7,1,109,7,1,32,14,1,98,0,1,102,14
        BYTE 4,32,14,1,102,14,3,32,14,1,110,12,1,111,12
        BYTE 1,110,12,1,112,12,2,110,12,1,111,12,1,112,12
        BYTE 1,110,12,1,111,12,1,110,12,1,111,12,1,110,12
        BYTE 1,112,12,2,110,12,1,111,12,1,112,12,1,110,12
        BYTE 1,111,12,1,110,12,1,111,12,1,110,12,1,112,12
        BYTE 1,110,12,1,97,0,1,111,12,1,112,12,1,110,12
        BYTE 1,111,12,1,98,0,1,111,12,1,110,12,1,112,12
        BYTE 2,110,12,1,111,12,1,112,12,1,110,12,1,111,12
        BYTE 255,32,0,105,32,0,40,114,0,0

; == Scenery characters ==
; Custom 8x8 characters (screen codes 64-117): sky dither fades, Mt. Fuji
; slopes, pagoda eaves, Torii gate pillars, water ripples and leap shadows.
        ORG CHARSET+64*8
        BYTE %11111111,%11111111,%11111111,%11111111,%11111111,%11111111,%11111111,%11111111 ; 64: solid
        BYTE %00000001,%00000011,%00000111,%00001111,%00011111,%00111111,%01111111,%11111111 ; 65: slope_up45
        BYTE %10000000,%11000000,%11100000,%11110000,%11111000,%11111100,%11111110,%11111111 ; 66: slope_dn45
        BYTE %00000000,%00000000,%00001000,%00000000,%00000000,%00000000,%00000000,%00000000 ; 67: star_twinkle
        BYTE %10001000,%00000000,%00100010,%10001000,%00100010,%10101010,%01010101,%10101010 ; 68: fade_in
        BYTE %10101010,%01010101,%10001000,%00100010,%00000000,%10001000,%00000000,%00000000 ; 69: fade_out
        BYTE %00000000,%00000000,%00000000,%00000000,%00000011,%00001111,%00111111,%11111111 ; 70: slope_up_lo
        BYTE %00000011,%00001111,%00111111,%11111111,%11111111,%11111111,%11111111,%11111111 ; 71: slope_up_hi
        BYTE %11000000,%11110000,%11111100,%11111111,%11111111,%11111111,%11111111,%11111111 ; 72: slope_dn_hi
        BYTE %00000000,%00000000,%00000000,%00000000,%11000000,%11110000,%11111100,%11111111 ; 73: slope_dn_lo
        BYTE %00000000,%00000000,%00000001,%00000011,%00000111,%00001111,%00111111,%01111111 ; 74: fuji_l
        BYTE %00000000,%00000000,%11000011,%11111111,%11111111,%11111111,%11111111,%11111111 ; 75: fuji_c
        BYTE %00000000,%00000000,%10000000,%11000000,%11100000,%11110000,%11111100,%11111110 ; 76: fuji_r
        BYTE %00000001,%00000011,%00000111,%00001111,%00111111,%01111111,%11111111,%11111111 ; 77: fuji_curve_l
        BYTE %10000000,%11000000,%11100000,%11110000,%11111100,%11111110,%11111111,%11111111 ; 78: fuji_curve_r
        BYTE %00000000,%01000000,%00000000,%00000000,%00000010,%00000000,%00000000,%00000000 ; 79: star_high
        BYTE %00111100,%01111110,%11111111,%11111111,%11111111,%11111111,%01111110,%00111100 ; 80: point
        BYTE %00111100,%01000010,%10000001,%10000001,%10000001,%10000001,%01000010,%00111100 ; 81: nopoint
        BYTE %00011000,%00011000,%00111100,%00011000,%00111100,%00011000,%00111100,%01111110 ; 82: pag_spire
        BYTE %00000001,%00000111,%00001111,%00111111,%10011111,%11111111,%01111111,%00001111 ; 83: pag_eave_l
        BYTE %10000000,%11100000,%11110000,%11111100,%11111001,%11111111,%11111110,%11110000 ; 84: pag_eave_r
        BYTE %11111111,%11111111,%11111111,%11111111,%11111111,%11111111,%11111111,%11111111 ; 85: pag_roof_m
        BYTE %00111111,%00110011,%00110011,%00110011,%00111111,%00111111,%11111111,%11111111 ; 86: pag_wall_l
        BYTE %11111100,%11001100,%11001100,%11001100,%11111100,%11111100,%11111111,%11111111 ; 87: pag_wall_r
        BYTE %11111111,%10011001,%10011001,%10011001,%11111111,%11111111,%11111111,%11111111 ; 88: pag_wall_m
        BYTE %00000000,%00000000,%00011000,%00111100,%01111110,%00111100,%01111111,%11111111 ; 89: pine_top
        BYTE %00111100,%01111110,%11111111,%01111110,%11111111,%11111111,%00011000,%00011000 ; 90: pine_mid
        BYTE %00011100,%00011000,%00011000,%00111000,%00110000,%00111000,%01111100,%11111111 ; 91: pine_trunk
        BYTE %11000000,%11111111,%01111111,%00111111,%00011100,%00111111,%00011100,%00011100 ; 92: torii_cap_l
        BYTE %00000000,%11111111,%11111111,%11111111,%00011000,%11111111,%00000000,%00000000 ; 93: torii_cap_m
        BYTE %00000011,%11111111,%11111110,%11111100,%00111000,%11111100,%00111000,%00111000 ; 94: torii_cap_r
        BYTE %00011100,%00011100,%00011100,%00011100,%00011100,%00011100,%00011100,%00011100 ; 95: torii_post_l
        BYTE %00111000,%00111000,%00111000,%00111000,%00111000,%00111000,%00111000,%00111000 ; 96: torii_post_r
        BYTE %00011100,%00011100,%00011100,%00111110,%00111110,%00111110,%00111110,%01111111 ; 97: torii_foot_l
        BYTE %00111000,%00111000,%00111000,%01111100,%01111100,%01111100,%01111100,%11111110 ; 98: torii_foot_r
        BYTE %00000000,%00000000,%00000000,%00000111,%00111111,%00000000,%00001111,%00000000 ; 99: cloud_l
        BYTE %00000000,%00000000,%00011110,%11111111,%11111111,%01111100,%11111111,%00000000 ; 100: cloud_m
        BYTE %00000000,%00000000,%00000000,%11111000,%11111110,%00000000,%11100000,%00000000 ; 101: cloud_r
        BYTE %00000000,%01111000,%00000000,%00000000,%00001110,%00000000,%00000000,%00000000 ; 102: ripple1
        BYTE %00000000,%00000000,%00111110,%00000000,%00000000,%01110000,%00000000,%00000000 ; 103: ripple2
        BYTE %01111110,%00000000,%11111111,%00000000,%01111110,%00000000,%00111100,%00000000 ; 104: water_refl
        BYTE %00000000,%01111111,%00000000,%00111111,%00000000,%00011111,%00000000,%00001111 ; 105: glint_w1
        BYTE %00000000,%11111111,%00000000,%11111111,%00000000,%11111111,%00000000,%11111111 ; 106: glint_w2
        BYTE %00000000,%11111110,%00000000,%11111100,%00000000,%11111000,%00000000,%11110000 ; 107: glint_w3
        BYTE %00000000,%00011111,%00000000,%00000111,%00000000,%00000001,%00000000,%00000000 ; 108: glint_tip_l
        BYTE %00000000,%11111000,%00000000,%11100000,%00000000,%10000000,%00000000,%00000000 ; 109: glint_tip_r
        BYTE %00000000,%00000000,%00000000,%00111100,%11111111,%11111111,%11111111,%11111111 ; 110: shore_flat
        BYTE %00000000,%00001100,%00111111,%01111111,%11111111,%11111111,%11111111,%11111111 ; 111: shore_bump1
        BYTE %00000000,%00000000,%11110000,%11111110,%11111111,%11111111,%11111111,%11111111 ; 112: shore_bump2
        BYTE %00000000,%00000000,%00000000,%00000000,%00000000,%00000000,%11111111,%11111111 ; 113: shore_lip
        BYTE %11111111,%11111111,%00000000,%00000000,%00000000,%00000000,%00000000,%00000000 ; 114: floor_rule
        BYTE %00000000,%00000000,%00000000,%00000000,%00001111,%01111111,%00111111,%00001111 ; 115: air_shad_l
        BYTE %00000000,%00000000,%00000000,%00000000,%11111111,%11111111,%11111111,%11111111 ; 116: air_shad_m
        BYTE %00000000,%00000000,%00000000,%00000000,%11110000,%11111110,%11111100,%11110000 ; 117: air_shad_r
