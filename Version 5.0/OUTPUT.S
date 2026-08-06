* OUTPUT routine. Connected with PR#A$nnnn
* This routine is handles output via COUT. Output
* (including basic PRINT statements) passes through
* here. Routes to screen and/or modem.
* Calls: MOUT, C3COUT1, DCDLOST.

OUTPUT    STA :OUTTEMP
          PHA
          PHX
          PHY

          BIT REMFLG is modem active?
          BPL :OUTEX no, dump to screen only
          LDY DCDSTATE carrier present?
          BNE :NOCARR no

* Check if sending ANSI extended character

          BIT ANSIFLAG
          BMI :MODEMCK2  ;yes, skip straight to MOUT. We know ANSI is on.

* Check for emulation

          LDY PSEFLAG
          BNE :ANSICK    ;yes, skip filter & check for ANSI

* Modem filter

          CMP #$A0 non control?
          BGE :MODEMCK

          CMP #$8D cr?
          BEQ :MODEMCK
          CMP #$88 backspace?
          BEQ :MODEMCK
          CMP #$87 ^G?
          BEQ :MODEMCK
          CMP #$8C ^L?
          BEQ :MODEMCK
          BNE :EXIT      ;filter it!

:ANSICK   LDY PSEFLAG
          CPY #128
          BNE :MODEMCK   ;no, do ASCII send
          LDA OUTTEMP2   ;was character from TYPE
          BNE :MODEMCK2  ;yes, not null so send it
          LDA :OUTTEMP   ;load our regular character and fall through to ASCII send

:MODEMCK  AND #%01111111 kill high bit of output
:MODEMCK2 JSR MOUT
          ORA #%10000000 restore high bit

          CMP #$8D was it CR?
          BNE :OUTEX if not, we're done.

* BIT LFFLAG send LF flag on?
* BPL :OUTEX if not, we're done

          LDA #$8A add line feed after CR
          BRA :MODEMCK always

:NOCARR   JSR DCDLOST inform BASIC

:OUTEX    LDA :OUTTEMP

          BIT PRIVATE private mode?
          BMI :EXIT if so, no screen output

          CMP #$88       ;print backspace
          BEQ :SCRPRT

          CMP #$8C allow ^L to clear screen
          BEQ :SCRPRT

          CMP #$8D       ;print CR
          BEQ :SCRPRT

* Mod to allow mousetext on local console

          CMP #$8F       ;turn on inverse
          BEQ :SCRPRT

          CMP #$8E       ;turn off inverse
          BEQ :SCRPRT

          CMP #$9B       ;turn on mousetext
          BEQ :SCRPRT

          CMP #$98       ;turn off mousetext
          BEQ :SCRPRT

* End mousetext mod

          CMP #$A0 control character?
          BLT :EXIT don't print it

:SCRPRT   JSR C3COUT1 80 column printchar

:EXIT     PLY
          PLX
          PLA
          CLC
          RTS

:OUTTEMP  DS 1
