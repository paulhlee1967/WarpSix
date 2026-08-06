* Warp Six TCP Routines (SSC + tcpser / Virtual ][)
*
* Same 6551/SSC hardware path as SSC.RTNS, tuned for tcpser
* ip232 + Virtual ][ Virtual Modem mode.
*
* vs SSC.RTNS:
* 1) Always 9600 (index 4). Never trust CONNECT digits for baud.
* 2) Software carrier (DCDSTATE) with DCDSEEN gate: VII often never
*    asserts 6551 DCD. Blind UPDCD then caused Answer->instant
*    DCDLOST->recycle loops. We only honor hardware "no carrier"
*    after hardware carrier was seen once this session.
* 3) IRQIN reads STATREG once only. A prior UPDCD-inside-IRQ read
*    cleared the 6551 IRQ flag and dropped all RX (no RING/ATA).
* 4) HANGUP = DTR drop only (&D2). No +++/ATH.
* 5) GETOK does not treat RING ('2') as OK.
*
* MODEM.INIT: ATE0V0X1S0=0&C1&D2
* Callers: use nc/netcat (raw), NOT telnet (IAC = garbage input).
* tcpser: -v <ip232> -s 9600 -S 9600 -p <listen>
*
* INIT1: init variables & flags, clear screen.
* Calls: COUT
* Destroys all registers.

INIT1
          LDA SLOTM get real modem slot
          ASL A
          ASL A
          ASL A
          ASL A multiply by 16 for system use
          STA SLOT16

          LDA #4         ;9600 before first INITSSC
          STA DEFBAUD
          STA BAUD

          LDA #$FF
          STA UCASEFLG uppercase restrict on
          STA DCDSTATE default is no carrier
          STA HOTECHO echo hot keys

          STZ DCDSEEN    ; no hardware carrier seen yet
          STZ FILESTOP user can abort TYPE cmd
          STZ ENTFLG message entry not in progress
          STZ HOURELAP
          STZ MINELAP
          STZ HOURELAP
          STZ RCODE
          STZ LOCALFLG
          STZ REMFLG
          STZ CHATFLG
          STZ MODEFLG normal output mode
          STZ NUMCHAR
          STZ LEVEL
          STZ MBUFHEAD
          STZ MBUFTAIL
          STZ PRIVATE    ;private output mode off
          STZ HOTFLG     ;hotkeys off
          STZ WWCHAR
          STZ WWACTV
          STZ PSEFLAG
          STZ ANSIFLAG

          LDA #<IRQIN    ;ensure irq vector points to
          STA $3FE       ;our routine!
          LDA #>IRQIN
          STA $3FF

          JSR INITSSC    ;must re-init 6551 (v4 behavior)

          JSR HOME       ;clear screen
          RTS

* INIT2: set up modem — force 9600 for tcpser/VII

INIT2     LDA #4         ;9600 — ignore shared MAIN DEFBAUD
          STA DEFBAUD
          STA BAUD
          JSR INITSSC

          LDA #$FF
          STA :FLAG      ;first time through
          JSR DELAY1

* Send Modem.Init file to modem

          LDA :MPATH1    ;set pointer to pathname
          STA OPATH
          LDA :MPATH1+1
          STA OPATH+1

          JSR OPEN
          BNE :ERR2

          LDA OREFNUM get refnum
          STA RREFNUM save for read
          STA CLREFNUM save for close

          LDA #<CBUF
          STA RBUFPTR
          LDA #>CBUF
          STA RBUFPTR+1
          LDA #1 one byte at a time
          STA RREQCNT
          STZ RREQCNT+1

:READ     JSR MLI
          DFB #$CA read the Modem.Init file
          DA RPARMS
          BNE :CLOSE2 close on error

          LDA CBUF get char from file

          AND #%01111111 kill high bit
          CMP #$0D
          BNE :OUT
          PHA
          JSR CLRMBUF
          PLA

:OUT      JSR MOUT

          CMP #$0D
          BEQ :GETOK

          LDA #2
          JSR DELAYTICS
          BRA :READ

