# Ymodem Batch Upload Implementation Analysis

**Date:** July 25, 2026  
**Project:** Warp Six BBS Transfer Protocols  
**Purpose:** Assess the feasibility and complexity of adding Ymodem batch upload support

## Executive Summary

Adding Ymodem batch upload support to complement the existing Ymodem batch download functionality is **moderately difficult but very feasible**. The codebase already contains most of the infrastructure needed, and the implementation would primarily involve:

1. Creating a receive-side equivalent of the existing Ymodem batch send logic
2. Implementing file collision handling (rename/skip/overwrite options)
3. Handling the Ymodem batch protocol zero-packet for receiving multiple file headers

**Estimated Complexity:** Medium (requires careful protocol handling but follows established patterns)

---

## Current Implementation Status

### What Currently Exists

#### Download (Send) Support
- **File:** `SEND.S#040000` (lines 135-509)
- Full Ymodem batch download implemented with:
  - Batch file reading (`YBATCH`, lines 147-221)
  - Filename parsing and transmission
  - ProDOS file information transfer
  - Multiple file sequencing (`YCONT`, `YCOUNT`, `YTOTAL`)
  - Proper termination with empty packet

#### Upload (Receive) Support
- **File:** `RECV.S#040000`
- Currently supports:
  - Standard Xmodem (128, 1K, 4K packets)
  - ProDOS file information transfer
  - Binary II header detection
  - MacBinary detection
  - **Single file only** - no batch mode

#### Shared Infrastructure
- **File:** `XYGLOBALS.S#040000`
- Contains:
  - CRC calculation routines
  - Packet buffer management (up to 4K packets)
  - ProDOS MLI parameter lists
  - Timeout and retry handling
  - Error checking mechanisms
  - 255-byte filename buffer (`YPATHS`)

---

## Technical Analysis

### Ymodem Batch Protocol Overview

The Ymodem batch protocol works as follows:

**Download (Sender):**
1. Receiver sends 'C' (CRC mode request)
2. Sender transmits packet 0 with filename and file size
3. Receiver ACKs packet 0, sends 'C' for file data
4. Normal Xmodem-CRC transfer of file data
5. Repeat steps 2-4 for each file
6. Sender transmits empty packet 0 (null filename) to signal end
7. Receiver ACKs final packet

**Upload (Receiver) - What We Need:**
1. Receiver sends 'C' (already implemented in `RCVINIT`)
2. Receiver gets packet 0 with filename + size
3. Receiver creates file, ACKs packet 0, sends 'C'
4. Normal Xmodem-CRC receive of file data
5. Repeat for each file until empty packet 0 received

### Key Differences from Current RECV Implementation

| Aspect | Current Single File | Ymodem Batch Needed |
|--------|-------------------|---------------------|
| Filename source | User provides via VPATH1 | Extract from packet 0 |
| File creation timing | Before transfer starts | After each packet 0 |
| File collision handling | CREATE fails if exists | Need skip/rename/overwrite |
| Transfer loop | Single file, exit at EOT | Loop until empty packet 0 |
| Packet 0 handling | Not used | Parse for filename/size |

---

## Implementation Approach

### Phase 1: Core Ymodem Batch Receive

#### 1.1 Add Ymodem Detection
**Location:** `RECV.S` after line 40 (similar to SEND.S line 131)

```assembly
* Check if we are in Ymodem batch mode
 BIT YFLAG       ;check Ymodem flag
 BMI YBRECV      ;if set, handle batch
 JMP SINGLE      ;otherwise, single file
```

#### 1.2 Implement YBRECV Entry Point
**New routine in RECV.S**

```assembly
YBRECV
 STZ YCOUNT      ;initialize file counter
 STZ YTOTAL      ;will increment as we go
 
:NEXTFILE
 ; Wait for packet 0 or EOT
 ; Parse filename from packet 0
 ; Check if empty (end of batch)
 ; Create file with collision handling
 ; Receive file data
 ; Close file
 ; Increment YCOUNT
 ; Loop to :NEXTFILE
```

#### 1.3 Parse Packet 0 for File Information
**New routine: YPARSEPAK0**

Ymodem packet 0 format (128 bytes):
- Bytes 0-N: Null-terminated filename (MS-DOS/Unix format)
- Byte after filename: Space
- Following bytes: Decimal file size
- Rest: Optional modification date, mode, serial number

```assembly
YPARSEPAK0
 ; Extract filename from PACKBUF
 ; Convert MS-DOS filename to ProDOS format
 ; Extract file size (for SET_EOF later)
 ; Extract ProDOS info if present (byte 64+)
 ; Store in temporary variables
 RTS
```

