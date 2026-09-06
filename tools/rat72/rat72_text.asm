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