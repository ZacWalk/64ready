; == Hello registers ==
; The 6510 does its work in three registers: A, the accumulator, and
; the index registers X and Y. Each holds one byte, $00 to $FF.
; Press Run to assemble and start it, Step to execute one instruction
; at a time, Pause to freeze mid-run, or Stop to reset the C64.
; WATCH: press Step and watch A, X and Y change in the registers.
ANSWER  = $42       ; NAME = value defines a constant ($hex, %binary or decimal)

    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDA #ANSWER     ; # means the number itself: A = $42, 66 decimal
    LDX #$10        ; Load 16 into X
    LDY #$FF        ; Load 255 into Y

; == Transfers ==
; TAX copies A into X and TYA copies Y into A. The register copied
; from keeps its value: a transfer copies, it does not move.
    TAX             ; A -> X (now X = $42)
    TYA             ; Y -> A (now A = $FF)
; NOTE: loading or copying $FF sets the N flag, as its bit 7 is 1:
; read as a signed number, $FF is -1.

    RTS             ; Return to BASIC
; TRY: change $42 to $00 and Step: LDA #$00 sets the Z (zero) flag.
