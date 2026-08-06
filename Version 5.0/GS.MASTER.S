          LST OFF

* LST FILE,GS.OUTPUT

BEGIN     = $8C00        ;we need up to $99FF

          XC ON

* Warp Six BBS GS driver master file

* Instructions: assemble this file as is.
*
* You can change the pathname used to SAVe the object
* code to whatever you desire.

NOIRQ     = 0            ;always
GS        = 1            ;always
W6        = 1

* GSPort = 0 ;0=Modem port, 1=Printer port

GSPort    KBD 'Assemble for Modem Port [0] or Printer Port [1]'

          PUT EQU        ;equates
          PUT MAIN       ;vectors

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

          PUT GS.RTNS

          PUT END        ;make sure we didn't run
                         ;out of memory

          DO GSPort
          SAV GSPP.DRIVER
          ELSE
          SAV GSMP.DRIVER
          FIN
