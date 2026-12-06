; == Subroutines ==
; JSR pushes PC+2, the address of its own last byte, onto the stack
; and jumps. RTS pulls that address back off, adds 1 and carries on
; just after the JSR, wherever it was called from.
; WATCH: the Stack Pointer, SP, drops by 2 at each JSR and climbs back
; at each RTS.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDA #$00        ; A = 0
    JSR ADDTEN      ; Call subroutine
    ; A is now 10
    JSR ADDTEN      ; Call again
    ; A is now 20
    RTS

; NOTE: ADC always adds the carry flag too, so CLC clears it first.
ADDTEN:
    CLC             ; Clear carry for addition
    ADC #$0A        ; Add 10 to A
    RTS             ; Return
; TRY: a third JSR ADDTEN before the first RTS leaves A at 30, $1E.
