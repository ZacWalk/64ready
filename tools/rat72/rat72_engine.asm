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
        ; sync CIA 1 timer A to line 136 (mid-frame during game logic, well away from
        ; IRQ_TOP at 20, IRQ_HUD at 218, and the VBL screen_work window!). irq_cia runs
        ; CLI immediately so any multiplexer raster split preempts it cleanly.
st_sync:
        LDA VIC+$11
        BMI st_sync
        LDA VIC+$12
        CMP #136
        BNE st_sync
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

; == Raster interrupts and CIA timer music ==
; The raster interrupt runs three kinds of handler down the screen: IRQ_TOP
; in the top border sets the playfield up and the first eight sprites; the
; multiplexer's handlers reuse sprites further down; IRQ_HUD at line 218 sets
; the HUD up and starts the next frame. CIA 1's timer A interrupts 50 times a
; second for the music, and executes CLI so raster interrupts can preempt it
; cleanly whenever a split falls due.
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
        CMP #$FF
        BEQ ic_play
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

; Wait for the HUD split at line 218 so SCREEN_WORK always runs in the bottom
; border with the full VBL budget ahead of it. If a heavy update overran past
; line 255 (too close to top of frame) or into lines 0-217, skip the stale flag
; and wait for the next line 218 so objects and double buffers never tear.
wait_frame:
        LDA frame_flag
        BEQ wait_frame
        LDA #0
        STA frame_flag
        LDA VIC+$11
        BMI wait_frame      ; lines 256-311: too little VBL left, wait for next line 218
        LDA VIC+$12
        CMP #HUD_LINE
        BCC wait_frame      ; lines 0-217: wait for next line 218
        CMP #240
        BCS wait_frame      ; lines 240-255: ensure >= 124 lines of VBL ahead of SCREEN_WORK
        RTS

; == The sorted sprite multiplexer ==
; Everything that moves adds its sprites to a list with ADD_SPRITE: this
; frame's half of the VS_ tables, while the interrupts show last frame's.
; Once a frame the list is sorted top to bottom (starting from last frame's
; order, which is nearly right) into the display list the interrupts use
; next frame: entry n takes hardware sprite n AND 7, the first eight at the
; top of the screen, each later one once the sprite before it in that
; hardware sprite has been drawn. One that cannot be free in time is left
; out this frame.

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
        STA bd_fy+1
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
        ; fast path (<= 8 sprites): all valid sprites go straight into SET_EIGHT
        ; at IRQ_TOP without sorting or multiplexer interrupt scheduling
        CMP #9
        BCS bd_mux_full
        LDA #0
        STA bo_n
        LDA dl_base
        EOR #DL_HALF
        STA new_dl_base
        TAX
        LDY bd_n
        BEQ bd_fast_done
        DEY
bd_fast_loop:
bd_fy:
        LDA vs_y,Y
        CMP #MIN_SPR_Y
        BCC bd_fast_next
        CMP #MAX_SPR_Y
        BCS bd_fast_next
        TYA
        ORA vs_base
        STA dl_idx,X
        INX
bd_fast_next:
        DEY
        BPL bd_fast_loop
bd_fast_done:
        JMP bd_done
bd_mux_full:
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
        CMP #HUD_LINE-4     ; never stall the multiplexer into the HUD split
        BCS bd_loop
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


; == Double-buffered smooth scrolling ==
; There are two screens ($0400 and $3C00). One is shown while the next is
; built from it, two rows a frame, each row moved one character left; then
; the column coming in on the right is drawn from the stage's terrain. When
; the fine scroll has gone through all eight pixels, the screens swap.
; Bullets, shots and text are drawn into the screen shown each frame, saving
; what was under them, and put back before the screen is touched again.
screen_work:
        LDA new_dl_base     ; this frame's sprites
        STA dl_base
        LDA new_dl_count
        STA dl_count
        JSR erase_objects
        JSR erase_card_maybe
        JSR boss_apply_step
        LDA flip_now
        BEQ sw_same
        JSR flip
        JSR front_tables
        JSR sw_commit_vic
        JSR draw_objects
        ; Non-visual collision-column shift runs AFTER draw_objects (off the VBL critical path!)
        JMP shift_floors
sw_same:
        LDA front
        CMP frow_front
        BEQ sw_rows
        JSR front_tables
sw_rows:
        JSR sw_commit_vic
        LDX copy_row
        CPX #21
        BCS sw_nocopy
        JSR cs_rows         ; copy 2 rows while front is clean (only ~1000 cycles)
        JMP draw_objects
sw_nocopy:
        JSR draw_objects
        ; render_column + start_prop only write to the invisible back buffer and unused
        ; charset pool, so run them AFTER draw_objects (zero raster tearing!).
        LDA copy_row
        CMP #21
        BNE sw_ret
        JSR render_column
        LDA #22
        STA copy_row
