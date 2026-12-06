; == The stack ==
; The stack is page 1 of memory, $0100-$01FF. PHA pushes A onto it
; and PLA pulls the last byte pushed back into A: last in, first out.
; SP, the stack pointer, counts down as bytes are pushed.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDA #$AA        ; A = $AA
    PHA             ; Push A (SP decreases)

    LDA #$BB        ; A = $BB
    PHA             ; Push again

    LDA #$00        ; Clear A

    PLA             ; Pull into A (gets $BB)
    PLA             ; Pull again (gets $AA)

    RTS
; WATCH: Step with the memory viewer on Stack: each PHA writes a byte
; and SP drops by 1; each PLA raises SP again.
; NOTE: RTS takes its return address from the same stack, so every
; push needs its pull before the RTS.
