; ---- the multiplexer's setters, one for each hardware sprite (build.mjs)
ss_lo:  BYTE <(ss_0-1),<(ss_1-1),<(ss_2-1),<(ss_3-1),<(ss_4-1),<(ss_5-1),<(ss_6-1),<(ss_7-1)
ss_hi:  BYTE >(ss_0-1),>(ss_1-1),>(ss_2-1),>(ss_3-1),>(ss_4-1),>(ss_5-1),>(ss_6-1),>(ss_7-1)
ss_0:
        LDA vs_x,Y
        STA VIC+$0
        LDA vs_y,Y
        STA VIC+$1
        LDA vs_ptr,Y
        STA SCREEN_A+$3F8
        STA SCREEN_B+$3F8
        LDA vs_col,Y
        STA VIC+$27
        LDA vs_xhi,Y
        BEQ ss_0_lo
        LDA VIC+$10
        ORA #$1
        BNE ss_0_hi
ss_0_lo:
        LDA VIC+$10
        AND #$FE
ss_0_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+0
        BNE ss_0_attr
        RTS
ss_0_attr:
        LDY #0
        JMP ss_attr
ss_1:
        LDA vs_x,Y
        STA VIC+$2
        LDA vs_y,Y
        STA VIC+$3
        LDA vs_ptr,Y
        STA SCREEN_A+$3F9
        STA SCREEN_B+$3F9
        LDA vs_col,Y
        STA VIC+$28
        LDA vs_xhi,Y
        BEQ ss_1_lo
        LDA VIC+$10
        ORA #$2
        BNE ss_1_hi
ss_1_lo:
        LDA VIC+$10
        AND #$FD
ss_1_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+1
        BNE ss_1_attr
        RTS
ss_1_attr:
        LDY #1
        JMP ss_attr
ss_2:
        LDA vs_x,Y
        STA VIC+$4
        LDA vs_y,Y
        STA VIC+$5
        LDA vs_ptr,Y
        STA SCREEN_A+$3FA
        STA SCREEN_B+$3FA
        LDA vs_col,Y
        STA VIC+$29
        LDA vs_xhi,Y
        BEQ ss_2_lo
        LDA VIC+$10
        ORA #$4
        BNE ss_2_hi
ss_2_lo:
        LDA VIC+$10
        AND #$FB
ss_2_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+2
        BNE ss_2_attr
        RTS
ss_2_attr:
        LDY #2
        JMP ss_attr
ss_3:
        LDA vs_x,Y
        STA VIC+$6
        LDA vs_y,Y
        STA VIC+$7
        LDA vs_ptr,Y
        STA SCREEN_A+$3FB
        STA SCREEN_B+$3FB
        LDA vs_col,Y
        STA VIC+$2A
        LDA vs_xhi,Y
        BEQ ss_3_lo
        LDA VIC+$10
        ORA #$8
        BNE ss_3_hi
ss_3_lo:
        LDA VIC+$10
        AND #$F7
ss_3_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+3
        BNE ss_3_attr
        RTS
ss_3_attr:
        LDY #3
        JMP ss_attr
ss_4:
        LDA vs_x,Y
        STA VIC+$8
        LDA vs_y,Y
        STA VIC+$9
        LDA vs_ptr,Y
        STA SCREEN_A+$3FC
        STA SCREEN_B+$3FC
        LDA vs_col,Y
        STA VIC+$2B
        LDA vs_xhi,Y
        BEQ ss_4_lo
        LDA VIC+$10
        ORA #$10
        BNE ss_4_hi
ss_4_lo:
        LDA VIC+$10
        AND #$EF
ss_4_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+4
        BNE ss_4_attr
        RTS
ss_4_attr:
        LDY #4
        JMP ss_attr
ss_5:
        LDA vs_x,Y
        STA VIC+$A
        LDA vs_y,Y
        STA VIC+$B
        LDA vs_ptr,Y
        STA SCREEN_A+$3FD
        STA SCREEN_B+$3FD
        LDA vs_col,Y
        STA VIC+$2C
        LDA vs_xhi,Y
        BEQ ss_5_lo
        LDA VIC+$10
        ORA #$20
        BNE ss_5_hi
ss_5_lo:
        LDA VIC+$10
        AND #$DF
ss_5_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+5
        BNE ss_5_attr
        RTS
ss_5_attr:
        LDY #5
        JMP ss_attr
ss_6:
        LDA vs_x,Y
        STA VIC+$C
        LDA vs_y,Y
        STA VIC+$D
        LDA vs_ptr,Y
        STA SCREEN_A+$3FE
        STA SCREEN_B+$3FE
        LDA vs_col,Y
        STA VIC+$2D
        LDA vs_xhi,Y
        BEQ ss_6_lo
        LDA VIC+$10
        ORA #$40
        BNE ss_6_hi
ss_6_lo:
        LDA VIC+$10
        AND #$BF
ss_6_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+6
        BNE ss_6_attr
        RTS
ss_6_attr:
        LDY #6
        JMP ss_attr
ss_7:
        LDA vs_x,Y
        STA VIC+$E
        LDA vs_y,Y
        STA VIC+$F
        LDA vs_ptr,Y
        STA SCREEN_A+$3FF
        STA SCREEN_B+$3FF
        LDA vs_col,Y
        STA VIC+$2E
        LDA vs_xhi,Y
        BEQ ss_7_lo
        LDA VIC+$10
        ORA #$80
        BNE ss_7_hi
ss_7_lo:
        LDA VIC+$10
        AND #$7F
