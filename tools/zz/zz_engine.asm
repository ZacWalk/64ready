; ===========================================================================
; START
; ===========================================================================
        ORG $0810           ; SYS 2064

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
