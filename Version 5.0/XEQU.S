* XYmodem Globals

W6        = 1

BEGIN     = $8C00        ;we need up to $99FF
          ORG BEGIN-$2000-$300-$400

          XC ON

* Firmware Addresses

CROUT     = $FD8E
C3COUT1   = $C307
COUT      = $FDED
COUT1     = $FDF0
CLREOL    = $FC9C
PRBYTE    = $FDDA
KEYBD     = $C000
STROBE    = $C010
OURCH     = $57B
IOSAVE    = $FF4A
IOREST    = $FF3F

* ProDOS & Basic.System

MLI       = $BF00
TIMEVEC   = $BF06        ;clock driver vector  -  see EQU.S IRQ-safe note
DATE      = $BF90
TIME      = $BF92
ERROUT    = $BE09        ;BI err handler
BADCALL   = $BE8B        ;convert BI err to Aplsoft #
FREBUFR   = $BEF8
VPATH1    = $BE6C

VARTAB    = $69

* Xmodem equates

SOH       = $01
ACK       = $06
NAK       = $15
CAN       = $18
EOT       = $04
BS        = $08
C         = 'C'          ;for crc option
K         = 'K'          ;for 1K option
L         = 'L'          ;for 4K option
G         = 'G'          ;for Ymodem-G option
                         ;(Ymodem-G not supported)
STX       = $02          ;for 1K block
SSTX      = $82          ;for 4K block

FNBUF     = $200

* ProDOS Xmodem equates

SSOH      = $81          ;SOH+%10000000
SYN       = $16
ETB       = $17

* Zero page locations used

XPTR      = $FA          ;$FA & $FB
PRTADR    = $FE          ;$FE & $FF
CRC       = $19          ;$19 & $1A
STOP      = $1B          ;$1B & $1C
SIZE      = $1D          ;$1D & $1E
TEMP      = 0            ;$00 & $01

* Main module dependencies
* Must be updated if MAIN.s is changed.

          LST ON
          DAT

LINBUF    = BEGIN-$200

DCDSTATE  = BEGIN+$09
MOUTV     = BEGIN+$0E
MBUFCKV   = BEGIN+$11
MBUFINV   = BEGIN+$14
CLEARV    = BEGIN+$2C
REMFLG    = BEGIN+$34
LEVEL     = BEGIN+$36

STICS     = BEGIN+$4F
SECONDS   = BEGIN+$50

OPATH     = BEGIN+$5A
OREFNUM   = BEGIN+$5E
CLPARMS   = BEGIN+$5F
CLREFNUM  = BEGIN+$60
RPARMS    = BEGIN+$61
RREFNUM   = BEGIN+$62
RBUFPTR   = BEGIN+$63
RREQCNT   = BEGIN+$65
RXFRCNT   = BEGIN+$67

OPEN      = BEGIN+$6B
CLOSE     = BEGIN+$72     ; MAIN CLOSE (IRQ-safe / TIMEVEC)
GETTIME   = BEGIN+$7E     ; MAIN GETTIME; +5 after IRQ-safe CLOSE
DELAYV    = BEGIN+$96     ; DELAY1; +10 after CLOSE/GETTIME growth
DELAYSECS = BEGIN+$9E
* If MAIN CLOSE/GETTIME change size, reassemble driver and
* update these offsets (and XCAT.S / GS.LOADER SERGET3).

CHKVBL    = BEGIN+$AF

PRINT     = BEGIN+$E5
DCD3      = BEGIN+$16E
CURSORV   = BEGIN+$176

DETECT    = BEGIN+$179    ; was +$16F in v4; +$0A after IRQ-safe CLOSE/GETTIME
FIXNAME   = BEGIN+$17A    ; reserved byte (8.3 logic removed; do not delete)
YCOUNT    = BEGIN+$17B
YTOTAL    = BEGIN+$17C

XERROR    = BEGIN+$17D
PFLAG     = BEGIN+$17E
TRYPRO    = BEGIN+$17F
CRCFLAG   = BEGIN+$180
KFLAG     = BEGIN+$181
LFLAG     = BEGIN+$182
BINARY2   = BEGIN+$183
YFLAG     = BEGIN+$184
MLIERR    = BEGIN+$185

UNLOAD    = BEGIN+$1E5

          LST OFF
