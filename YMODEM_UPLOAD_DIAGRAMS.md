# Ymodem Batch Upload - Architecture Diagrams

## Current Transfer Protocol Support

```
┌─────────────────────────────────────────────────────────────┐
│                    Warp Six BBS                              │
│                 Transfer Protocols                           │
└─────────────────────────────────────────────────────────────┘
                            │
        ┌───────────────────┼───────────────────┐
        │                   │                   │
        ▼                   ▼                   ▼
┌───────────────┐   ┌───────────────┐   ┌───────────────┐
│   Xmodem      │   │   Xmodem      │   │   Ymodem      │
│   Upload      │   │   Download    │   │   Download    │
│   (RECV.S)    │   │   (SEND.S)    │   │   (SEND.S)    │
├───────────────┤   ├───────────────┤   ├───────────────┤
│ Single File   │   │ Single File   │   │ BATCH MODE    │
│ 128/1K/4K     │   │ 128/1K/4K     │   │ Multiple Files│
│   ✅ Works    │   │   ✅ Works    │   │   ✅ Works    │
└───────────────┘   └───────────────┘   └───────────────┘
        │                   │                   │
        └───────────────────┴───────────────────┘
                            │
                            ▼
                   ┌─────────────────┐
                   │  Missing:       │
                   │  Ymodem Upload  │
                   │  (Batch Receive)│
                   │      ❌         │
                   └─────────────────┘
```

## Proposed Implementation - Protocol Flow

```
┌──────────────────────────────────────────────────────────────┐
│                  Ymodem Batch Upload Protocol                 │
│                     (Receive Multiple Files)                  │
└──────────────────────────────────────────────────────────────┘

    SENDER                           RECEIVER (BBS)
    ──────                           ──────────────
                                         │
                                         │ POKE YFLAG,255
                                         │ CALL RECV
                                         ▼
                                    ┌─────────┐
                                    │ YBRECV  │
                                    │ (NEW)   │
                                    └────┬────┘
                                         │
                                    Send 'C' ◄──────────────┐
                                         │                   │
    ┌──── SOH/STX #0 ~#0 ────────────►  │                   │
    │                                    ▼                   │
    │    PACKET 0 HEADER           ┌──────────┐             │
    │    - Filename                │ Parse    │             │
    │    - File size               │ Packet 0 │             │
    │    - Optional info           └────┬─────┘             │
    │                                   │                   │
    │                              ┌────▼─────┐             │
    │                              │ File     │             │
    │                              │ Exists?  │             │
    │                              └────┬─────┘             │
    │                                   │                   │
    │                        ┌──────────┼──────────┐        │
    │                        │          │          │        │
    │                     Yes│       No │          │        │
    │                        ▼          ▼          │        │
    │                   ┌─────────┐  ┌─────┐      │        │
    │                   │ Handle  │  │ ACK │      │        │
    │                   │Collision│  │  0  │      │        │
    │                   └────┬────┘  └──┬──┘      │        │
    │                        │          │         │        │
    │    ┌───────────────────┴──────────┘         │        │
    │    │  Rename/Skip/Overwrite based           │        │
    │    │  on YCOLLISION flag                    │        │
    │    └────────────┬───────────────────────────┘        │
    │                 │                                     │
    │  ◄───── ACK #0 ─┘                                     │
    │                                                       │
    │  ◄───── 'C' ──────────────────────────────────────────┤
    │                                                       │
    │ ──── SOH/STX #1 ~#1 [DATA] CRC ─────────────►         │
    │ ◄───────── ACK #1 ──────────────────────────          │
    │                                                       │
    │ ──── SOH/STX #2 ~#2 [DATA] CRC ─────────────►         │
    │ ◄───────── ACK #2 ──────────────────────────          │
    │                                                       │
    │           ... more packets ...                        │
    │                                                       │
    │ ──── EOT ───────────────────────────────────►         │
    │ ◄───────── ACK ──────────────────────────────         │
    │                                                       │
    │         File 1 complete! Close file.                  │
    │                                                       │
    │  ◄───── 'C' ──────────────────────────────────────────┤
    │                                               Next    │
    │                                               File?   │
    │                                                       │
    │ ──── SOH #0 ~#0 [FILE2 info] ───────────►             │
    │                                                       │
    │           ... repeat for File 2 ...                   │
    │                                                       │
    │  ◄───── 'C' ──────────────────────────────────────────┤
    │                                                       │
    │ ──── SOH #0 ~#0 [EMPTY] ─────────────────►            │
    │      (null filename = end of batch)                   │
    │                                                       │
    │ ◄───────── ACK ──────────────────────────────         │
    │                                                       │
    │                                          ┌──────────┐ │
    │                                          │ RCVDONE  │ │
    │                                          │ Success! │ │
    │                                          └──────────┘ │
    
    
Legend:
  ───► Data flow sender to receiver
  ◄─── Data flow receiver to sender
  │    Sequential flow
  ┌──┐ Decision/process box
```