### Phase 2: File Collision Handling

This is the most user-facing aspect and requires careful design.

#### 2.1 Detection
Before calling CREATE, check if file exists:

```assembly
 JSR CHECKEXIST  ;new routine
 BEQ :CREATE     ;doesn't exist, create it
 JSR HANDLECOLL  ;exists, handle collision
```

#### 2.2 Collision Resolution Options

**Option A: Simple Flag-Based**
Add new flag to MAIN.S:
```assembly
YCOLLISION DFB 0  ; 0=rename, 1=skip, 2=overwrite
```

Set from BASIC before transfer:
```
POKE COLLISION_FLAG, 0  REM 0=rename
```

**Option B: Interactive Prompt (Better UX)**
```assembly
HANDLECOLL
 JSR PRINT
 ASC "File exists: "
 ; print filename
 ASC " (R)ename/(S)kip/(O)verwrite? "
 HEX 00
 
 JSR GETKEY      ;wait for user input
 CMP #'R'
 BEQ :RENAME
 CMP #'S' 
 BEQ :SKIP
 CMP #'O'
 BEQ :OVERWRITE
 ; ... handle each case
```

**Option C: Auto-Rename (Simplest)**
If file exists, append ".1", ".2", etc.:
```assembly
AUTORENAME
 ; Original: MYFILE.TXT
 ; Try: MYFILE.TXT.1
 ; Try: MYFILE.TXT.2
 ; etc. until unique name found
```

#### 2.3 Recommendation
Implement **Option A with default = Auto-Rename**:
- Default behavior: automatically rename on collision
- Advanced users can POKE flag for skip/overwrite
- Maintains non-interactive batch operation
- Can add Option B later as enhancement

### Phase 3: Integration Points

#### 3.1 BASIC Interface
In BBS BASIC code, set up batch receive:

```basic
10 POKE YFLAG, 255: REM Enable Ymodem batch
20 POKE COLLISION, 0: REM Auto-rename collisions
30 CALL RECV
40 IF XERROR = 0 THEN PRINT "Success!"
```

#### 3.2 Changes to RECV.S Structure

```
RECV                    (main entry, existing)
  ├─ Check YFLAG
  ├─ YBRECV             (NEW: batch receive)
  │   ├─ YGETPAK0       (NEW: get packet 0)
  │   ├─ YPARSEPAK0     (NEW: parse filename/size)
  │   ├─ YCHECKEXIST    (NEW: check if file exists)
  │   ├─ YHANDLECOLL    (NEW: rename/skip/overwrite)
  │   ├─ RCVDATA        (existing, reuse for each file)
  │   └─ Loop until empty packet 0
  └─ RCVINIT            (existing single file path)
```

---

## Code Size Estimation

Based on SEND.S Ymodem batch code (lines 135-509 = ~374 lines):

| Component | Lines | Bytes |
|-----------|-------|-------|
| YBRECV main loop | ~100 | ~300 |
| YGETPAK0 | ~60 | ~180 |
| YPARSEPAK0 | ~80 | ~240 |
| Collision handling | ~120 | ~360 |
| **Total estimate** | **~360** | **~1080** |

**Memory Impact:** ~1.1KB additional code in RECV module

The existing RECV.S is ~1160 lines. Adding ~360 lines (~31% increase) is manageable but may approach memory limits. Consider:
- Code optimization passes
- Sharing routines between SEND and RECV where possible
- Moving less-critical features to conditional assembly

---

## File Collision Handling - Detailed Design

### Strategy Comparison

| Strategy | Pros | Cons | Complexity |
|----------|------|------|------------|
| **Auto-rename** | Simple, always succeeds, non-interactive | Creates many .1, .2 files | Low |
| **Skip existing** | Fast, respects existing files | Silent data loss risk | Very Low |
| **Overwrite** | Clean, replaces old versions | Data loss risk, dangerous | Low |
| **Prompt user** | Maximum control, clear intent | Requires interaction, breaks batch | Medium |
| **Flag-based** | Flexible, scriptable | Requires setup, not discoverable | Low |

### Recommended Implementation

**Phase 1:** Flag-based with auto-rename default
```assembly
* In MAIN.S (line ~348 area)
YCOLLISION DFB 0  ; 0=rename, 1=skip, 2=overwrite, $FF=prompt
```

**Phase 2 (future):** Add prompt mode
```assembly
* In RECV.S, YHANDLECOLL routine
 LDA YCOLLISION
 CMP #$FF
 BEQ :PROMPT
 ; ... handle based on flag value
```

