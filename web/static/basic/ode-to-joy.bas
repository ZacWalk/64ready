10 REM == Ode to Joy on the SID chip ==
20 REM S is the SID's first register. Line 30 sets all 25 to 0.
30 S=54272:FOR I=0 TO 24:POKE S+I,0:NEXT
40 POKE S+24,15:POKE S+5,9:POKE S+6,0: REM volume, then envelope
50 PRINT "{CLR}{YEL}PLAYING ODE TO JOY..."
60 REM == Music from DATA ==
70 REM Each note is two numbers in the DATA lines: its frequency and
80 REM its length in beats. A frequency of -1 marks the end.
90 REM The 16-bit frequency takes two registers: INT(F/256) is the
100 REM high byte and F AND 255 the low byte.
110 READ F,L:IF F<0 THEN PRINT "{LBLU}THE END":END
120 POKE S+1,INT(F/256):POKE S,F AND 255
130 POKE S+4,17:FOR T=1 TO L*90:NEXT
140 POKE S+4,16:FOR T=1 TO 20:NEXT
150 GOTO 110
160 REM NOTE: frequency = Hz x 17.03 on a PAL C64: 5613 is 330 Hz,
170 REM the E above middle C.
180 REM TRY: a smaller number than 90 in line 130 plays it faster.
190 REM TRY: add notes of your own before the -1 in line 220.
200 DATA 5613,2,5613,2,5947,2,6675,2,6675,2,5947,2,5613,2,5001,2
210 DATA 4455,2,4455,2,5001,2,5613,2,5613,3,5001,1,5001,4
220 DATA -1,0
