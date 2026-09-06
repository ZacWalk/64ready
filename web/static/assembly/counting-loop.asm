; == Counting loop ==
; INX adds 1 to X. After $FF it wraps round to $00, like a mileage
; counter, and the Z (zero) flag is set because the result is 0.
; BNE, Branch if Not Equal, goes back while Z is clear.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDX #$00        ; Start X at 0
LOOP:
    INX             ; X = X + 1
    BNE LOOP        ; Branch if Not Equal to zero
                    ; (repeats until X wraps from $FF to $00)

    RTS             ; Return when X = 0
; WATCH: Step a few times: INX takes 2 cycles, and BNE 3 when it
; branches. All the way round takes about a thousandth of a second.
; TRY: LDX #$FB makes the loop run just 5 times; JMP * before RTS
; parks the CPU on the spot until you Pause or Stop.
