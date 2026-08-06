* Warp Six Uthernet II Routines (Gate 4)
*
* Gate 2 PASS: 2591  Gate 3 PASS: 2875 (END $973A, ~709 free)
* Gate 4: MOUT + RX poll into MBUF + DCD drop detect
*
* Soft-switches + SLOT16 (slot<<4). Poke SLOTM before INIT.
* Edit MY* for LAN. No DHCP. 8KB sock0 TX/RX (mask $1FFF).

UTMR      = $C084
UTAH      = $C085
UTAL      = $C086
UTDATA    = $C087

SCOPEN    = $01
SCLISTEN  = $02
SCDISCON  = $08
SCCLOSE   = $10
SCSEND    = $20
SCRECV    = $40

SMTCP     = $01

STINIT    = $13
STLISTEN  = $14
STESTAB   = $17

TXBASEH   = $40          ; sock0 TX $4000
RXBASEH   = $60          ; sock0 RX $6000
BUFMASKH  = $1F          ; 8KB mask $1FFF

* INIT1

INIT1
          LDA SLOTM
          ASL A
          ASL A
          ASL A
          ASL A
          STA SLOT16

          LDA #$FF
          STA UCASEFLG
          STA DCDSTATE
          STA HOTECHO

          STZ FILESTOP
          STZ ENTFLG
          STZ HOURELAP
          STZ MINELAP
          STZ HOURELAP
          STZ RCODE
          STZ LOCALFLG
          STZ REMFLG
          STZ CHATFLG
          STZ MODEFLG
          STZ NUMCHAR
          STZ LEVEL
          STZ MBUFHEAD
          STZ MBUFTAIL
          STZ PRIVATE
          STZ HOTFLG
          STZ WWCHAR
          STZ WWACTV
          STZ PSEFLAG
          STZ ANSIFLAG

          JSR HOME
          RTS

* INIT2

INIT2
          JSR INITW5100
          BCC :OK
          LDA #3
          JMP ERROUT
:OK       JSR HOME
          RTS

* GETCALL

GETCALL
          LDA OKCHECK
          STA SECONDS
          LDA #60
          STA STICS
:CALL2    JSR CHKVBL
          LDA SECONDS
          BEQ :MCHECK
:CALL3    LDA KEYBD
          BPL :NET
          STA STROBE
          BIT OAKEY
          BPL :ANYKEY
          JSR UPSHIFT
          CMP #"L"
          BNE :QCMD
          LDA #$FF
          STA LOCALFLG
          STZ PSEFLAG
          CLC
          RTS
:QCMD     CMP #"Q"
          BNE :ANYKEY
          JSR REMOVE
          JMP QUIT
:ANYKEY   LDA #1
          STA $06
          RTS

:NET      JSR CONNCHK
          BCS :CALL2
          JSR CLRMBUF
          STZ NUMCHAR
          LDA #$FF
          STA REMFLG
          STZ DCDSTATE
          CLC
          RTS

:MCHECK   CLC
          RTS

REMOVE
          JSR SOCKSHUT
          CLI
          RTS

QUIT      JSR MLI
          DFB $65
          DA :QPARMS

:QPARMS   DFB 4
          DFB 0
          DW $0000
          DFB 0
          DW $0000

HANGUPM

PRIGHTS   JSR RIGHTS

HANGUP
          JSR SOCKHANG
          LDA #$FF
          STA DCDSTATE
          CLC
          RTS

* MOUT: send A to TCP. Preserves all regs. Drops if not ESTAB.

MOUT
          PHX
          PHY
          PHA
          JSR READSR
          CMP #STESTAB
          BNE :OUT

:WAITFS   LDA #>$0420    ; TX free size
          LDX #<$0420
          JSR SETADDR
          JSR RDATA
          STA RSRH
          JSR RDATA
          ORA RSRH
          BEQ :WAITFS    ; wait for >=1 free

          LDA #>$0424    ; TX write ptr
          LDX #<$0424
          JSR SETADDR
          JSR RDATA
          STA PTRH
          JSR RDATA
          STA PTRL

          LDA PTRH
          AND #BUFMASKH
          ORA #TXBASEH
          LDX PTRL
          JSR SETADDR
          PLA            ; char
          PHA
          JSR WDATA

          INC PTRL
          BNE :WRPTR
          INC PTRH
:WRPTR    LDA #>$0424
          LDX #<$0424
          JSR SETADDR
          LDA PTRH
          JSR WDATA
          LDA PTRL
          JSR WDATA

          LDA #SCSEND
          JSR SOCKCMD

:OUT      PLA
          PLY
          PLX
          RTS

* MBUFCHK: poll carrier + RX, then test MBUF

MBUFCHK
          JSR UPDCD
          JSR POLLRX
          SEI
          LDX MBUFTAIL
          CPX MBUFHEAD
          CLI
          RTS

CLRMBUF
          SEI
          STZ MBUFHEAD
          STZ MBUFTAIL
          CLI
          RTS

MBUFIN
          SEI
          LDX MBUFHEAD
          LDA MBUF,X
          INC MBUFHEAD
          CLI
          RTS

* UPDCD: if not ESTABLISHED, mark offline

