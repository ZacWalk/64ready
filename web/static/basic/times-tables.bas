10 REM == Times tables ==
20 REM INPUT shows the words in quotes, adds a question mark and
30 REM waits for a number and RETURN.
40 INPUT "WHICH TABLE"; N
50 FOR I = 1 TO 12
60 PRINT N; " X "; I; " = "; N*I
70 NEXT I
80 REM NOTE: PRINT puts a space in front of a positive number, where
90 REM a minus sign would go, and one after it.
100 REM TRY: FOR I = 1 TO 20 in line 50 makes a longer table.
