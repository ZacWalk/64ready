; == Compare and branch ==
; CPX compares X with a value by subtracting, but keeps only the
; flags: Z is set if they are equal, and C if X is the same or bigger.
; X itself does not change.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDX #$05        ; Start with X = 5

LOOP:
    INX             ; Increment X
    CPX #$10        ; Compare X with 16
    BNE LOOP        ; Branch back if X != 16

    ; X is now $10 (16)
    RTS
; NOTE: CMP, CPX and CPY compare A, X and Y. After them BEQ and BNE
; test Z, BCS and BCC test C, and BMI and BPL test N.
; TRY: BCC LOOP in place of BNE LOOP stops in the same place: it
; branches while X is still lower than 16.
