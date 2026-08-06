          LST OFF

BEGIN     = $8C00        ;we need up to $99FF

          XC ON

* Warp Six BBS Uthernet II Master file (Gate 4)
*
* Gate 2 PASS: 2591  Gate 3 PASS: 2875 (~709 free)
* Gate 4: MOUT + RX->MBUF. Prefer size <= SSC (3393); hard stop $9A00.
* Assemble this file. Rename -> WARP6.DRIVER for live use.

GS        = 0            ;always 0
NOIRQ     = 1            ;poll mode (no W5100 IRQ yet)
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

          PUT UTHERNET.RTNS ;machine specific rtns

          PUT END        ;make sure we didn't run
                         ;out of memory

          SAV UTHERNET.DRIVER