ss_7_hi:
        STA VIC+$10
        LDA vs_flags,Y
        CMP hw_attr+7
        BNE ss_7_attr
        RTS
ss_7_attr:
        LDY #7
        JMP ss_attr
; The first eight entries of the display list, from X up to it_end, at the top of the
; screen: entry n is hardware sprite n, batching all eight X bit-8 flags into one $D010 write.
set_eight:
        LDA #0
        STA se_msb
        CPX it_end
        BNE se_0_go
        JMP se_done
se_0_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$0
        LDA vs_y,Y
        STA VIC+$1
        LDA vs_ptr,Y
        STA SCREEN_A+$3F8
        STA SCREEN_B+$3F8
        LDA vs_col,Y
        STA VIC+$27
        LDA vs_xhi,Y
        BEQ se_0_lo
        LDA se_msb
        ORA #$1
        STA se_msb
se_0_lo:
        LDA vs_flags,Y
        CMP hw_attr+0
        BEQ se_0_ok
        LDY #0
        JSR ss_attr
se_0_ok:
        INX
        CPX it_end
        BNE se_1_go
        JMP se_done
se_1_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$2
        LDA vs_y,Y
        STA VIC+$3
        LDA vs_ptr,Y
        STA SCREEN_A+$3F9
        STA SCREEN_B+$3F9
        LDA vs_col,Y
        STA VIC+$28
        LDA vs_xhi,Y
        BEQ se_1_lo
        LDA se_msb
        ORA #$2
        STA se_msb
se_1_lo:
        LDA vs_flags,Y
        CMP hw_attr+1
        BEQ se_1_ok
        LDY #1
        JSR ss_attr
se_1_ok:
        INX
        CPX it_end
        BNE se_2_go
        JMP se_done
se_2_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$4
        LDA vs_y,Y
        STA VIC+$5
        LDA vs_ptr,Y
        STA SCREEN_A+$3FA
        STA SCREEN_B+$3FA
        LDA vs_col,Y
        STA VIC+$29
        LDA vs_xhi,Y
        BEQ se_2_lo
        LDA se_msb
        ORA #$4
        STA se_msb
se_2_lo:
        LDA vs_flags,Y
        CMP hw_attr+2
        BEQ se_2_ok
        LDY #2
        JSR ss_attr
se_2_ok:
        INX
        CPX it_end
        BNE se_3_go
        JMP se_done
se_3_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$6
        LDA vs_y,Y
        STA VIC+$7
        LDA vs_ptr,Y
        STA SCREEN_A+$3FB
        STA SCREEN_B+$3FB
        LDA vs_col,Y
        STA VIC+$2A
        LDA vs_xhi,Y
        BEQ se_3_lo
        LDA se_msb
        ORA #$8
        STA se_msb
se_3_lo:
        LDA vs_flags,Y
        CMP hw_attr+3
        BEQ se_3_ok
        LDY #3
        JSR ss_attr
se_3_ok:
        INX
        CPX it_end
        BNE se_4_go
        JMP se_done
se_4_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$8
        LDA vs_y,Y
        STA VIC+$9
        LDA vs_ptr,Y
        STA SCREEN_A+$3FC
        STA SCREEN_B+$3FC
        LDA vs_col,Y
        STA VIC+$2B
        LDA vs_xhi,Y
        BEQ se_4_lo
        LDA se_msb
        ORA #$10
        STA se_msb
se_4_lo:
        LDA vs_flags,Y
        CMP hw_attr+4
        BEQ se_4_ok
        LDY #4
        JSR ss_attr
se_4_ok:
        INX
        CPX it_end
        BNE se_5_go
        JMP se_done
se_5_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$A
        LDA vs_y,Y
        STA VIC+$B
        LDA vs_ptr,Y
        STA SCREEN_A+$3FD
        STA SCREEN_B+$3FD
        LDA vs_col,Y
        STA VIC+$2C
        LDA vs_xhi,Y
        BEQ se_5_lo
        LDA se_msb
        ORA #$20
        STA se_msb
se_5_lo:
        LDA vs_flags,Y
        CMP hw_attr+5
        BEQ se_5_ok
        LDY #5
        JSR ss_attr
se_5_ok:
        INX
        CPX it_end
        BNE se_6_go
        JMP se_done
se_6_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$C
        LDA vs_y,Y
        STA VIC+$D
        LDA vs_ptr,Y
        STA SCREEN_A+$3FE
        STA SCREEN_B+$3FE
        LDA vs_col,Y
        STA VIC+$2D
        LDA vs_xhi,Y
        BEQ se_6_lo
        LDA se_msb
        ORA #$40
        STA se_msb
se_6_lo:
        LDA vs_flags,Y
        CMP hw_attr+6
        BEQ se_6_ok
        LDY #6
        JSR ss_attr
se_6_ok:
        INX
        CPX it_end
        BNE se_7_go
        JMP se_done
se_7_go:
        LDY dl_idx,X
        LDA vs_x,Y
        STA VIC+$E
        LDA vs_y,Y
        STA VIC+$F
        LDA vs_ptr,Y
        STA SCREEN_A+$3FF
        STA SCREEN_B+$3FF
        LDA vs_col,Y
        STA VIC+$2E
        LDA vs_xhi,Y
        BEQ se_7_lo
        LDA se_msb
        ORA #$80
        STA se_msb
se_7_lo:
        LDA vs_flags,Y
        CMP hw_attr+7
        BEQ se_7_ok
        LDY #7
        JSR ss_attr
se_7_ok:
        INX
se_done:
        LDA se_msb
        STA VIC+$10
        RTS
