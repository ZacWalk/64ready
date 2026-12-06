10 REM == Subroutines with GOSUB ==
20 REM GOSUB jumps to a line like GOTO, but remembers where it came
30 REM from so RETURN can jump back and carry on.
40 PRINT "{CLR}{YEL}FIRST MESSAGE"
50 GOSUB 200
60 PRINT "{LBLU}SECOND MESSAGE"
70 GOSUB 200
80 PRINT "{WHT}ALL DONE!"
90 END
200 REM == Reusable banner subroutine ==
210 PRINT "--------------------"
220 RETURN
230 REM NOTE: END on line 90 stops BASIC before it falls into line 200
240 REM and hits RETURN without a matching GOSUB.
250 REM TRY: add a third message and GOSUB 200 before line 80.
