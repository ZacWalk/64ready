10 REM == Guess the number ==
20 REM After a reset RND(1) always gives the same numbers, so
30 REM RND(-TI) first reseeds it from TI, the clock.
40 PRINT "{CLR}{YEL}I AM THINKING OF A NUMBER"
50 PRINT "BETWEEN 1 AND 100."
60 X=RND(-TI):N=INT(RND(1)*100)+1:G=0
70 REM IF...THEN runs the rest of its line only when the test is
80 REM true: here a PRINT, then GOTO 90 for another guess.
90 PRINT:INPUT "{WHT}YOUR GUESS";A
100 G=G+1
110 IF A<N THEN PRINT "{LBLU}TOO LOW!":GOTO 90
120 IF A>N THEN PRINT "{LRED}TOO HIGH!":GOTO 90
130 PRINT "{GRN}YES! YOU GOT IT IN";G;"GUESSES."
140 FOR I=1 TO 15:POKE 53280,I:FOR D=1 TO 30:NEXT:NEXT
150 POKE 53280,14
160 REM WATCH: Inside the program shows N, the secret number.
170 REM NOTE: halve what is left each time and 7 guesses always do.
180 REM TRY: 1000 for 100 in lines 50 and 60 makes it harder.
