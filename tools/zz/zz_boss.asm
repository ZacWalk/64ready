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
