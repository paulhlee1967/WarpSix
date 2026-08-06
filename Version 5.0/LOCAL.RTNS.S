* Warp Six LOCAL Routines

* INIT1: init variables & flags, clear screen.
* send initialization string to modem.
* Calls: COUT
* Destroys all registers.

INIT1
          LDA SLOTM get real modem slot
          ASL A
          ASL A
          ASL A
          ASL A multiply by 16 for system use
          STA SLOT16
          LDA #$FF
          STA UCASEFLG uppercase restrict on
          STA DCDSTATE default is no carrier
          STA HOTECHO echo hot keys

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

          JSR HOME       ;clear screen
          RTS

* INIT2: set up modem

INIT2
          JSR DELAY1 after first line, pause 1 sec.
          JSR HOME
          RTS

* GETCALL: await call, local logon, or quit command.
* Returns to Basic with REMFLG or LOCALFLG on, or
* does a JSR REMOVE and a JMP QUIT.
* Destroys all registers.

GETCALL
          LDA OKCHECK    ;number of seconds between
          STA SECONDS    ;modem checks.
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
          CLC
          RTS
:QCMD     CMP #"Q" quit cmd? (Q)
          BNE :ANYKEY
          JSR REMOVE
          JMP QUIT
:ANYKEY   LDA #1         ;a key was pressed with or without OA but not valid command
          STA $06        ;mark it as a keypress
          RTS            ;Return to basic
:MODEM    SEC
          BCS :CALL2 no

* :MCHECK: Send AT command to modem to make sure it
* is still online and waiting for a call.

:MCHECK
          CLC
          RTS            ;return to BASIC

REMOVE    CLI
          RTS

QUIT      JSR MLI
          DFB $65        ;Quit call
          DA :QPARMS

:QPARMS   DFB 4
          DFB 0
          DW $0000
          DFB 0
          DW $0000


* HANGUP: drop DTR, disable 6551 IRQ's, & return.
* Destroys A,Y.
* HANGUPM entry displays copyright message.

HANGUPM

PRIGHTS   JSR RIGHTS

HANGUP
          LDA #80
          JSR DELAYTICS  ;pause just over 1 second
          CLC
          RTS

* MOUT: send character in A to modem, regardless of
* carrier state. Preserves all registers.

MOUT      RTS

* MBUFCHK: see if data ready in MBUF.
* BEQ for no data, BNE for data.

MBUFCHK   SEI
          LDX MBUFTAIL get tail index
          CPX MBUFHEAD compare to head index
          CLI if different, data is
          RTS ready.

* CLRMBUF: clear mbuf.

CLRMBUF   SEI
          STZ MBUFHEAD   ;reset buffer pointers
          STZ MBUFTAIL
          CLI
          RTS

* MBUFIN: get a byte from mbuf.

MBUFIN    SEI
          LDX MBUFHEAD get head index
          LDA MBUF,X get byte from head
          INC MBUFHEAD inc head index
          CLI
          RTS
