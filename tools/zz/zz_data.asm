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
