10 REM == How fast are your reflexes? ==
20 REM TI counts 60ths of a second, kept by the KERNAL's interrupt.
30 REM T=TI notes the time when the border turns red, and TI-T is
40 REM how long the key took; *1000/60 turns it into milliseconds.
50 PRINT "{CLR}{WHT}REACTION TEST"
60 PRINT:PRINT "PRESS A KEY AS SOON AS THE"
70 PRINT "BORDER TURNS RED."
80 FOR I=1 TO 1000+RND(1)*2000:NEXT
90 GET K$:IF K$<>"" THEN PRINT "{LRED}TOO SOON! WAIT FOR RED.":GOTO 80
100 POKE 53280,2:T=TI
110 GET K$:IF K$="" THEN 110
120 POKE 53280,14
130 PRINT:PRINT "{YEL}YOUR TIME:";INT((TI-T)*1000/60);"MS"
140 PRINT "{WHT}PRESS A KEY TO TRY AGAIN."
150 GET K$:IF K$="" THEN 150
160 GOTO 50
170 REM NOTE: the wait in line 80 is a random length, so red cannot
180 REM be guessed. A key pressed early waits in the keyboard buffer
190 REM until line 90 finds it.
200 REM TRY: type PRINT TI$ on the screen: the time since the reset,
210 REM as hours, minutes and seconds.
