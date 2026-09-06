; == KERNAL CHROUT: print a character ==
; $FFD2 is CHROUT, a routine in the KERNAL ROM. It prints the
; character in A where the cursor is, just as PRINT would, and moves
; the cursor on. $FFD2 is in a table of jumps at $FF81-$FFF3 that
; every version of the ROM keeps in place, so programs can rely on it.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDA #$48        ; 'H' in PETSCII
    JSR $FFD2       ; Call CHROUT

    LDA #$49        ; 'I'
    JSR $FFD2

    LDA #$21        ; '!'
    JSR $FFD2

    LDA #$0D        ; Carriage return
    JSR $FFD2

    RTS
; NOTE: the codes are PETSCII, the C64's own: $48 is H, and $0D is
; RETURN, which moves the cursor to the next line.
; WATCH: Step runs each JSR $FFD2 as one step, though the ROM runs
; many instructions inside it.
; TRY: LDA #'A' loads the code of A: the assembler looks it up.