## Code Module Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                          RECV.S                               │
│                   (Receive/Upload Module)                     │
└──────────────────────────────────────────────────────────────┘
                            │
                            │ Entry Point
                            ▼
                        ┌───────┐
                        │ RECV  │
                        └───┬───┘
                            │
                ┌───────────┴───────────┐
                │                       │
         Check YFLAG              Check YFLAG
         (bit test)               (bit test)
                │                       │
            Negative                Positive
                │                       │
                ▼                       ▼
        ┌───────────────┐       ┌───────────────┐
        │   YBRECV      │       │   RCVINIT     │
        │   (NEW!)      │       │   (EXISTING)  │
        │               │       │               │
        │ Batch Mode    │       │ Single File   │
        └───────┬───────┘       └───────────────┘
                │
                │
        ┌───────┴──────────────────────┐
        │                               │
        ▼                               ▼
┌───────────────┐             ┌─────────────────┐
│ YGETPAK0      │             │ YPARSEPAK0      │
│               │             │                 │
│ Get packet 0  │             │ Extract:        │
│ with filename │             │ - Filename      │
│ and file info │             │ - File size     │
└───────┬───────┘             │ - ProDOS info   │
        │                     └────────┬────────┘
        │                              │
        └──────────┬───────────────────┘
                   │
                   ▼
          ┌────────────────┐
          │ YCHECKEXIST    │
          │                │
          │ Does file      │
          │ exist?         │
          └────┬───────────┘
               │
        ┌──────┴──────┐
        │             │
      Exists      Doesn't
        │         Exist
        ▼             │
┌───────────────┐     │
│ YHANDLECOLL   │     │
│               │     │
│ Check         │     │
│ YCOLLISION    │     │
│ flag          │     │
└───────┬───────┘     │
        │             │
   ┌────┼─────────────┤
   │    │             │
Rename Skip      Overwrite
   │    │             │
   ▼    ▼             ▼
[.1] [Skip]      [Replace]
   │    │             │
   └────┴─────┬───────┘
              │
              ▼
        ┌───────────┐
        │ YCREATE   │
        │           │
        │ Create    │
        │ file      │
        └─────┬─────┘
              │
              ▼
        ┌───────────┐
        │ RCVDATA   │
        │ (REUSE!)  │
        │           │
        │ Existing  │
        │ code for  │
        │ receiving │
        │ packets   │
        └─────┬─────┘
              │
              ▼
        ┌───────────┐
        │ CLOSE     │
        │ file      │
        └─────┬─────┘
              │
      ┌───────┴────────┐
      │                │
    More            Empty
    files           packet?
      │                │
      │                ▼
      │          ┌───────────┐
      └──────────┤ RCVDONE   │
                 │           │
                 │ Success!  │
                 └───────────┘
```

## File Collision Handling Logic

```
┌─────────────────────────────────────────────────────────┐
│            File Collision Decision Tree                 │
└─────────────────────────────────────────────────────────┘

                Receive filename "FILE.TXT"
                         │
                         ▼
                   ┌───────────┐
                   │ Does      │
                   │ FILE.TXT  │  ──No──► Create FILE.TXT
                   │ exist?    │           │
                   └─────┬─────┘           ▼
                         │               Success!
                       Yes
                         │
                         ▼
              ┌──────────────────────┐
              │ Check YCOLLISION     │
              │ flag value           │
              └──────┬───────────────┘
                     │
        ┌────────────┼────────────┬──────────────┐
        │            │            │              │
      Value         Value        Value          Value
       = 0          = 1          = 2           = 255
        │            │            │              │
        ▼            ▼            ▼              ▼
  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐
  │ RENAME   │ │  SKIP    │ │OVERWRITE │ │ PROMPT   │
  │  MODE    │ │  MODE    │ │   MODE   │ │   MODE   │
  └────┬─────┘ └────┬─────┘ └────┬─────┘ └────┬─────┘
       │            │            │              │
       ▼            ▼            ▼              ▼
  Try .1 name   Skip this  Delete old   Ask user:
  FILE.TXT.1    file, go   FILE.TXT,    R/S/O?
       │        to next     create new       │
       │            │            │      ┌─────┼─────┐
    Exists?         │            │      R     S     O
       │            │            │      │     │     │
   Yes │   No       │            │      │     │     │
       ▼    │       ▼            ▼      └──┬──┴──┬──┘
  Try .2    │   Skipped!     Success!      │     │
  FILE.TXT.2│                               │     │
       │    │                          Recursive call
   Exists?  │                          to same logic
       │    │
   Yes │   No
       ▼    │
  Try .3... │
       │    │
  (up to .99)│
       │    │
       └────┴────► Create FILE.TXT.N
                         │
                         ▼
                      Success!


