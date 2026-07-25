# Ymodem Batch Upload - Quick Summary

**Question:** How difficult would it be to add Ymodem upload support?

**Answer:** Moderately difficult (6/10) but very feasible - estimated 4-6 weeks for production-ready implementation.

---

## Current Status

✅ **Have:** Xmodem up/down, Ymodem batch download  
❌ **Missing:** Ymodem batch upload (receiver side)

---

## What Makes It Feasible

1. **Infrastructure exists** - packet handling, CRC, buffers already implemented
2. **Template available** - Ymodem download code shows the pattern
3. **Standard protocol** - well-documented, no mysteries
4. **Memory available** - ~1KB overhead is manageable

---

## Main Challenges

### 1. File Collision Handling
**Problem:** What if received file already exists?

**Solution Approaches:**
- **Rename** (recommended default): FILE.TXT → FILE.TXT.1 → FILE.TXT.2
- **Skip**: Don't transfer if exists (data loss risk)
- **Overwrite**: Replace existing file (data loss risk)
- **Prompt**: Ask user (breaks batch automation)

**Recommendation:** Flag-based with auto-rename as safe default
```basic
POKE COLLISION_FLAG, 0  : REM 0=rename (default)
POKE COLLISION_FLAG, 1  : REM 1=skip
POKE COLLISION_FLAG, 2  : REM 2=overwrite
```

### 2. Protocol Implementation
**What's needed:**
- Receive packet 0 with filename and size
- Parse filename (convert MS-DOS → ProDOS format)
- Create file with collision handling
- Receive file data (reuse existing code)
- Loop until empty packet 0 signals end
- Handle errors and cancellation

### 3. Memory Constraints
**Impact:**
- New code: ~1KB
- New variables: ~100 bytes
- Total: Fits within existing 5.5KB module space ✅

---

## Implementation Plan

### Phase 1: Core Functionality (2-3 weeks)
- Detect Ymodem batch mode (check YFLAG)
- Implement main receive loop
- Parse packet 0 for filename/size
- Handle file creation and data reception

### Phase 2: Collision Handling (1 week)
- Add YCOLLISION flag to MAIN.S
- Implement auto-rename logic
- Add skip/overwrite modes
- Test all collision scenarios

### Phase 3: Polish (1-2 weeks)
- Extensive testing (14 scenarios documented)
- Error handling refinement
- Documentation and BASIC examples
- Integration testing with various senders

---

## File Collision Details

### Auto-Rename Strategy (Recommended)

```
Scenario 1: No collision
Upload FILE.TXT → FILE.TXT created ✅

Scenario 2: File exists
Upload FILE.TXT
→ FILE.TXT exists
→ Try FILE.TXT.1 → created ✅

Scenario 3: Multiple collisions
Upload FILE.TXT
→ FILE.TXT exists
→ FILE.TXT.1 exists
→ FILE.TXT.2 exists
→ Try FILE.TXT.3 → created ✅
```

**Limits:**
- Maximum 99 attempts (.1 through .99)
- After 99, abort with error
- Handles ProDOS 15-char filename limit

### ProDOS Filename Conversion

MS-DOS/Unix → ProDOS requires:
- Lowercase → UPPERCASE
- Invalid chars (-, *, ?, etc.) → underscore or remove
- Multiple periods → keep first only
- Leading period → remove
- Too long → truncate intelligently
- First char must be letter → prepend 'X' if needed

**Examples:**
```
my-file.txt      → MY_FILE.TXT
verylongname.txt → VERYLONGNAM.TXT  (15 char max)
123file.txt      → X123FILE.TXT     (prepend letter)
```

---

## Technical Architecture

### Code Changes Required

**Minimal modification to existing files:**

#### MAIN.S (1 line added)
```assembly
YCOLLISION DFB 0  ; collision handling flag
```

#### RECV.S (entry point modified)
```assembly
RECV
 BIT YFLAG         ; check if Ymodem batch
 BMI YBRECV        ; yes, do batch receive
 ; ... existing single-file code
```

#### RECV.S (new routines, ~360 lines)
```assembly
YBRECV           ; main batch receive loop
YGETPAK0         ; receive packet 0
YPARSEPAK0       ; parse filename, size
YCHECKEXIST      ; check if file exists  
YHANDLECOLL      ; handle collision
YSENDC           ; send 'C' for CRC mode
; ... plus helpers
```

#### XYGLOBALS.S (new variables)
```assembly
YFILENAME DS 65   ; temp filename storage
YFILESIZE DS 3    ; temp file size
YFILETYPE DS 1    ; temp file type
YAUXTYPE  DS 2    ; temp aux type
```

---

## Testing Strategy

### Must-Test Scenarios

**Basic (5 tests):**
1. Single file upload
2. Multiple files (3+) upload  
3. Empty batch (immediate termination)
4. Large files (4K packets)
5. Mixed packet sizes (128B, 1K, 4K)

**Collisions (3 tests):**
6. Rename mode with existing file
7. Skip mode with existing file
8. Overwrite mode with existing file

**Errors (6 tests):**
9. CRC error handling
10. Timeout/line drop recovery
11. Disk full scenario
12. Invalid ProDOS filename
13. Long filename handling
14. Cancel mid-transfer

---

## Performance Characteristics

### Transfer Speed Comparison

**Single Xmodem (10 files @ 100KB each):**
- 10 separate sessions with handshaking
- ~4 minutes per file at 2400 baud
- **Total: ~40 minutes**

**Ymodem Batch (same 10 files):**
- One session, minimal inter-file overhead
- ~3.5 minutes per file at 2400 baud
- **Total: ~35 minutes**

