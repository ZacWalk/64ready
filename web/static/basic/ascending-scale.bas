10 REM == A rising scale ==
20 REM The SID's pitch is a 16-bit number in two registers: 54272
30 REM holds the low byte and 54273 the high byte, worth 256 each.
40 REM This program steps the high byte by 10 and leaves the low 0.
50 PRINT "{CLR}{WHT}SID FREQUENCY, HIGH BYTE:":PRINT
60 POKE 54296,15: REM volume 15, the loudest
70 POKE 54277,0: POKE 54278,240: REM sustain 15 holds the note
80 REM 33 in 54276 is the sawtooth wave, 32, plus 1 for gate on.
90 FOR F=1 TO 255 STEP 10
100 POKE 54273,F: POKE 54276,33: PRINT F;
110 FOR D=1 TO 50: NEXT D
120 NEXT F
130 POKE 54276,32: REM gate off: the sound stops
140 REM NOTE: the steps are all the same size, yet the low notes
150 REM leap and the high ones creep: ears hear ratios, not sizes.
160 REM TRY: STEP 1 in line 90 makes a smooth slide.
170 REM TRY: 17 and 16 in lines 100 and 130 play a softer triangle.