### Auto-Rename Algorithm

```assembly
AUTORENAME
 ; Input: Filename in VPATH1
 ; Output: Modified filename with .N suffix
 
 STZ :COUNTER    ;start at 0
 
:TRYLOOP
 INC :COUNTER
 LDA :COUNTER
 CMP #100        ;limit to 99 attempts
 BGE :ERROR      ;too many collisions
 
 JSR BUILDNAME   ;append ".N" to name
 JSR CHECKEXIST  ;does this exist?
 BNE :TRYLOOP    ;yes, try next number
 
 ; Found unique name
 RTS
 
:ERROR
 ; Handle error: too many collisions
 JMP RCVABORT

:COUNTER DFB 0
```

### ProDOS Filename Constraints

Must handle:
- Maximum 15 characters
- If original name is "VERYLONGNAME.TXT" (16 chars)
  - Need to truncate before adding ".1"
  - Result: "VERYLONGNAM.1" (13 chars)
- Must preserve extension if possible

---

## Testing Scenarios

### Basic Functionality
1. **Single file batch:** Send 1 file, verify receipt
2. **Multiple files:** Send 3 files, verify all received correctly
3. **Empty batch:** Sender sends empty packet 0 immediately
4. **Large files:** Test with 4K packets, multiple megabytes

### Collision Handling
5. **Rename mode:** Send file that exists, verify .1 created
6. **Skip mode:** Send file that exists, verify skipped
7. **Overwrite mode:** Send file that exists, verify replaced
8. **Multiple renames:** Send same file 3 times, verify .1, .2, .3

### Error Handling
9. **CRC errors:** Corrupt packet, verify retry
10. **Timeout:** Simulate line drop, verify recovery
11. **Disk full:** Fill disk, verify graceful failure
12. **Invalid filename:** Send illegal ProDOS name, verify handling

### Edge Cases
13. **Long filenames:** 15-character names with collisions
14. **Mixed packet sizes:** 128B/1K/4K in same batch
15. **ProDOS info:** Verify file type, aux type preserved
16. **Subdirectories:** Try to receive file with "/" in name

---

## Integration with Existing Code

### Minimal Changes Required

#### MAIN.S
```assembly
* Line ~348 area, add after YFLAG
YCOLLISION DFB 0  ;collision handling mode
```

#### RECV.S - Early in RECV routine
```assembly
* After line ~40
 BIT YFLAG        ;check for Ymodem batch
 BMI YBRECV       ;if set, do batch receive
 ; ... existing single-file code continues
```

#### XYGLOBALS.S
```assembly
* Add new variables after line ~385
YFILENAME DS 65   ;temp storage for received filename
YFILESIZE DS 3    ;temp storage for file size
YFILETYPE DS 1    ;temp storage for file type
YAUXTYPE DS 2     ;temp storage for aux type
```

### Shared Code Opportunities

Several routines could be shared between SEND.S and RECV.S:

1. **Filename conversion** (MS-DOS ↔ ProDOS)
   - SEND.S has DNSHIFT (line 369-374) for lowercase
   - RECV needs uppercase and path separator handling
   - Could create shared CONVFNAME routine

2. **ProDOS info packing/unpacking**
   - SEND has YPRO (lines 1217-1273)
   - RECV needs YUNPRO to reverse this
   - Similar structure, could template

3. **Packet 0 handling**
   - SEND builds packet 0 (lines 309-457)
   - RECV needs to parse same structure
   - Could document format and create shared header file

---

## Risk Assessment

### Technical Risks

| Risk | Severity | Mitigation |
|------|----------|------------|
| Memory overflow | Medium | Test thoroughly, optimize code |
| Protocol incompatibility | Low | Follow standard Ymodem spec |
| File corruption | High | Extensive testing, verify CRC |
| Naming conflicts | Low | Implement robust collision handling |

### User Experience Risks

| Risk | Impact | Mitigation |
|------|--------|------------|
| Unexpected renames | Low | Clear documentation, log renames |
| Silent skip | Medium | Option to log/report skipped files |
| Disk full mid-batch | High | Check disk space before each file |
| Long transfer times | Low | Show progress, allow ESC abort |

---

## Performance Considerations

### Transfer Speed
- Ymodem batch eliminates handshaking between files
- Faster than multiple single-file Xmodem transfers
- With 4K packets, expect ~480 bytes/sec at 2400 baud
- Batch of 10 files @ 100KB each ≈ 35 minutes (vs. 40 minutes for individual)

