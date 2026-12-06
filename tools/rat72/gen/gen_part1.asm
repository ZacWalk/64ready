; ---- packed hardware prop & CPU-intro data (Part 1 free space)
prop12_chars:   ; joystick: 8/8 chars, 3x4
        BYTE $00,$00,$00,$00,$00,$00,$FC,$DC,$FC,$FC,$FC,$30,$30,$30,$30,$30
        BYTE $00,$00,$00,$00,$15,$15,$7D,$7D,$10,$64,$54,$54,$55,$55,$55,$55
        BYTE $00,$00,$00,$00,$50,$50,$F4,$F4,$55,$55,$15,$15,$15,$15,$00,$00
        BYTE $55,$55,$55,$55,$55,$55,$00,$00,$54,$54,$50,$50,$50,$50,$00,$00
prop12_map:
        BYTE $20,$C0,$20
        BYTE $20,$C1,$20
        BYTE $C2,$C3,$C4
        BYTE $C5,$C6,$C7
prop12_cram:
        BYTE $08,$0A,$08
        BYTE $08,$0A,$08
        BYTE $0A,$08,$0A
        BYTE $08,$08,$08
prop12_tops:
        BYTE $06,$00,$01,$00,$04,$00,$00,$00
