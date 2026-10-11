10 REM == Twinkling stars ==
20 REM Each pass puts a star in a random cell of screen memory,
30 REM 1024 to 2023, gives it a random colour 54272 bytes on, and
40 REM rubs out another random cell, so stars come and go.
50 REM NOTE: POKE takes screen codes: 42 is a star, 46 a full stop.
60 PRINT "{CLR}":POKE 53280,0:POKE 53281,0
70 P=1024+INT(RND(1)*1000)
80 S=42:IF RND(1)<.5 THEN S=46
90 POKE P,S:POKE P+54272,INT(RND(1)*16)
100 Q=1024+INT(RND(1)*1000):POKE Q,32
110 GOTO 70
120 REM TRY: press Esc, then Shift+Home to clear the stars away. Type
130 REM 100 and RETURN to delete line 100, then RUN it again: with
140 REM nothing to rub them out, the sky fills up.
