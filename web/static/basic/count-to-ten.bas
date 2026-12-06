10 REM == Counting with FOR...NEXT ==
20 REM FOR sets I to 1. NEXT I adds 1 and goes back to the line
30 REM after the FOR, until I has passed 10.
40 FOR I = 1 TO 10
50 PRINT I
60 NEXT I
70 PRINT "DONE!"
80 REM WATCH: when it ends, Inside the program shows I is 11: NEXT
90 REM added 1 more, saw it was past 10 and stopped.
100 REM TRY: FOR I = 10 TO 1 STEP -1 in line 40 counts down.
