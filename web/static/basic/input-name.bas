10 REM == Asking a question ==
20 REM INPUT waits for you to type something and press RETURN. A
30 REM name that ends in $, like N$, holds text: a string.
40 PRINT "WHAT IS YOUR NAME?"
50 INPUT N$
60 PRINT "HELLO "; N$; "!"
70 IF LEN(N$) > 8 THEN PRINT "WHAT A LONG NAME."
80 GOTO 40
90 REM NOTE: INPUT adds its own question mark. INPUT "NAME";N$ puts
100 REM the question and the answer on one line. IF runs the rest of
110 REM its line only when its test is true.
120 REM WATCH: Inside the program lists N$ with what you typed.
