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