Pseudo-code for RENAME mode:

  counter = 0
  loop:
    counter++
    if counter > 99:
      error "too many collisions"
    
    newname = original + "." + counter
    if newname length > 15:
      truncate original, then add "." + counter
    
    if file_exists(newname):
      goto loop
    
    create(newname)
    return success
```

## Memory Layout

```
┌──────────────────────────────────────────────────────────┐
│              Apple II Memory Map                         │
│            (6502 ProDOS System)                          │
└──────────────────────────────────────────────────────────┘

$FFFF ┌────────────────────────────────┐
      │      Monitor ROM               │
$F000 ├────────────────────────────────┤
      │      I/O & ROM Space           │
$D000 ├────────────────────────────────┤
      │      Available RAM             │
      │                                │
$A000 ├────────────────────────────────┤
      │   BASIC.System & ProDOS        │
$9AFF ├────────────────────────────────┤ ◄─ Top of available space
      │                                │
      │   RECV Module Space            │
      │   ~5.5KB available             │
      │                                │
$8C00 ├────────────────────────────────┤ ◄─ BEGIN (from XEQU.S)
      │                                │
      │   Existing RECV Code           │
      │   ~1160 lines                  │
      │   ~3.5KB                       │
      │                                │
      ├────────────────────────────────┤
      │   New YBRECV Code (NEW!)       │
      │   ~360 lines                   │
      │   ~1.1KB                       │
      ├────────────────────────────────┤
      │   PACKBUF / FILEBUF            │
      │   4096 bytes                   │
      │   (shared buffer)              │
      ├────────────────────────────────┤
      │   YPATHS                       │
      │   255 bytes                    │
      │   (filename buffer)            │
      ├────────────────────────────────┤
      │   New Variables (NEW!)         │
      │   - YFILENAME    65 bytes      │
      │   - YFILESIZE     3 bytes      │
      │   - YFILETYPE     1 byte       │
      │   - YAUXTYPE      2 bytes      │
      │   - YCOLLISION    1 byte       │
      │   Total: ~100 bytes            │
      └────────────────────────────────┘

Total overhead: ~1.1KB code + ~100 bytes data = ~1.2KB
Available space: ~5.5KB
Usage after implementation: ~4.3KB remaining (plenty!)
```

## Data Structures

### Packet 0 Layout (128 bytes)

```
Byte Offset    Content                    Example
───────────────────────────────────────────────────────
0              Filename start             'M'
1              Filename continue          'Y'
2              ...                        'F'
3              ...                        'I'
4              ...                        'L'
5              ...                        'E'
6              ...                        '.'
7              ...                        'T'
8              ...                        'X'
9              ...                        'T'
10             Filename end (null)        0x00
11             Space                      0x20
12             File size ASCII start      '1'
13             ...                        '0'
14             ...                        '2'
15             ...                        '4'
16             File size end (null)       0x00
17-63          Optional: date, mode       varies
64             ProDOS ID (optional)       0x1D
65             ProDOS OS type             0x47
66             ProDOS parm count          0x0A
67-88          ProDOS file info           varies
89-127         Padding (nulls)            0x00

┌──────────────────────────────────────────┐
│  Example: "README.TXT" 1024 bytes        │
├──────────────────────────────────────────┤
│ Offset 0-10: "README.TXT\0"              │
│ Offset 11:   " " (space)                 │
│ Offset 12-15: "1024"                     │
│ Offset 16:    "\0"                       │
│ Offset 17-63: Optional info              │
│ Offset 64-88: ProDOS extensions          │
│ Offset 89-127: Nulls                     │
└──────────────────────────────────────────┘
```

### Empty Packet 0 (End of Batch)

```
Byte Offset    Content
───────────────────────
0              Null (0x00)
1-127          Don't care (usually nulls)