### Memory Usage
- Packet buffer: 4KB (already allocated)
- Filename buffer: 255 bytes (already exists as YPATHS)
- New variables: ~100 bytes
- New code: ~1KB
- **Total overhead: ~1.1KB**

### CPU Impact
- Collision checking adds I/O per file (GET_FILE_INFO)
- Negligible compared to transfer time
- Auto-rename loop could slow if many collisions (rare)

---

## Recommendations

### Implementation Priority

**Priority 1: Core Ymodem Batch Receive**
- Implement YBRECV main loop
- Packet 0 parsing
- Filename extraction and conversion
- Multi-file loop until empty packet

**Priority 2: Basic Collision Handling**
- Auto-rename as default
- Simple flag for skip/overwrite

**Priority 3: Enhanced Features**
- Interactive prompt mode
- Collision logging
- Progress display improvements

**Priority 4: Polish**
- Extensive testing
- Documentation
- Example BASIC code

### Development Phases

**Phase 1 (Core):** 
- Estimated effort: 1-2 weeks development, 1 week testing
- Delivers basic Ymodem batch upload with auto-rename

**Phase 2 (Enhanced):**
- Estimated effort: 3-5 days development, 2-3 days testing
- Adds flag-based collision modes

**Phase 3 (Polish):**
- Estimated effort: 1 week testing, documentation
- Production-ready release

---

## Alternative Approaches

### Option A: Hybrid Mode
Implement "Ymodem-lite": accept batch header but treat as single file
- Simpler implementation
- Still requires packet 0 parsing
- No real advantage over full batch

### Option B: External Batch List
Create files from pre-made list instead of packet 0
- Avoids protocol complexity
- Requires separate file prep step
- Loses main advantage of Ymodem batch

### Option C: Ymodem-g (Streaming)
Add Ymodem-g variant for faster transfers
- No ACK per packet, only at end
- Much faster, but zero error recovery
- Risky over noisy phone lines
- Better as future enhancement

**Recommendation: Proceed with standard Ymodem batch (full implementation)**

---

## Compatibility Considerations

### Sender Compatibility
The receiver should work with any standard Ymodem batch sender:
- **ProTERM:** Most common Apple II terminal
- **Zmodem/Ymodem programs:** Unix/DOS systems
- **Modern terminal emulators:** minicom, HyperTerminal, etc.

