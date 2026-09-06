10 REM == Poking the border ==
20 REM 53280 is a register in the VIC-II, the C64's video chip: the
30 REM border colour. POKE writes a number, 0 to 15, straight in.
40 FOR I = 0 TO 15
50 POKE 53280, I
60 NEXT I
70 GOTO 40
80 REM WATCH: the border often shows two or three colours at once:
90 REM BASIC changes it while the VIC-II is drawing the picture.
100 REM NOTE: PEEK(53280) reads the border register, returning 240+colour
110 REM because its top 4 bits are unused (read as 1). Use AND 15.
120 REM TRY: POKE 53281, I in line 50 flashes the background, or type
130 REM POKE 1024,1 on the screen to put an A in the top-left corner.
