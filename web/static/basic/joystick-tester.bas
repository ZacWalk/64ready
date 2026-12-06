10 REM == Joystick tester ==
20 REM The CIA chip at 56320 reads both joystick ports: 56321 is
30 REM port 1 and 56320 port 2. Each switch in a stick is one bit:
40 REM 1 up, 2 down, 4 left, 8 right and 16 fire.
50 PRINT CHR$(147)
60 PRINT "    JOYSTICK TESTER"
70 PRINT "    ==============="
80 PRINT:PRINT "  JOY 1          JOY 2"
90 S=1024:C=55296: REM screen memory, and the colour of each cell
100 REM TL, TR, BL and BR are screen codes of triangles that fill
110 REM the top left, top right, bottom left and bottom right.
120 TL=95:TR=105:BL=223:BR=233
130 REM NOTE: 223 and 233 are 95 and 105 reversed: adding 128 to a
140 REM screen code shows the character in reverse.
150 REM Where joystick 1's up, down, left, right and fire go:
160 U1=S+205:D1=S+405:L1=S+283:R1=S+288:F1=S+285
170 REM and joystick 2's, 15 columns to the right.
180 U2=U1+15:D2=D1+15:L2=L1+15:R2=R1+15:F2=F1+15
190 REM Draw the up arrows,
200 POKE U1,BR:POKE U1+1,BL
210 POKE U2,BR:POKE U2+1,BL
220 REM the down arrows,
230 POKE D1,TL:POKE D1+1,TR
240 POKE D2,TL:POKE D2+1,TR
250 REM left,
260 POKE L1,BR:POKE L1+40,TL
270 POKE L2,BR:POKE L2+40,TL
280 REM right,
290 POKE R1,BL:POKE R1+40,TR
300 POKE R2,BL:POKE R2+40,TR
310 REM and the fire buttons, as 2 x 2 diamonds.
320 POKE F1,BR:POKE F1+1,BL:POKE F1+40,TL:POKE F1+41,TR
330 POKE F2,BR:POKE F2+1,BL:POKE F2+40,TL:POKE F2+41,TR
340 REM Colour them all grey, 12, in colour memory.
350 FOR I=0 TO 1
360 POKE C+U1-S+I,12:POKE C+D1-S+I,12
370 POKE C+U2-S+I,12:POKE C+D2-S+I,12
380 NEXT
390 POKE C+L1-S,12:POKE C+L1-S+40,12
400 POKE C+R1-S,12:POKE C+R1-S+40,12
410 POKE C+L2-S,12:POKE C+L2-S+40,12
420 POKE C+R2-S,12:POKE C+R2-S+40,12
430 POKE C+F1-S,12:POKE C+F1-S+1,12:POKE C+F1-S+40,12:POKE C+F1-S+41,12
440 POKE C+F2-S,12:POKE C+F2-S+1,12:POKE C+F2-S+40,12:POKE C+F2-S+41,12
450 REM == The main loop ==
460 REM Read both ports, then colour each arrow white, 1, while it
470 REM is pushed, or grey, 12, when not. Fire lights up green, 5.
480 REM NOTE: a pushed switch reads 0, not 1: (J1 AND 1)=0 means up
490 REM is pushed on joystick 1.
500 J1=PEEK(56321):J2=PEEK(56320)
510 CO=12:IF(J1AND1)=0 THEN CO=1
520 POKE C+U1-S,CO:POKE C+U1-S+1,CO
530 CO=12:IF(J1AND2)=0 THEN CO=1
540 POKE C+D1-S,CO:POKE C+D1-S+1,CO
550 CO=12:IF(J1AND4)=0 THEN CO=1
560 POKE C+L1-S,CO:POKE C+L1-S+40,CO
570 CO=12:IF(J1AND8)=0 THEN CO=1
580 POKE C+R1-S,CO:POKE C+R1-S+40,CO
590 CO=12:IF(J1AND16)=0 THEN CO=5
600 POKE C+F1-S,CO:POKE C+F1-S+1,CO:POKE C+F1-S+40,CO:POKE C+F1-S+41,CO
610 CO=12:IF(J2AND1)=0 THEN CO=1
620 POKE C+U2-S,CO:POKE C+U2-S+1,CO
630 CO=12:IF(J2AND2)=0 THEN CO=1
640 POKE C+D2-S,CO:POKE C+D2-S+1,CO
650 CO=12:IF(J2AND4)=0 THEN CO=1
660 POKE C+L2-S,CO:POKE C+L2-S+40,CO
670 CO=12:IF(J2AND8)=0 THEN CO=1
680 POKE C+R2-S,CO:POKE C+R2-S+40,CO
690 CO=12:IF(J2AND16)=0 THEN CO=5
700 POKE C+F2-S,CO:POKE C+F2-S+1,CO:POKE C+F2-S+40,CO:POKE C+F2-S+41,CO
710 GOTO 500
720 REM WATCH: turn on joystick 2, then press the arrow keys and
730 REM Space: each arrow lights up while its switch is closed.
740 REM NOTE: port 1 shares its wires with the keyboard, so some keys
750 REM light up joystick 1 too. That is why games use port 2.
