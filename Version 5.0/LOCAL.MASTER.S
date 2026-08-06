          LST OFF

BEGIN     = $8C00        ;we need up to $99FF

          XC ON

* Warp Six BBS Local Master file

* You can change the pathname used to SAVe the object
* code to whatever you desire.

GS        = 0            ;always 0
NOIRQ     = 1            ;set for LOCAL.DRIVER
W6        = 1            ;always 1 for Warp Six

          PUT EQU        ;equates
          PUT MAIN       ;main module

          PUT GETLN      ;line input routine
          PUT FILTER     ;input filter
          PUT OUTPUT     ;output routine
          PUT TOBASIC    ;pass data to BASIC
          PUT WRAP       ;word wrap routines
          PUT CURSOR     ;cursor routines
          PUT SHIFT      ;case shift routines
          PUT PARSE      ;parse BI cmd
          PUT TYPE       ;TYPE command
          PUT WARNINGS   ;warning msgs
          PUT LOGON      ;logon routine
          PUT RIGHTS     ;copyright routine

          PUT LOCAL.RTNS ;machine specific rtns

          PUT END        ;make sure we didn't run
                         ;out of memory

          SAV LOCAL.DRIVER