:MPATH1   DA :MPATH
:MPATH    STR 'MODEM.INIT'

:CLOSE2   PHA save error code if any
          JSR CLOSE
          PLA recover err code
          BEQ :OK
          CMP #$4C end of file encountered?
          BEQ :OK no, real error

:ERR2     JMP ERROUT let BI handle unexpected error

:GETOK    BIT :FLAG
          BPL :GETOK1
          STZ :FLAG
          LDA #120
          JSR DELAYTICS pause after 1st line
          BRA :READ and continue...

:GETOK1   LDA #3 time out in 3 seconds
          JSR GETRESULT
          BCS :NORES
          LDA RESBUF
          CMP #'0'
          BNE :RING
:BETWIXT  LDA #30
          JSR DELAYTICS
          BRA :READ
:RING     CMP #'2'
          BEQ :BETWIXT

:NORES    JSR HANGUP
          JSR CLOSE
          LDA #3 device not connected
          BNE :ERR2 always
:OK
          JSR HOME
          RTS
:FLAG     DS 1

* CALLCHK: see if call coming in. C=0 means yes, C=1 no.
* Calls: MBUFCHK, MBUFIN, PRINT. Destroys all registers.

CALLCHK   JSR MBUFCHK data from modem?
          BEQ NORING no, continue
          JSR MBUFIN get modem character
          AND #%01111111 kill high bit
          CMP #'2' ring result code?
          BNE NORING
          JSR PRINT
          HEX 8D
          ASC "Ring.",8D00
          CLC clear means ring
          RTS
NORING    SEC set means no ring
          RTS

* GETCALL: await call, local logon, or quit command.
* Returns to Basic with REMFLG or LOCALFLG on, or
* does a JSR REMOVE and a JMP QUIT.
* Destroys all registers.

GETCALL
          LDA OKCHECK    ;number of seconds between
          STA SECONDS    ;modem checks
          LDA #60
          STA STICS
:CALL2    JSR CHKVBL
          LDA SECONDS
          BEQ :MCHECK
:CALL3    LDA KEYBD
          BPL :MODEM no
          STA STROBE kill strobe for next time
          BIT OAKEY
          BPL :ANYKEY    ;A key was pressed without OA so can't be a command
          JSR UPSHIFT
          CMP #"L" logon command? (L)
          BNE :QCMD no, check for quit cmd
          LDA #$FF enable local keybd
          STA LOCALFLG do it
          STZ PSEFLAG
          RTS
:QCMD     CMP #"Q" quit cmd? (Q)
          BNE :ANYKEY
          JSR REMOVE
          JMP QUIT
:ANYKEY   LDA #1         ;a key was pressed with or without OA but not valid command
          STA $06        ;mark it as a keypress
          RTS            ;Return to basic
:MODEM    JSR CALLCHK call coming in?
          BCS :CALL2 no
          JSR ANSWER answer routine
          BEQ :NOCARR 0=no carrier
          STA BAUD save baud rate
          BIT ADJBPS adjust bps rate?
          BPL :NEXT flag off; stay fixed.
          JSR DOBAUD adjust our baud rate
:NEXT

          LDA #70
          JSR DELAYTICS
          JSR CLRMBUF
          STZ NUMCHAR

          LDA #$FF turn on REMFLG (caller online)
          STA REMFLG

          BIT DETECT auto-detect on?

          BMI :PSEID check for ProTERM Special

          CLC
          RTS

:NOCARR
          JSR HANGUP
          JSR INIT1
          JSR INIT2
          BRA GETCALL

:NORES    JSR INIT2
          LDA #3         ;no device connected error
          JMP ERROUT

* :MCHECK: periodic wake back to BASIC (same as LOCAL).
* Do NOT send AT here - an AT during RING confuses WiModem/
* tcpser-style modems, and GETOK treating '2' as success was
* clearing the RING from MBUF before CALLCHK could answer.

:MCHECK   CLC
          RTS            ;return to BASIC

