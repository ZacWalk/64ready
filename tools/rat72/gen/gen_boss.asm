; ---- centipede leg animation frames & tables (Part 3)
boss4_anim1:   ; 80286-10 frame 1 (16 chars)
        BYTE $00,$00,$00,$00,$2C,$2C,$2C,$2C,$00,$B0,$B0,$B0,$B0,$BC,$2C,$2C
        BYTE $00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$0A,$0B,$0B,$0B,$0B,$2C,$2C
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$2C,$2C,$0B,$0B,$0B,$0B,$0A,$00
        BYTE $2C,$2C,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$BC,$B0,$B0,$B0,$B0,$00
boss4_anim2:   ; 80286-10 frame 2 (16 chars)
        BYTE $00,$B0,$B0,$B0,$B0,$BC,$2C,$2C,$00,$2C,$2C,$2C,$2C,$2C,$2C,$2C
        BYTE $00,$0A,$0B,$0B,$0B,$0B,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$2C,$2C
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $2C,$2C,$0B,$0B,$0B,$0B,$0A,$00,$2C,$2C,$2C,$2C,$00,$00,$00,$00
        BYTE $2C,$2C,$BC,$B0,$B0,$B0,$B0,$00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00
boss4_anim3:   ; 80286-10 frame 3 (16 chars)
        BYTE $00,$2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$0A,$0B,$0B,$0B,$0B,$2C,$2C
        BYTE $00,$00,$00,$00,$2C,$2C,$2C,$2C,$00,$B0,$B0,$B0,$B0,$BC,$2C,$2C
        BYTE $00,$00,$00,$AA,$FF,$00,$00,$00,$00,$00,$00,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$03,$A8,$BC,$00,$00,$2A,$3F,$A0,$F0,$00,$00,$00
        BYTE $00,$00,$00,$0A,$0F,$00,$00,$00,$00,$00,$00,$AA,$FF,$00,$00,$00
        BYTE $00,$A8,$FC,$0A,$0F,$00,$00,$00,$00,$00,$00,$A0,$C0,$2A,$3E,$00
        BYTE $2C,$2C,$2C,$2C,$00,$00,$00,$00,$2C,$2C,$BC,$B0,$B0,$B0,$B0,$00
        BYTE $2C,$2C,$2C,$2C,$2C,$2C,$2C,$00,$2C,$2C,$0B,$0B,$0B,$0B,$0A,$00
boss_anim_bytes: BYTE 64,64,64,64,128
boss_anim_lo: BYTE <boss0_chars,<boss0_anim1,<boss0_anim2,<boss0_anim3,<boss1_chars,<boss1_anim1,<boss1_anim2,<boss1_anim3,<boss2_chars,<boss2_anim1,<boss2_anim2,<boss2_anim3,<boss3_chars,<boss3_anim1,<boss3_anim2,<boss3_anim3,<boss4_chars,<boss4_anim1,<boss4_anim2,<boss4_anim3
boss_anim_hi: BYTE >boss0_chars,>boss0_anim1,>boss0_anim2,>boss0_anim3,>boss1_chars,>boss1_anim1,>boss1_anim2,>boss1_anim3,>boss2_chars,>boss2_anim1,>boss2_anim2,>boss2_anim3,>boss3_chars,>boss3_anim1,>boss3_anim2,>boss3_anim3,>boss4_chars,>boss4_anim1,>boss4_anim2,>boss4_anim3
; ---- packed hardware prop & CPU-intro data (Part 3 free space)
prop3_chars:   ; amstrad: 19/31 chars, 7x6
        BYTE $01,$01,$01,$01,$01,$01,$01,$01,$00,$55,$AA,$AA,$AA,$AA,$55,$00
        BYTE $5A,$6A,$FF,$FF,$FF,$FF,$FF,$FF,$95,$A5,$F5,$F5,$F5,$F5,$F5,$F5
        BYTE $7F,$7F,$7F,$7F,$7F,$5A,$80,$AA,$FF,$FF,$FF,$FF,$FF,$AA,$00,$AA
        BYTE $F5,$F5,$F5,$F5,$F5,$95,$09,$A9,$00,$00,$00,$00,$00,$00,$55,$A9
        BYTE $55,$5D,$55,$54,$00,$00,$55,$AA,$6A,$6A,$6A,$6A,$69,$7D,$BD,$BD
        BYTE $EA,$EA,$AA,$AA,$55,$5A,$5A,$55,$AA,$AA,$AA,$AA,$55,$A9,$AA,$55
        BYTE $AA,$AA,$AA,$AF,$0B,$5F,$AF,$5F,$9A,$AA,$55,$AA,$AA,$55,$55,$55
        BYTE $9A,$AA,$00,$AA,$AA,$9A,$6A,$7F,$A4,$A4,$14,$D4,$94,$94,$98,$98
        BYTE $BF,$BF,$AE,$AA,$AA,$55,$55,$55,$00,$FE,$AA,$00,$A5,$A5,$55,$55
        BYTE $18,$A8,$E8,$18,$98,$54,$54,$54
prop3_map:
        BYTE $20,$C0,$C1,$C1,$C1,$20,$20
        BYTE $20,$C0,$C2,$C2,$C3,$20,$20
        BYTE $20,$C0,$C4,$C5,$C6,$20,$20
        BYTE $C7,$C7,$C8,$C8,$C8,$C7,$C7
        BYTE $C9,$CA,$CB,$CC,$CD,$CE,$CF
        BYTE $D0,$CD,$CD,$D0,$D0,$D1,$D2
prop3_cram:
        BYTE $08,$08,$08,$08,$08,$08,$08
        BYTE $08,$08,$0D,$0D,$0D,$08,$08
        BYTE $08,$08,$0D,$0D,$0D,$08,$08
        BYTE $08,$08,$0F,$08,$0D,$08,$08
        BYTE $0D,$0F,$08,$0B,$0D,$0F,$0B
        BYTE $0D,$08,$08,$0D,$0E,$0D,$0F
prop3_tops:
        BYTE $00,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        BYTE $00,$00,$00
prop14_chars:   ; modem: 12/13 chars, 5x3
        BYTE $00,$00,$00,$00,$00,$00,$01,$01,$00,$00,$00,$00,$00,$55,$55,$00
        BYTE $00,$00,$00,$00,$00,$54,$55,$05,$01,$01,$00,$0F,$1A,$1A,$15,$10
        BYTE $00,$00,$00,$FF,$AA,$AA,$55,$00,$01,$01,$00,$FF,$AA,$AA,$55,$00
        BYTE $00,$00,$00,$C0,$90,$90,$50,$10,$11,$11,$10,$15,$1A,$05,$00,$00
        BYTE $F3,$F3,$00,$55,$AA,$55,$00,$00,$CF,$CF,$00,$55,$AA,$55,$00,$00
        BYTE $14,$14,$00,$55,$AA,$55,$00,$00,$10,$10,$10,$50,$80,$40,$00,$00
prop14_map:
        BYTE $C0,$C1,$C1,$C2,$20
        BYTE $C3,$C4,$C4,$C5,$C6
        BYTE $C7,$C8,$C9,$CA,$CB
prop14_cram:
        BYTE $08,$08,$08,$08,$08
        BYTE $09,$09,$09,$09,$09
        BYTE $08,$0A,$0A,$08,$08
prop14_tops:
        BYTE $05,$04,$04,$00,$00,$00,$00,$00,$00,$00,$00,$00
