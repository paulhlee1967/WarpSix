* RECV master

          DSK RECV

          PUT XEQU

          JSR RECV
          JMP UNLOAD

          PUT XYGLOBALS
          PUT RECV       ;XModem receive
          PUT CRC        ;CRC calc routines
          PUT END2
