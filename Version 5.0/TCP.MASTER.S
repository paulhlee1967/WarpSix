          LST OFF

BEGIN     = $8C00        ;we need up to $99FF

          XC ON

* Warp Six BBS TCP Master file
*
* SSC hardware + tcpser / Virtual ][ virtual-modem answer path.
* Assemble this file as is (Merlin).

GS        = 0            ;always 0
NOIRQ     = 0            ;set for LOCAL.DRIVER
W6        = 1            ;always 1 for Warp Six

          PUT EQU        ;equates
          PUT MAIN       ;main module
          LST OFF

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

          PUT TCP.RTNS   ;SSC + fast virtual-modem rtns

          PUT END        ;make sure we didn't run
                         ;out of memory

          SAV TCP.DRIVER
