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