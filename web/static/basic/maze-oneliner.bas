10 PRINT CHR$(205.5+RND(1)); : GOTO 10
20 REM == The famous one-liner ==
30 REM CHR$(205) and CHR$(206) are the two diagonal lines. RND(1) is
40 REM a fraction under 1, so 205.5+RND(1) is 205.5 to 206.49...,
50 REM and CHR$ drops the fraction: a coin toss between the two.
60 REM The ; keeps the cursor on the line, so the lines fill the
70 REM screen and it scrolls. Line 10 never ends: Esc stops it.
80 REM WATCH: point at the maze. The inspector shows screen codes 77
90 REM and 78: screen memory holds screen codes, not CHR$ codes.
100 REM NOTE: this line is so well known that a book is named after
110 REM it: 10 PRINT.
120 REM TRY: press Esc, type POKE 53281,0 and RUN. RUN on the screen
130 REM keeps the black background: only the editor's Run resets.
