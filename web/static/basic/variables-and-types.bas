10 REM == Variables and types ==
20 REM A holds a decimal number, A% a whole number (-32768 to 32767),
30 REM and A$ holds text. The suffix makes them three separate variables.
40 A = 5.5
50 A% = 10
60 A$ = "HELLO"
70 PRINT "A ="; A; "  A% ="; A%; "  A$ = "; A$
80 REM NOTE: BASIC only reads the first two letters of a variable name,
90 REM so LIVES and LIGHT are the same variable (LI). Names also cannot
100 REM contain a keyword: BASIC reads SCORE as SC OR E.
110 LIVES = 3: LIGHT = 9
120 PRINT "LIVES=3: LIGHT=9 -> LIVES IS NOW"; LIVES
130 END
140 REM WATCH: Inside the program lists every variable in memory —
150 REM notice LIVES appears as LI.
160 REM TRY: add B$ = "C64" and PRINT A$; " "; B$ before line 130.