sw_ret:
        RTS

sw_commit_vic:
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
        RTS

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
fl_noband:
        LDA #0
        STA copy_row
        RTS

shift_floors:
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
        RTS

; Windowed colour-RAM shift (2x unrolled): only moves the active horizontal span
; [band_x0, band_x1) of the rows holding an intro, retro computer, or boss!
shift_band:
        LDA band_x0
        BEQ sb_x0ok
        DEC band_x0
sb_x0ok:
        LDA band_x1
        SEC
        SBC #1
        STA t1              ; rightmost column written (0..39)
        LDX band_top
        LDA #0
        STA t0
sb_row:
        LDA scr_hi,X
        ORA #>COLORS
        STA sb_s0+2
        STA sb_s1+2
        STA sb_d0+2
        STA sb_d1+2
        STA sb_os+2
        STA sb_od+2
        STA sb_put+2
        LDA scr_lo,X        ; (never >= $FE, so +1/+2 never carry)
        STA sb_d0+1
        STA sb_od+1
        STA sb_put+1
        CLC
        ADC #1
        STA sb_s0+1
        STA sb_os+1
        STA sb_d1+1
        ADC #1
        STA sb_s1+1
        LDY band_x0
        CPY t1
        BCS sb_edge
        TYA
        EOR t1
        AND #1
        BEQ sb_copy         ; even count: straight into 2x unrolled loop
sb_os:
        LDA COLORS+1,Y
sb_od:
        STA COLORS,Y
        INY
        CPY t1
        BEQ sb_edge
sb_copy:
sb_s0:
        LDA COLORS+1,Y
sb_d0:
        STA COLORS,Y
sb_s1:
        LDA COLORS+2,Y
sb_d1:
        STA COLORS+1,Y
        INY
        INY
        CPY t1
        BNE sb_copy
sb_edge:
        LDY t0
        LDA band_new,Y
        LDY t1
sb_put:
        STA COLORS,Y
        INX
        INC t0
        LDA t0
        CMP band_rows
        BNE sb_row
        LDA band_hold
        BEQ sb_shrink
        DEC band_hold
        RTS
sb_shrink:
        DEC band_x1
        BNE sb_done
        LDA #0
        STA band_rows
sb_done:
        RTS
; Two rows of the shown screen, moved left, into the other one, each frame
; (11 frames of the 15 non-flip frames between swaps).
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

; The next 8x8-aligned column of the stage into COLBUF (and BAND_NEW, NEW_FLOOR).
render_column_data:
        JSR column_data
        ; Clear open sky (stars are drawn in screen space, never baked into scrolling terrain).
        LDX #20
        LDA #C_SKY
rd_sky:
        STA colbuf,X
        DEX
        BPL rd_sky
        ; Compute new_floor = 200 - cf_rows*8, new_ceil = cc_rows*8 + 32
        LDA cf_rows
        ASL
        ASL
        ASL
        STA t0
        LDA #200
        SEC
        SBC t0
        STA new_floor
        LDA cc_rows
        ASL
        ASL
        ASL
        CLC
        ADC #32
        STA new_ceil
        ; Precompute deterministic PCB interior tiles for this world_col:
        ; t2 = depth 1 (pcb_row1), t3 = depth 2 (pcb_row2), t4 = depth 3 (pcb_row3)
        LDA world_col
        AND #7
        TAX
        LDA pcb_row1,X
        STA t2
        LDA world_col
        CLC
        ADC #3
        AND #7
        TAX
        LDA pcb_row2,X
        STA t3
        LDA world_col
        CLC
        ADC #5
        AND #7
        TAX
        LDA pcb_row3,X
        STA t4
        ; --- Floor ---
        LDA cf_rows
        BNE rd_has_floor
        JMP rd_ceiling
rd_has_floor:
        LDA #21
        SEC
        SBC cf_rows
        TAX                 ; X = fr (first solid floor row)
        STX t5
        ; Ground-hugging 1-row braided floor cable boot right beside a retro PC's lower base
        ; (non-solid $B0-$BF tile; open flight sky stays 100% unobstructed)
        LDA cf_style
        CMP #FS_SHRINE_L
        BNE rd_ck_sr
        LDA run_pos
        BEQ rd_no_boot
        LDA #C_BG_CABLE_UR
        BNE rd_put_boot
rd_ck_sr:
        CMP #FS_SHRINE_R
        BNE rd_no_boot
        LDA run_pos
        BNE rd_no_boot
        LDA #C_BG_CABLE_UL
rd_put_boot:
        STA t6
        TXA
        SEC
        SBC #1
        CMP cc_rows
        BCC rd_no_boot
        BEQ rd_no_boot
        TAY
        LDA t6
        STA colbuf,Y
