* Copyright message routine

RIGHTS    LDX #0
:PRINT    LDA :MSG,X
          BEQ :EXIT
          JSR COUT
          INX
          BNE :PRINT     ;always (stringlen < 255 always)
:EXIT     RTS

:MSG      HEX 8D         ;cr cr
          ASC "Driver v5.0"
          HEX 8D00       ;cr end
