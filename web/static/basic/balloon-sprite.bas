10 REM == Up, up and away: a sprite ==
20 REM A sprite is a picture of 24 x 21 dots that the VIC-II draws
30 REM over the screen, anywhere, without touching the text.
40 PRINT CHR$(147)
50 V=53248: REM the VIC-II's registers count on from here
60 POKE V+21,4: REM 53269: a bit per sprite. 4 turns on sprite 2
70 POKE 2042,13: REM sprite 2 shows block 13, at 13*64 = 832
80 REM READ takes the next number from the DATA lines at the end:
90 REM 63 bytes, 3 for each of the shape's 21 rows of dots.
100 FOR N=0 TO 62: READ Q: POKE 832+N,Q: NEXT
110 REM V+4 and V+5, 53252 and 53253, are sprite 2's X and Y.
120 FOR X=0 TO 200
130 POKE V+4,X: POKE V+5,X
140 NEXT X
150 GOTO 120
160 REM NOTE: X stops at 200. Past 255 a ninth bit is needed, in
170 REM V+16: a sprite's X runs from 0 to 511.
180 REM WATCH: point at the balloon: the inspector shows the sprite
190 REM X and Y of that spot.
200 DATA 0,127,0,1,255,192,3,255,224
210 DATA 3,231,224,7,217,240,7,223,240
220 DATA 7,217,240,3,231,224,3,255,224
230 DATA 3,255,224,2,255,160,1,127,64
240 DATA 1,62,64,0,156,128,0,156,128
250 DATA 0,73,0,0,73,0,0,62,0
260 DATA 0,62,0,0,62,0,0,28,0
270 REM TRY: add 75 POKE V+41,7 for a yellow balloon.
280 REM TRY: add 76 POKE V+23,4: POKE V+29,4 to double its size.