rd_no_boot:
        LDA cf_style
        CMP #FS_PILLAR
        BNE rd_f_not_pil
        LDA #C_PILLAR_CAP_F
        STA colbuf,X
        INX
        CPX #21
        BCS rd_to_ceil
        JSR pillar_tile
rd_fpil:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_fpil
rd_to_ceil:
        JMP rd_ceiling
rd_f_not_pil:
        CMP #FS_EDGE_L
        BNE rd_f_not_el
        LDA #C_CORNER_FL
        STA colbuf,X
        LDA #C_WALL_FL
        BNE rd_f_fill
rd_f_not_el:
        CMP #FS_EDGE_R
        BNE rd_f_std
        LDA #C_CORNER_FR
        STA colbuf,X
        LDA #C_WALL_FR
rd_f_fill:
        INX
        CPX #21
        BCS rd_to_ceil
rd_f_floop:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_f_floop
        BCS rd_to_ceil
rd_f_std:
        ; Pick floor surface tile & optional depth-1 override (t1) by cf_style
        LDA t2
        STA t1              ; default depth-1 interior = pcb_row1
        LDA cf_style
        BEQ rd_to_flat
        CMP #FS_SLOPE_U
        BNE rd_fs1
        LDA #C_INNER_FL
        STA t1
        LDA #C_SLOPE_FU
        JMP rd_f_draw
rd_fs1:
        CMP #FS_SLOPE_D
        BNE rd_fs2
        LDA #C_INNER_FR
        STA t1
        LDA #C_SLOPE_FD
        JMP rd_f_draw
rd_fs2:
        CMP #FS_DOME
        BNE rd_fs3
        LDY run_pos
        LDA dome_tiles,Y
        JMP rd_f_draw
rd_fs3:
        CMP #FS_DECK
        BNE rd_fs4
        LDA #C_PCB_BUS_H
        STA t1
        LDA #C_PCB_DECK_C
        JMP rd_f_draw
rd_to_flat:
        JMP rd_fs_flat
rd_fs4:
        CMP #FS_SHRINE_L
        BNE rd_fs5
        LDA run_pos
        BNE rd_fsl1
        LDA #C_CABLE_BUS_L
        STA t1
        LDA #C_PCB_DECK_C
        BNE rd_f_draw
rd_fsl1:
        LDA #C_PCB_BUS_H
        STA t1
        LDA #C_CABLE_F_L
        BNE rd_f_draw
rd_fs5:
        CMP #FS_SHRINE_R
        BNE rd_fs6
        LDA run_pos
        BEQ rd_fsr0
        LDA #C_CABLE_BUS_R
        STA t1
        LDA #C_PCB_DECK_C
        BNE rd_f_draw
rd_fsr0:
        LDA #C_PCB_BUS_H
        STA t1
        LDA #C_CABLE_F_R
        BNE rd_f_draw
rd_fs6:
        CMP #FS_PLINTH
        BNE rd_fs_flat
        ; Depth-1: centered glowing LED power core directly under the retro PC
        LDA run_len
        LSR
        STA t6
        CMP run_pos
        BEQ rd_fpl_port
        LDA run_len
        CMP #6
        BCC rd_fpl_bus
        LDY t6
        DEY
        CPY run_pos
        BEQ rd_fpl_port
rd_fpl_bus:
        LDA #C_PCB_BUS_H
        BNE rd_fpl_d1
rd_fpl_port:
        LDA #C_PLINTH_PORT
rd_fpl_d1:
        STA t1
        LDA run_pos
        BEQ rd_fpl_l
        LDA run_left
        BEQ rd_fpl_r
        LDA #C_PLINTH_M
        BNE rd_f_draw
rd_fpl_l:
        LDA #C_PLINTH_L
        BNE rd_f_draw
rd_fpl_r:
        LDA #C_PLINTH_R
        BNE rd_f_draw
rd_fs_flat:
        LDA #C_SURF_F
rd_f_draw:
        STA colbuf,X        ; depth 0: surface
        INX
        CPX #21
        BCS rd_ceiling
        LDA t1              ; depth 1
        STA colbuf,X
        INX
        CPX #21
        BCS rd_ceiling
        LDA t3              ; depth 2
        STA colbuf,X
        INX
        CPX #21
        BCS rd_ceiling
        LDA t4              ; depth 3
        STA colbuf,X
        INX
        CPX #21
        BCS rd_ceiling
        LDA #C_PCB_DEEP     ; depth 4+
rd_fdeep:
        STA colbuf,X
        INX
        CPX #21
        BCC rd_fdeep

        ; --- Ceiling ---
rd_ceiling:
        LDA cc_rows
        BNE rd_has_ceil
        JMP rd_over