**Savings: 12.5% faster for batch transfers**

### Memory Footprint
- Current RECV module: ~1160 lines
- New code: ~360 lines (31% increase)
- Memory overhead: ~1.1KB
- Available space: 5.5KB ✅ Plenty of room

---

## Risk Assessment

### Low Risk ✅
- Protocol is industry standard
- Template exists (send-side code)
- Memory is available
- No hardware dependencies

### Medium Risk ⚠️
- Testing complexity (many edge cases)
- ProDOS filename conversion subtleties
- User confusion with auto-renamed files

### Mitigation Strategies
- Comprehensive test suite (14 scenarios)
- Clear documentation of rename behavior
- Log/display renamed filenames
- Optional verbose mode

---

## Usage Example

### BASIC Code to Receive Batch

```basic
10 REM Setup Ymodem batch upload
20 POKE YFLAG, 255: REM Enable Ymodem batch mode
30 POKE YCOLLISION, 0: REM Auto-rename collisions
40 
50 REM Start transfer
60 PRINT "Ready to receive Ymodem batch upload"
70 CALL RECV
80 
90 REM Check result
100 IF XERROR = 0 THEN PRINT "Success! All files received."
110 IF XERROR = 1 THEN PRINT "Transfer cancelled or failed"
120 IF XERROR > 1 THEN PRINT "Error code: "; XERROR
130 
140 REM Display stats
150 PRINT "Files received: "; YCOUNT
```

### Collision Handling Modes

```basic
REM Mode 0: Auto-rename (safe, default)
POKE YCOLLISION, 0
REM If FILE.TXT exists, creates FILE.TXT.1

REM Mode 1: Skip existing files
POKE YCOLLISION, 1  
REM If FILE.TXT exists, skips it (no transfer)

REM Mode 2: Overwrite existing files
POKE YCOLLISION, 2
REM If FILE.TXT exists, replaces it (DANGEROUS!)

REM Mode 255: Prompt user (future)
POKE YCOLLISION, 255
REM If FILE.TXT exists, asks: (R)ename/(S)kip/(O)verwrite?
```

---

## Alternative Approaches Considered

### ❌ Ymodem-lite (Rejected)
- Accept packet 0 but only transfer one file
- **Problem:** Still need packet 0 parsing, no real simplification

### ❌ External Batch List (Rejected)  
- Pre-create list of files to expect
- **Problem:** Defeats purpose of Ymodem, requires extra step

### ⏳ Ymodem-g Streaming (Future Enhancement)
- No ACK per packet, only at end
- **Benefit:** Much faster (~2x speed)
- **Risk:** No error recovery, one bit error loses whole file
- **Decision:** Implement standard Ymodem first, add -g later

---

## Compatibility

### Sender Software (Should work with)
- ✅ ProTERM (most common Apple II terminal)
- ✅ Zmodem/Ymodem utilities (Unix/DOS)
- ✅ minicom, HyperTerminal (modern emulators)
- ✅ Any standard Ymodem batch sender

### Protocol Variants
- **Ymodem:** Standard with packet 0 ✅ (implementing this)
- **Ymodem-g:** Streaming variant ⏳ (future)
- **Ymodem-1K:** Always uses 1K packets ✅ (already supported)

### ProDOS Extensions
- Warp Six sends ProDOS file info in bytes 64-88
- Other senders won't include this
- **Strategy:** Gracefully handle both (detect and use if present)

---

## Documentation Deliverables

### For Developers
- Protocol specification (packet 0 format)
- Memory map showing new code/data locations
- Integration guide (how to modify code)
- Testing checklist with all scenarios

### For BBS Operators  
- Installation instructions (assemble/install)
- Configuration guide (recommended settings)
- Troubleshooting common issues
- Transfer logging setup

### For BASIC Programmers
- POKE reference (YFLAG, YCOLLISION)
- Error code meanings (XERROR values)
- Complete working example programs
- Collision mode comparison guide

---

## Decision Points

### Questions for Project Maintainer

1. **Is this feature desired?**
   - Would bring upload/download to parity
   - Makes batch transfers much more convenient
   - Follows industry standard (good compatibility)

2. **Collision handling preference?**
   - Auto-rename recommended as safe default
   - Other modes available via flag
   - Acceptable approach?

3. **Implementation timeline?**
   - 4-6 weeks estimated
   - Should it be scheduled now or later?
   - Any higher priority features?

4. **Testing support?**
   - What hardware/emulator is available?
   - Real modem testing or just emulator?
   - Who can help with testing?

---

## Conclusion

### Bottom Line

**Adding Ymodem batch upload is FEASIBLE and RECOMMENDED.**

**Difficulty:** 6/10 (moderate)  
**Timeline:** 4-6 weeks (production-ready)  
**Risk:** Low to medium (manageable)  
**Value:** High (completes transfer protocol suite)

### Success Factors
- Most infrastructure already exists
- Clear template from send-side code
- Standard protocol (no ambiguity)
- Incremental implementation possible
- Comprehensive test plan documented

### Go / No-Go Recommendation

**✅ GO** - This is a solid feature addition that:
- Enhances BBS usability significantly
- Follows established protocols
- Fits within technical constraints
- Has clear implementation path
- Delivers measurable value to users

---

## Next Steps

If approved to proceed:

1. **Week 1-3:** Implement Phase 1 (core batch receive)
2. **Week 4:** Implement Phase 2 (collision handling)  
3. **Week 5-6:** Phase 3 (testing and polish)
4. **Week 7:** Documentation and release prep

**First Milestone:** Working prototype with auto-rename (end of Week 3)

---

**See YMODEM_UPLOAD_ANALYSIS.md for complete technical details.**
