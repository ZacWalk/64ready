; == Math, logic and shifts ==
; ADC adds with the carry flag, so CLC clears carry first. SBC
; subtracts with the opposite of carry, so SEC sets it first.
; WATCH: Step through and watch A and the C (carry) flag change.
    ORG $C000       ; Free RAM BASIC never uses: SYS 49152 runs it

    LDA #3          ; Decimal 3 (no $ prefix)
    CLC             ; Clear carry before adding
    ADC #4          ; A = 7

    SEC             ; Set carry (no borrow) before subtracting
    SBC #2          ; A = 5

; == Logic and shifts ==
; AND keeps bits set in both numbers, ORA sets bits and EOR flips
; them. ASL shifts left (doubling A) and LSR shifts right (halving).
    ASL             ; Shift left: A = 10 ($0A)
    LSR             ; Shift right: A = 5 ($05)
    ORA #%11110000  ; % means binary: set upper 4 bits -> A = $F5
    AND #%00001111  ; Mask off upper 4 bits -> A = $05
    EOR #%00001111  ; Flip lower 4 bits -> A = $0A

    RTS
; NOTE: ASL and LSR push the shifted-out bit into the carry flag C.
; TRY: change LDA #3 to LDA #$FF before ADC #4 and watch C light up.