### Protocol Variants
Be aware of slight variations:
- **Ymodem:** Standard with packet 0 (what we'll implement)
- **Ymodem-g:** Streaming variant (future consideration)
- **Ymodem-1K:** Always uses 1K packets (we support this)

### ProDOS-Specific Extensions
The SEND.S code includes ProDOS info in bytes 64-88 of packet 0:
- This is a Warp Six extension
- Other senders won't include this
- RECV should gracefully handle both cases

---

## Sample Code Skeleton

```assembly
* YBRECV - Ymodem Batch Receive Entry Point
* Called when YFLAG is set ($FF)

YBRECV
 STZ YCOUNT      ;initialize file counter
 STZ YTOTAL      ;will increment as we receive

 JSR YSENDC      ;send initial 'C' for CRC mode

:NEXTFILE
 JSR YGETPAK0    ;get packet 0 header
 BCS :ERROR      ;timeout or error
 
 JSR YCHKEMPTY   ;is this empty (end of batch)?
 BEQ :DONE       ;yes, we're done
 
 JSR YPARSEPAK0  ;extract filename, size, etc.
 BCS :ERROR      ;parse error
 
 JSR YCHKEXIST   ;does file exist?
 BNE :COLLISION  ;yes, handle collision
 
:CREATE
 JSR YCREATE     ;create the file
 BCS :ERROR      ;creation error
 
:RECEIVE
 JSR YACKPAK0    ;ACK packet 0
 JSR YSENDC      ;send 'C' to request data
 JSR RCVDATA     ;receive file data (existing routine)
 BCS :ERROR      ;transfer error
 
 JSR CLOSE       ;close file
 INC YCOUNT      ;increment file counter
 INC YTOTAL      ;increment total
 
 JMP :NEXTFILE   ;loop for next file

:COLLISION
 JSR YHANDLECOLL ;handle collision based on YCOLLISION flag
 BCC :CREATE     ;if resolved, create file
 BCS :NEXTFILE   ;if skipped, get next file

:ERROR
 JSR CANCEL      ;send cancel
 JMP RCVABORT    ;abort receive

:DONE
 JSR YACKPAK0    ;ACK final empty packet
 JMP RCVDONE     ;successful completion
```

---

## Documentation Needs

### For Developers
1. **Protocol specification:** Document Ymodem packet 0 format
2. **Memory map:** Show where new code/data resides
3. **Integration guide:** How to modify existing code
4. **Testing checklist:** Verification procedures

### For Users (BASIC Programmers)
1. **Setup instructions:** POKEs needed to enable batch mode
2. **Collision handling:** How to set YCOLLISION flag
3. **Error codes:** What XERROR values mean
4. **Example program:** Complete working batch upload script

### For BBS Operators
1. **Installation:** How to assemble and install new RECV module
2. **Configuration:** Recommended settings
3. **Troubleshooting:** Common issues and solutions
4. **Logging:** How to track batch transfers

---

## Conclusion

**Adding Ymodem batch upload is moderately difficult but highly feasible.**

### Difficulty Rating: 6/10

**Complexity Factors:**
- ⬆️ Harder: Protocol state machine complexity, collision handling
- ⬇️ Easier: Extensive existing infrastructure, well-documented protocol

### Success Factors
✅ Most infrastructure already exists  
✅ Send-side implementation provides template  
✅ Protocol is well-documented standard  
✅ No hardware dependencies  
✅ Incremental implementation possible  

### Risk Factors  
⚠️ Memory constraints (6502 environment)  
⚠️ Extensive testing required  
⚠️ Collision handling UX needs careful design  

### Recommendation
**Proceed with implementation in phases:**
1. Core batch receive (2-3 weeks)
2. Basic collision handling (1 week)  
3. Testing and polish (1-2 weeks)

**Total estimated timeline: 4-6 weeks for production-ready implementation**

The feature would significantly enhance the BBS's transfer capabilities and bring upload functionality to parity with the existing download support.

---

## Appendix A: Ymodem Packet 0 Format

```
Byte   | Content                           | Notes
-------+-----------------------------------+---------------------------
0-127  | Header packet payload             | 128 bytes total
       |                                   |
0      | Filename (null-terminated)        | MS-DOS format: "FILE.TXT"
       | Maximum ~100 chars                | Usually much shorter
       |                                   |
N+1    | Space or null                     | After filename
       |                                   |
N+2    | File size in decimal ASCII        | Example: "102400"
       | Null or space terminated          |
       |                                   |
N+3    | Modification date (optional)      | Octal ASCII
       |                                   |
N+4    | File mode (optional)              | Octal ASCII
       |                                   |
64-88  | ProDOS info (Warp6 extension)     | See SEND.S line 1233-1273
       |                                   |
Rest   | Padding (nulls)                   | Fill to 128 bytes
```

**Empty packet 0 (end of batch):**
- Byte 0 = null (0x00)
- Rest = nulls or undefined

---

## Appendix B: ProDOS Naming Constraints

When converting MS-DOS/Unix filenames to ProDOS:

1. **Length:** Maximum 15 characters
2. **Characters:** A-Z, 0-9, and period only
3. **First character:** Must be letter
4. **Periods:** Only one allowed, not at start/end
5. **Case:** ProDOS is case-insensitive but preserves case

**Conversion rules needed:**
- Lowercase → uppercase
- Invalid chars → underscore or omit
- Multiple periods → keep first or convert to underscore  
- Too long → truncate intelligently (preserve extension)

**Examples:**
```
MS-DOS/Unix        ProDOS Result      Notes
------------------------------------------------
myfile.txt      → MYFILE.TXT        Simple case convert
my-file.txt     → MY_FILE.TXT       Dash → underscore
my.file.txt     → MY.FILE.TXT       Keep first dot
verylongname... → VERYLONGNAM...    Truncate to 15
123file.txt     → X123FILE.TXT      Prepend letter
.hidden         → HIDDEN            Remove leading dot
```

---

## Appendix C: Memory Map

```
Address   | Usage                              | Size
----------+------------------------------------+------
$8C00     | RECV module begins                 | 
          | (XEQU.S: BEGIN = $8C00)            |
          |                                    |
Variable  | PACKBUF / FILEBUF                  | 4096 bytes
          | Packet buffer (shared)             |
          |                                    |
Variable  | YPATHS                             | 255 bytes
          | Filename buffer                    |
          |                                    |
New       | YFILENAME                          | 65 bytes
          | Temporary filename storage         |
          |                                    |
New       | YFILESIZE, YFILETYPE, YAUXTYPE     | 6 bytes
          | Temporary file info                |
          |                                    |
$99FF     | End of module space                |
          | (Total: ~5.5KB available)          |
```

New code adds ~1KB, well within available space.

---

**End of Analysis**
