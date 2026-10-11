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
