10 REM == One note on the SID chip ==
20 REM The SID's registers start at 54272. Voice 1 has seven, 54272
30 REM to 54278, and 54296 sets the volume of all three voices.
40 PRINT "{CLR}{WHT}ONE NOTE ON SID VOICE 1":PRINT
50 POKE 54296,15: REM volume 15, the loudest
60 POKE 54277,9: REM attack 0, at once; decay 9, about 3/4 second
70 POKE 54278,0: REM sustain 0 and release 0: the note dies away
80 POKE 54273,28: POKE 54272,49: REM pitch: 28*256+49 = 7217
90 REM == The gate ==
100 REM 54276 chooses the waveform, 16 for a triangle, and its
110 REM lowest bit is the gate: 17 starts the note, 16 ends it.
120 PRINT "{GRN}GATE ON: THE NOTE STARTS"
130 POKE 54276,17
140 FOR I=1 TO 500: NEXT
150 PRINT "{LRED}GATE OFF: THE NOTE ENDS"
160 POKE 54276,16
170 REM NOTE: the sound starts muted here: turn it on to hear this.
180 REM NOTE: 7217 is 440 Hz, the A above middle C, on an American
190 REM C64. A European PAL one runs slower and plays 424 Hz.
200 REM TRY: POKE 54278,240 in line 70 holds the note at full volume
210 REM for as long as the gate is open.
220 REM TRY: 33 and 32 in lines 130 and 160 play a sawtooth wave.
