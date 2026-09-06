; == Raster interrupts ==
; The VIC-II draws the picture line by line, top to bottom, 50 times a
; second. It can interrupt the CPU when it reaches a chosen line, and a
; colour changed then changes only the rest of the picture. Here the
; colours change at line 50, the top, and at line 150, half way down.
;
; == The VIC-II registers it uses ==
; $D012: the raster line to interrupt on, bits 0-7.
; $D011: its bit 7 is bit 8 of that line, as a frame has more lines
; than one byte can count.
; $D01A: interrupt enable. Bit 0 turns on the raster interrupt.
; $D019: interrupt status. Writing a 1 to bit 0 clears it.
; $D020 and $D021: the border and background colours.

    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

; == Setting it up ==
; SEI holds interrupts off until CLI, so none can arrive while the
; vector at $0314-$0315 is half changed.
    SEI             ; Disable interrupts

    ; The KERNAL's CIA timer interrupt comes through $0314 too, 60
    ; times a second: switch it off, so only the VIC-II calls us.
    LDA #$7F        ; Clear all CIA1 interrupt sources
    STA $DC0D
    LDA $DC0D       ; Read to acknowledge any pending

    ; Set the first colours (blue - top of screen)
    LDA #$06        ; Blue
    STA $D020       ; Border colour
    STA $D021       ; Background colour

    ; Set up first raster interrupt at line 50 (top)
    LDA #$32        ; Raster line 50
    STA $D012
    LDA $D011       ; Clear bit 7 (raster line < 256)
    AND #$7F
    STA $D011

    ; Enable raster interrupts
    LDA #$01        ; Enable raster IRQ
    STA $D01A

; NOTE: #<IRQ1 is the low byte of IRQ1's address and #>IRQ1 the high
; byte. Like every address on the 6502, the vector is low byte first.
    LDA #<IRQ1      ; Low byte of IRQ1 address
    STA $0314       ; IRQ vector low byte
    LDA #>IRQ1      ; High byte of IRQ1 address
    STA $0315       ; IRQ vector high byte

    CLI             ; Enable interrupts
    RTS             ; Return to BASIC (IRQ keeps running)
; NOTE: RTS goes back to READY, but the split stays: the VIC-II goes on
; calling the handlers below, each 50 times a second.

; == The handlers ==
; Each one sets the colours for its part of the screen, asks for the
; other's line, points the vector at the other one, and acknowledges
; the interrupt in $D019; without that it would come straight back.
; JMP $EA31 ends it with the KERNAL's own interrupt work, keyboard and
; cursor included, which then returns with RTI.
IRQ1:
    LDA #$06        ; Blue
    STA $D020       ; Border colour
    STA $D021       ; Background colour

    ; Set up next interrupt at line 150 (middle)
    LDA #$96        ; Raster line 150
    STA $D012

    ; Point to second handler
    LDA #<IRQ2
    STA $0314
    LDA #>IRQ2
    STA $0315

    ; Acknowledge interrupt
    LDA #$01
    STA $D019       ; Clear raster IRQ flag

    JMP $EA31       ; Jump to KERNAL IRQ handler

; Second IRQ handler - bottom of screen (red)
IRQ2:
    LDA #$02        ; Red
    STA $D020       ; Border colour
    STA $D021       ; Background colour

    ; Set up next interrupt at line 50 (wrap to top)
    LDA #$32        ; Raster line 50
    STA $D012

    ; Point back to first handler
    LDA #<IRQ1
    STA $0314
    LDA #>IRQ1
    STA $0315

    ; Acknowledge interrupt
    LDA #$01
    STA $D019       ; Clear raster IRQ flag

    JMP $EA31       ; Jump to KERNAL IRQ handler
; WATCH: type on the screen: the keyboard still works, because both
; handlers finish in the KERNAL's interrupt routine.
; TRY: change $96 in IRQ1 to move the split up or down the screen.
