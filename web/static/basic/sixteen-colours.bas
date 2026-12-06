10 REM == The 16 colours of the C64 ==
20 REM Every colour has a number, 0 to 15, wherever it is used: the
30 REM border 53280, the background 53281, text and sprites.
40 REM NOTE: the blue bar, 6, matches the background, so it hides.
50 PRINT "{CLR}{WHT}  THE 16 COLOURS OF THE C64":PRINT
60 REM 646 holds the colour PRINT writes in. RVS ON turns spaces
70 REM into solid blocks of that colour.
80 FOR C=0 TO 15:READ N$
90 POKE 646,C:PRINT "  {RVS ON}        {RVS OFF} ";
100 POKE 646,1:PRINT C;TAB(16);N$
110 NEXT
120 POKE 646,14
130 REM TRY: type POKE 53281,0 on the screen. Which bar hides now?
140 REM WATCH: point at a bar. The inspector names its colour, and
150 REM shows the colour memory address that holds it.
160 DATA BLACK,WHITE,RED,CYAN,PURPLE,GREEN,BLUE,YELLOW
170 DATA ORANGE,BROWN,LIGHT RED,DARK GREY,GREY,LIGHT GREEN,LIGHT BLUE,LIGHT GREY
