10 REM == A bouncing ball ==
20 REM The screen is 1000 bytes of memory from 1024: 25 rows of 40.
30 REM Column X of row Y is at 1024+X+40*Y. POKE a code there and
40 REM the character appears at once: 81 is a ball, 32 a space.
50 PRINT "{CLR}":POKE 53280,0:POKE 53281,0
60 X=10:Y=5:DX=1:DY=1
70 REM Each cell's colour is 54272 bytes further on, from 55296:
80 REM P+54272 is the ball's colour, and 7 is yellow.
90 P=1024+X+40*Y:POKE P,81:POKE P+54272,7
100 FOR T=1 TO 20:NEXT
110 POKE P,32
120 X=X+DX:IF X<=0 OR X>=39 THEN DX=-DX
130 Y=Y+DY:IF Y<=0 OR Y>=24 THEN DY=-DY
140 GOTO 90
150 REM NOTE: at an edge, DX or DY changes sign and the ball turns.
160 REM WATCH: point at the ball. The screen inspector shows its
170 REM addresses and the POKEs that draw it.
180 REM TRY: 87 in line 90 draws a hollow ball instead of 81.