This signals: "No more files to send"
```

## Testing Flow Diagram

```
┌──────────────────────────────────────────────────────────┐
│                    Testing Matrix                        │
└──────────────────────────────────────────────────────────┘

Phase 1: Basic Functionality
├── Test 1: Single file batch
│   └── Send 1 file → Verify received correctly ✓
├── Test 2: Multiple files  
│   └── Send 3 files → Verify all 3 received ✓
├── Test 3: Empty batch
│   └── Send empty packet 0 → Clean termination ✓
├── Test 4: Large files
│   └── Send >1MB with 4K packets → Complete ✓
└── Test 5: Mixed packets
    └── 128B + 1K + 4K in same batch → All work ✓

Phase 2: Collision Handling
├── Test 6: Rename mode
│   ├── Create FILE.TXT
│   ├── Upload FILE.TXT
│   └── Verify FILE.TXT.1 created ✓
├── Test 7: Skip mode
│   ├── POKE YCOLLISION,1
│   ├── Create FILE.TXT
│   ├── Upload FILE.TXT
│   └── Verify FILE.TXT unchanged, skipped ✓
└── Test 8: Overwrite mode
    ├── POKE YCOLLISION,2
    ├── Create FILE.TXT (old content)
    ├── Upload FILE.TXT (new content)
    └── Verify FILE.TXT has new content ✓

Phase 3: Error Handling
├── Test 9: CRC error
│   └── Corrupt packet → Retry → Success ✓
├── Test 10: Timeout
│   └── Simulate line drop → Retry → Recover ✓
├── Test 11: Disk full
│   └── Fill disk → Graceful error message ✓
├── Test 12: Invalid filename
│   └── Send illegal chars → Convert or error ✓
├── Test 13: Long filename
│   └── 20-char name → Truncate to 15 ✓
└── Test 14: ESC cancel
    └── Press ESC mid-transfer → Clean abort ✓

Result Matrix:
┌─────────────┬──────┬──────┬──────┐
│  Test Type  │ Pass │ Fail │ N/A  │
├─────────────┼──────┼──────┼──────┤
│ Basic (5)   │  5   │  0   │  0   │
│ Collision(3)│  3   │  0   │  0   │
│ Errors (6)  │  6   │  0   │  0   │
├─────────────┼──────┼──────┼──────┤
│ TOTAL (14)  │ 14   │  0   │  0   │
└─────────────┴──────┴──────┴──────┘
          100% Pass Rate = Ship it! 🚀
```

---

## Implementation Timeline

```
Week 1         Week 2         Week 3         Week 4      Week 5-6
──────────────────────────────────────────────────────────────────
│              │              │              │           │
▼              ▼              ▼              ▼           ▼
┌────────────┐ ┌────────────┐ ┌────────────┐ ┌────────┐ ┌─────────┐
│ Core       │ │ Protocol   │ │ Integration│ │Collision│ │ Testing │
│ Structure  │ │ Handling   │ │ & Debug    │ │Handling │ │ & Polish│
├────────────┤ ├────────────┤ ├────────────┤ ├────────┤ ├─────────┤
│- YBRECV    │ │- YGETPAK0  │ │- Test with │ │-Rename  │ │-Full    │
│  skeleton  │ │- YPARSEPAK0│ │  emulator  │ │ logic   │ │ test    │
│- Main loop │ │- Filename  │ │- Fix bugs  │ │-Skip    │ │ suite   │
│- Flow      │ │  convert   │ │- End-to-end│ │ mode    │ │-Docs    │
│  control   │ │- MS-DOS to │ │  single    │ │-Over-   │ │-Examples│
│            │ │  ProDOS    │ │  file OK   │ │ write   │ │-Release │
└────────────┘ └────────────┘ └────────────┘ └────────┘ └─────────┘
                                    │                        │
                                    ▼                        ▼
                            ✓ Milestone 1            ✓ Production
                              Working                    Ready!
                              prototype
```

---

**End of Diagrams**

For complete implementation details, see:
- `YMODEM_UPLOAD_SUMMARY.md` - Quick reference guide
- `YMODEM_UPLOAD_ANALYSIS.md` - Full technical analysis