* Check if user has ProTERM Special Emulation
* (timing aligned with GS.RTNS - 20 tics was too short for WiModem)
*
* RX bytes are stored as low ASCII (bit7 clear). Compare with
* AND #$7F. Always CLRMBUF on exit so a failed ANSI probe's
* ESC[n;mR reply cannot leak into GETLN as "garbage typing".

:PSEID    LDA #$05
          JSR MOUT

          LDA #45
          STA TICS

:WAIT     JSR CHKVBL
          LDA TICS
          BEQ :ANSI

          JSR MBUFCHK
          BEQ :WAIT

          JSR MBUFIN
          AND #%01111111
          CMP #$1D
          BNE :WAIT
          LDA #$FF using ProTERM special
          STA PSEFLAG
          JSR CLRMBUF
          CLC
          RTS

* Ask ANSI terminal for cursor position (must be low ASCII;
* MPRINT/ASC would send high-bit chars over 8N1 TCP).

:ANSI     LDA #$1B       ; ESC
          JSR MOUT
          LDA #2
          JSR DELAYTICS
          LDA #'['
          AND #$7F
          JSR MOUT
          LDA #2
          JSR DELAYTICS
          LDA #'6'
          AND #$7F
          JSR MOUT
          LDA #2
          JSR DELAYTICS
          LDA #'n'
          AND #$7F
          JSR MOUT

          LDA #45
          STA TICS

:WAIT2    JSR CHKVBL
          LDA TICS
          BEQ :EXIT9

          JSR MBUFCHK
          BEQ :WAIT2

          JSR MBUFIN
          AND #%01111111
          CMP #$1B
          BNE :WAIT2

          LDA #128 using ANSI
          STA PSEFLAG

          LDA #10
          JSR DELAYTICS

:EXIT9    JSR CLRMBUF
          CLC
          RTS

* Get result from modem or timeout.
* Carry clear if result obtained; set if not.
* Enter with # of seconds to timeout in A.
*
* TCP variant: collect digits only. Skips CR/LF and any
* non-digit (ATE1 echo of "ATA", spaces, etc.) so a fast
* CONNECT numeric code is not lost to echo pollution.

GETRESULT
          STA SECONDS
          LDA #60
          STA STICS
          LDA #' '
          STA RESBUF     ;zero out buffer
          STA RESBUF+1
          STZ :INDEX

:OK1      JSR CHKVBL
          LDA SECONDS
          BEQ :FAILURE

:LOOP     JSR MBUFCHK wait for result code
          BEQ :OK1 branch on no data
          JSR MBUFIN get a byte
          AND #%01111111 kill high bit

          CMP #$0D CR?
          BEQ :CR

          CMP #'0'
          BLT :LOOP      ;ctrl / echo letters / junk
          CMP #'9'+1
          BGE :LOOP      ;non-digit

          LDY :INDEX
          STA RESBUF,Y   ;save digit
          INC :INDEX
          LDY :INDEX
          CPY #2
          BLT :LOOP      ;need up to 2 digits
:TEST     CLC
          RTS

* CR ends a numeric result. If we have no digits yet
* (leading blank line), keep waiting.

:CR       LDA :INDEX
          BEQ :LOOP
          BRA :TEST

:FAILURE  SEC
          RTS

:INDEX    DS 1

* ANSWER: ATA, short settle, force software carrier online.
* Always returns baud index 4 (9600). Returns 0 only if we
* explicitly see NO CARRIER ('3') before going online.
*
* Do not poll hardware DCD for success — VII is unreliable and
* UPDCD-without-DCDSEEN caused Answer->DCDLOST recycle loops.

ANSWER
          JSR PRINT
          ASC "Answering...",8D00

          STZ DCDSEEN
          JSR CLRMBUF

          LDA #$41       ; low-ASCII ATA + CR
          JSR MOUT
          LDA #2
          JSR DELAYTICS
          LDA #$54
          JSR MOUT
          LDA #2
          JSR DELAYTICS
          LDA #$41
          JSR MOUT
          LDA #2
          JSR DELAYTICS
          LDA #$0D
          JSR MOUT

* ~1s settle; watch for immediate NO CARRIER only

          LDA #60
          STA TICS
:SETTLE   JSR CHKVBL
          LDA TICS
          BEQ :ONLINE

          LDX MBUFTAIL
          CPX MBUFHEAD
          BEQ :SETTLE
          JSR MBUFIN
          AND #%01111111
          CMP #'3'
          BNE :SETTLE
          LDA #15
          STA TICS
:PEEK     JSR CHKVBL
          LDA TICS
          BEQ :SETTLE
          LDX MBUFTAIL
          CPX MBUFHEAD
          BEQ :PEEK
          JSR MBUFIN
          AND #%01111111
          CMP #$0D
          BEQ :NOCAR
          CMP #' '
          BEQ :NOCAR
          BRA :SETTLE

:ONLINE   JSR CLRMBUF
          LDY SLOT16
          LDA STATREG,Y
          AND #%00100000
          BNE :SOFT
          LDA #$FF
          STA DCDSEEN
:SOFT     STZ DCDSTATE
          LDA #4
          RTS

:NOCAR    STZ DCDSEEN
          LDA #$FF
          STA DCDSTATE
          LDA #0
          RTS

* UPDCD: update DCDSTATE from 6551 DCD (bit 5).
* Enter with A = current STATREG value (caller already read it),
* or call UPDCDRD to read status first.
* If hardware never showed carrier this session (DCDSEEN=0),
* do not force offline — VII often leaves DCD low forever.
* Once DCDSEEN is set, hardware no-carrier means real drop.
*
* IMPORTANT: 6551 clears IRQ when STATREG is read. IRQIN must
* read status once and pass it here — never re-read in the IRQ
* path or RX (RING) is lost.

UPDCDRD   PHY
          LDY SLOT16
          LDA STATREG,Y
          BRA UPDCD1

UPDCD     PHY            ; A already holds STATREG
UPDCD1    AND #%00100000 ; DCD set = no carrier
          BEQ :UP
          BIT DCDSEEN
          BPL :OUT       ; never saw carrier; keep software state
          STA DCDSTATE
          BRA :OUT
:UP       LDA #$FF
          STA DCDSEEN
          STZ DCDSTATE
:OUT      PLY
          RTS

DCDSEEN   DS 1
RESBUF    DS 2

* GETOK: get OK result code (0) from modem or timeout.
* On return, carry clear if successful, set if not.

GETOK     LDA #3
          JSR GETRESULT
          BCS :FAILURE
:TEST     LDA RESBUF
          CMP #'0'       ;ok only — do NOT accept RING '2'
          BEQ :SUCCESS
          JSR DELAY1
          JSR CLRMBUF
:FAILURE  SEC
          RTS

:SUCCESS  LDA #30
          JSR DELAYTICS
          JSR CLRMBUF
          CLC
          RTS

* Disable interrupt source

REMOVE    SEI
          LDY SLOT16
          LDA #%00000010 ;no irq's
          STA CMDREG,Y
          LDA STATREG,Y
          LDA DATAREG,Y
          LDA STATREG,Y
          LDA IRQV
          STA $3FE
          LDA IRQV+1
          STA $3FF
          CLI
          RTS

QUIT      JSR MLI
          DFB $65        ;Quit call
          DA :QPARMS

:QPARMS   DFB 4
          DFB 0
          DW $0000
          DFB 0
          DW $0000

* INITSSC: initialize SSC for use, dropping DTR.
* DOBAUD entry point will set baud without hanging up.
* Destroys all registers.

INITSSC   SEI
          LDY SLOT16 get slot offset
          LDA #$0
          STA STATREG,Y reset acia
          STA CMDREG,Y dropping DTR here
          LDY SLOT16
          LDA #%00001001 enable DTR and rcvr irqs
          STA CMDREG,Y fall through to DOBAUD

* DOBAUD: Set baud rate without resetting 6551

DOBAUD    SEI
          LDY BAUD       ;check user's value
          CPY #5+1       ;outside legal range?
          BGE :BAD
          CPY #0         ;zero?
          BNE :GOOD
:BAD      LDY #3         ;force to 2400 if bad

:GOOD
          LDA #%00010000 set baud rate (won't hang up)
          LDX BAUD
          LDY SLOT16
          ORA BAUDOR-1,X into baud 'or' table
          STA CTRLREG,Y
          LDA STATREG,Y updates all registers in 6551
          CLI
          RTS

* HANGUP: DTR drop only (tcpser &D2). No +++/ATH — those need
* correct baud and leave the virtual modem stuck if they fail.

HANGUPM   LDA RCODE
          BEQ PRIGHTS
          CMP #3
          BEQ PRIGHTS
          BNE HANGUP

PRIGHTS   JSR RIGHTS

HANGUP
          SEI

          STZ DCDSEEN
          LDA #$FF
          STA DCDSTATE

          LDA #4         ; known baud before re-init
          STA BAUD

          LDY SLOT16
          LDA #$0
          STA STATREG,Y  ; reset ACIA
          STA CMDREG,Y   ; DTR off -> tcpser &D2 hangup

          CLI
          LDA #40        ; hold DTR low
          JSR DELAYTICS
          SEI

          LDY SLOT16
          LDA #%00001001 ; DTR on, RX IRQs
          STA CMDREG,Y
          JSR DOBAUD     ; 9600 (CLI inside)

          LDA #30
          JSR DELAYTICS
          JSR CLRMBUF

          STZ DCDSEEN
          LDA #$FF
          STA DCDSTATE
          CLC
          RTS

* Baud Rate 'OR' table for 6551

BAUDOR    DFB $06 300 baud 'or' value
          DFB $08 1200
          DFB $0A 2400
* DFB $0C 4800
          DFB $0E 9600
          DFB $0F 19200

* IRQIN: 6551 IRQ — DCD change and/or RX data.
* Read STATREG exactly once (clears IRQ). Pass to UPDCD.

IRQIN     PHA
          PHX
          PHY

          LDY SLOT16
          LDA STATREG,Y  ; one read only — clears IRQ
          PHA            ; save status for RX checks
          JSR UPDCD      ; uses A = status
          PLA
          TAX
          BPL :OURS

:DATACHK  AND #%00001000 ; RX full?
          BEQ :OURS

:MAYBE    TXA
          AND #%00000111 ; error bits
          BEQ :SKIP
          LDA DATAREG,Y
          BRA :OURS

:SKIP     LDA DATAREG,Y
          AND #%01111111 ; strip 8th/parity; keep low ASCII
          LDX MBUFTAIL   ; FILTER sets high bit for GETLN
          STA MBUF,X
          INC MBUFTAIL

          LDX MBUFHEAD
          CPX MBUFTAIL
          BNE :OURS
          DEC MBUFTAIL

:OURS     PLY
          PLX
          PLA
          CLI
          RTI

* MOUT: send character in A to modem, regardless of
* carrier state. Preserves all registers.

MOUT      PHX
          PHY
          PHA

          LDY SLOT16
:SEND     LDA STATREG,Y
          AND #%00010000
          BNE :READY

          LDX #$40
:WAIT     NOP
          DEX
          BNE :WAIT
          BEQ :SEND

:READY    PLA
          STA DATAREG,Y
          PLY
          PLX
          RTS

* MBUFCHK: refresh DCD (separate status read OK here — not in
* IRQ), then test MBUF. BEQ = empty, BNE = data ready.

MBUFCHK   JSR UPDCDRD
          LDX MBUFTAIL
          CPX MBUFHEAD
          RTS

* CLRMBUF: clear mbuf.

CLRMBUF   PHP
          SEI
          PHA            ;save A
          PHY            ;save Y
          STZ MBUFHEAD   ;reset buffer pointers
          STZ MBUFTAIL
          LDY SLOT16
          LDA STATREG,Y  ;ensure no irq pending
          LDA DATAREG,Y  ;and no data available.
          PLY            ;restore Y
          PLA            ;restore A
          PLP
          RTS

* MBUFIN: get a byte from mbuf.

MBUFIN    PHP
          SEI
          LDX MBUFHEAD get head index
          LDA MBUF,X get byte from head
          INC MBUFHEAD inc head index
          PLP
          RTS
