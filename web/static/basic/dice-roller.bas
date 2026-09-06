10 REM == Random numbers ==
20 REM RND(1) gives a fraction from 0 up to, but never reaching, 1.
30 REM Times 6 that is 0 to 5.99..., INT drops the fraction and +1
40 REM gives a whole number from 1 to 6.
50 PRINT CHR$(147): REM character 147 clears the screen
60 PRINT "ROLLING DICE..."
70 D = INT(RND(1)*6) + 1
80 PRINT "YOU ROLLED A: "; D
90 PRINT "PRESS ANY KEY TO ROLL"
100 REM NOTE: GET does not wait. With no key pressed, K$ is empty
110 REM and line 120 goes round again until a key comes.
120 GET K$: IF K$ = "" THEN 120
130 GOTO 50
140 REM NOTE: Run resets the C64, and after a reset RND(1) gives the
150 REM same numbers: the first roll is always a 2.
160 REM TRY: X=RND(-TI): in front of the GOTO in line 130 reseeds it
170 REM from the clock each time you press a key.
180 REM TRY: change the 6 in line 70 to 20 for a 20-sided die.