rd_has_ceil:
        TAX
        DEX                 ; X = cr (bottom solid ceiling row)
        LDA cc_style
        CMP #CS_PILLAR
        BNE rd_c_not_pil
        LDA #C_PILLAR_CAP_C
        STA colbuf,X
        DEX
        BMI rd_over
        JSR pillar_tile
rd_cpil:
        STA colbuf,X
        DEX
        BPL rd_cpil
        BMI rd_over
rd_c_not_pil:
        CMP #CS_EDGE_L
        BNE rd_c_not_el
        LDA #C_CORNER_CL
        STA colbuf,X
        LDA #C_WALL_CL
        BNE rd_c_fill
rd_c_not_el:
        CMP #CS_EDGE_R
        BNE rd_c_std
        LDA #C_CORNER_CR
        STA colbuf,X
        LDA #C_WALL_CR
rd_c_fill:
        DEX
        BMI rd_over
rd_c_floop:
        STA colbuf,X
        DEX
        BPL rd_c_floop
        BMI rd_over
rd_c_std:
        BEQ rd_cs_flat
        CMP #CS_SLOPE_D
        BNE rd_cs1
        LDA #C_SLOPE_CD
        BNE rd_c_draw
rd_cs1:
        CMP #CS_SLOPE_U
        BNE rd_cs2
        LDA #C_SLOPE_CU
        BNE rd_c_draw
rd_cs2:
        CMP #CS_GANTRY
        BNE rd_cs_flat
        LDA run_pos
        BEQ rd_cg_end
        LDA run_left
        BEQ rd_cg_end
        LDA #C_GANTRY_M
        BNE rd_c_draw
rd_cg_end:
        LDA #C_GANTRY_L
        BNE rd_c_draw
rd_cs_flat:
        LDA #C_CSURF_F
rd_c_draw:
        STA colbuf,X        ; depth 0: ceiling surface
        DEX
        BMI rd_over
        LDA t2              ; depth 1
        STA colbuf,X
        DEX
        BMI rd_over
        LDA t3              ; depth 2
        STA colbuf,X
        DEX
        BMI rd_over
        LDA t4              ; depth 3
        STA colbuf,X
        DEX
        BMI rd_over
        LDA #C_PCB_DEEP     ; depth 4+
rd_cdeep:
        STA colbuf,X
        DEX
        BPL rd_cdeep

rd_over:
        ; default colours of the band, if one is moving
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

dome_tiles:
        BYTE C_DOME_L,C_DOME_M,C_DOME_R

; A cylindrical conduit pillar: its left, right or single column.
pillar_tile:
        LDA run_len
        CMP #1
        BEQ pil_one
        LDA run_pos
        BEQ pil_left
        LDA #C_PILLAR_R
        RTS
pil_left:
        LDA #C_PILLAR_L
        RTS
pil_one:
        LDA #C_PILLAR_1
        RTS

; The next column's 8x8-aligned floor/ceiling rows & styles from the stage's runs:
; Byte 0 = (cf_style << 4) | cf_rows, Byte 1 = (cc_style << 4) | cc_rows, Byte 2 = len.
column_data:
        LDA run_left
        BNE cd_same
        LDY #0
        LDA (run_ptr),Y
        CMP #$FF
        BEQ cd_end          ; past the end: the arena goes on
        TAX
        AND #$0F
        STA cf_rows
        TXA
        LSR
        LSR
        LSR
        LSR
        STA cf_style
        INY
        LDA (run_ptr),Y
        TAX
        AND #$0F
        STA cc_rows
        TXA
        LSR
        LSR
        LSR
        LSR
        STA cc_style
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
        LDA #1
        STA cf_rows
        STA cc_rows
        LDA #0
        STA cf_style
        STA cc_style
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
; Uses single-cycle EOR mask ($DC for SCREEN_A, $E4 for SCREEN_B) to map
; screen high byte directly to Color RAM without CLC/ADC!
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
eo_e:
        EOR #$DC            ; patched by FRONT_TABLES (front ^ >COLORS)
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

; For drawing into the screen shown: its rows (FROW_HI), the fast EOR mask
; for ERASE_OBJECTS, and DRAW_STARS's precomputed row high-byte table.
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
        LDA front
        EOR #>COLORS
        STA eo_e+1
        LDA front
        CMP #>SCREEN_A
        BEQ ft_sta
        LDA #<star_rhi_b
        BNE ft_sts
ft_sta:
        LDA #<star_rhi_a
ft_sts:
        STA dst_rhi+1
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
        ; Raise effective column floor to the retro PC's top so patrolling robots
        ; turn cleanly at its flanks and invulnerable ship nudges clear over it!
        LDA prop_row
        ASL
        ASL
        ASL
        CLC
        ADC #32
        CMP new_floor
        BCS op_nf_ok
        STA new_floor
op_nf_ok:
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