UPDCD
          JSR READSR
          CMP #STESTAB
          BEQ :OK
          LDA #$FF
          STA DCDSTATE
:OK       RTS

* POLLRX: drain W5100 RX into MBUF (stop if MBUF full)

POLLRX
          LDA #>$0426    ; RX_RSR
          LDX #<$0426
          JSR SETADDR
          JSR RDATA
          STA RSRH
          JSR RDATA
          STA RSRL
          ORA RSRH
          BEQ :DONE

          LDA #>$0428    ; RX_RD
          LDX #<$0428
          JSR SETADDR
          JSR RDATA
          STA PTRH
          JSR RDATA
          STA PTRL

          LDY #0         ; bytes taken this pass
:LOOP     LDA RSRL
          ORA RSRH
          BEQ :COMMIT

          LDX MBUFTAIL
          TXA
          INC A
          CMP MBUFHEAD
          BEQ :COMMIT    ; MBUF full

          LDA PTRH
          AND #BUFMASKH
          ORA #RXBASEH
          LDX PTRL
          JSR SETADDR
          JSR RDATA
          SEI
          LDX MBUFTAIL
          STA MBUF,X
          INC MBUFTAIL
          CLI

          INC PTRL
          BNE :DEC
          INC PTRH
:DEC      LDA RSRL
          BNE :D1
          DEC RSRH
:D1       DEC RSRL
          INY
          BNE :LOOP      ; Y wrap: commit (max 256/pass)
          BRA :COMMIT

:COMMIT   CPY #0
          BEQ :DONE
          LDA #>$0428
          LDX #<$0428
          JSR SETADDR
          LDA PTRH
          JSR WDATA
          LDA PTRL
          JSR WDATA
          LDA #SCRECV
          JSR SOCKCMD
:DONE     RTS

* --- W5100 helpers ---

SETADDR
          PHY
          LDY SLOT16
          STA UTAH,Y
          TXA
          STA UTAL,Y
          PLY
          RTS

WDATA
          PHY
          LDY SLOT16
          STA UTDATA,Y
          PLY
          RTS

RDATA
          PHY
          LDY SLOT16
          LDA UTDATA,Y
          PLY
          RTS

SOCKCMD
          PHA
          LDA #>$0401
          LDX #<$0401
          JSR SETADDR
          PLA
          JSR WDATA
:WAIT     LDA #>$0401
          LDX #<$0401
          JSR SETADDR
          JSR RDATA
          BNE :WAIT
          RTS

READSR
          LDA #>$0403
          LDX #<$0403
          JSR SETADDR
          JMP RDATA

CONNCHK
          JSR READSR
          CMP #STESTAB
          BNE :NO
          CLC
          RTS
:NO       SEC
          RTS

INITW5100
          LDY SLOT16
          LDA #$80
          STA UTMR,Y
          LDA #$03
          STA UTMR,Y

          LDA UTMR,Y
          AND #$03
          CMP #$03
          BNE :FAIL

          LDA #>$0001
          LDX #<$0001
          JSR SETADDR
          LDX #0
:CFG      LDA MYCFG,X
          JSR WDATA
          INX
          CPX #18
          BLT :CFG

          LDA #>$001A
          LDX #<$001A
          JSR SETADDR
          LDA #$03
          JSR WDATA
          LDA #$03
          JSR WDATA

          JSR SOCKLISTEN
          BCC :OK
:FAIL     SEC
          RTS
:OK       CLC
          RTS

SOCKLISTEN
          LDA #>$0400
          LDX #<$0400
          JSR SETADDR
          LDA #SMTCP
          JSR WDATA

          LDA #>$0404
          LDX #<$0404
          JSR SETADDR
          LDA MYPORT
          JSR WDATA
          LDA MYPORT+1
          JSR WDATA

          LDA #SCOPEN
          JSR SOCKCMD

          LDY #$40
:WINIT    LDX #$00
:WINIT1   JSR READSR
          CMP #STINIT
          BEQ :DOLIST
          DEX
          BNE :WINIT1
          DEY
          BNE :WINIT
          SEC
          RTS

:DOLIST   LDA #SCLISTEN
          JSR SOCKCMD

          LDY #$40
:WLIST    LDX #$00
:WLIST1   JSR READSR
          CMP #STLISTEN
          BEQ :OK
          DEX
          BNE :WLIST1
          DEY
          BNE :WLIST
          SEC
          RTS
:OK       CLC
          RTS

SOCKHANG
          LDA #SCDISCON
          JSR SOCKCMD
          LDA #SCCLOSE
          JSR SOCKCMD
          JMP SOCKLISTEN

SOCKSHUT
          LDA #SCCLOSE
          JMP SOCKCMD

* vars for TX/RX pointer math

PTRL      DS 1
PTRH      DS 1
RSRL      DS 1
RSRH      DS 1

* Static host config: GAR(4) SUBR(4) SHAR(6) SIPR(4)

MYCFG
MYGW      HEX C0,A8,01,01
MYMASK    HEX FF,FF,FF,00
MYMAC     HEX 00,08,DC,A2,11,22
MYIP      HEX C0,A8,01,C8

MYPORT    HEX 19,66              ; TCP 6502
