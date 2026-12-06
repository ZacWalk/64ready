; == The border colour ==
; The VIC-II's registers are part of memory, so storing a number in
; one changes the picture at once. $D020 is the border colour and
; $D021 the background, each a colour number from 0 to 15.
BORDER  = $D020
BGCOL   = $D021

    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDA #$02        ; Red, colour 2
    STA BORDER      ; WATCH: the border turns red

    LDA #$00        ; Black, colour 0
    STA BGCOL       ; Store to the background colour

    RTS
; NOTE: STA $D020 is BASIC's POKE 53280: $D020 is 53280 in hex.
; TRY: add LDA BORDER and AND #%00001111 before RTS and Step: the
; register has 4 bits and the upper 4 read as 1, so $02 reads as $F2.
