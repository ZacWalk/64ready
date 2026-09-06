; == Printing a string ==
; LDA MSG,X is indexed addressing: it reads the byte at MSG plus X.
; Counting X up walks through the text, one character at a time.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDX #$00        ; String index
LOOP:
    LDA MSG,X       ; Load character at MSG+X
    BEQ DONE        ; If zero (end of string), done
    JSR $FFD2       ; Print character
    INX             ; Next character
    JMP LOOP        ; Repeat
; NOTE: CHROUT, at $FFD2, keeps X as it was: that is why X can count
; through the text across the JSR.

DONE:
    RTS

; == The text ==
; BYTE puts numbers straight into memory, TEXT stores PETSCII letters,
; and WORD stores 16-bit addresses low byte first (use #< and #> for
; low/high bytes). The zero at the end tells the loop to stop.
MSG:
    BYTE $48,$45,$4C,$4C,$4F,$20  ; "HELLO "
    BYTE $57,$4F,$52,$4C,$44,$21  ; "WORLD!"
    BYTE $0D,$00                   ; CR, null terminator
; TRY: TEXT "HELLO WORLD!" stores the same letters: the assembler
; turns quoted text into PETSCII for you.
