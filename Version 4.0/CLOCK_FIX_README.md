# Clock Clobbering Bug Fix for Warp Six BBS Version 4.0

## Overview
This fix addresses a race condition bug that causes the system clock to become corrupted when using the SEND (download) or RECV (upload) external commands on Apple //e or //c systems with Super Serial Cards.

## Bug Description
**Symptoms:**
- System clock becomes inaccurate or corrupted during file transfers
- Only occurs on Enhanced Apple //e or Apple //c with SSC
- Does NOT occur on Apple IIgs (different hardware architecture)
- Does NOT occur with LOCAL.DRIVER (no serial interrupts)

**Root Cause:**
The external command modules (SEND and RECV) call ProDOS MLI $82 (GETTIME) to read the system clock without disabling interrupts. When a serial port interrupt fires during this clock access, the interrupt handler's hardware register accesses can corrupt the clock card's state machine.

## Technical Details

### The Race Condition
1. RECV calls `JSR GETTIME` (ProDOS MLI $82)
2. ProDOS begins accessing clock card hardware  
3. SSC interrupt fires (IRQ from 6551 ACIA chip)
4. Interrupt handler reads STATREG and DATAREG
5. Simultaneous hardware access corrupts clock state

### Why Only //e and //c?
- **//e///c**: Use 6551 ACIA-based SSC with IRQ handling
  - IRQ handler in `SSC.RTNS.S` accesses hardware at `$C088+slot*16`
  - These accesses can conflict with clock card I/O
  
- **IIgs**: Uses Z8530 SCC with different architecture
  - Memory-mapped, no address space conflicts
  - Built-in clock accessed differently by ProDOS

## The Fix

### Modified File: RECV.S (line ~44)

**BEFORE:**
```assembly
* Get ready to create the file to receive

 JSR GETTIME ;get current date/time

 LDA DATE ;set parms for CREATE
```

**AFTER:**
```assembly
* Get ready to create the file to receive

 SEI ;disable interrupts to prevent
 ;clock clobbering by SSC IRQ
 JSR GETTIME ;get current date/time
 CLI ;re-enable interrupts

 LDA DATE ;set parms for CREATE
```

### Why This Works
- `SEI` (Set Interrupt Disable) prevents IRQ handler from firing
- Clock access completes without interference
- `CLI` (Clear Interrupt Disable) re-enables interrupts
- Very brief interrupt disable (~few hundred microseconds)
- Serial data is buffered, no bytes lost

## Implementation Notes

### Files Modified
1. **RECV.S** - Added SEI/CLI around GETTIME call

### Files to Recompile
After modifying the source:
1. **RECV.MASTER.S** - Assemble to create new RECV module
   ```
   BLOAD RECV.MASTER.S
   (Assemble with Merlin)
   BSAVE RECV,A$8000,L$[length]
   ```

### Other Considerations
- **SEND.S** does not directly call GETTIME, no fix needed there
- Other MLI calls (SET_EOF, GET_FILE_INFO, SET_FILE_INFO) are not timing-critical
- No changes needed for GS.DRIVER or LOCAL.DRIVER (they don't have the issue)
- SSC.DRIVER automatically benefits from this fix

## Testing Checklist

### Before Declaring Success:
- [ ] Test file upload on //e with SSC and clock card
- [ ] Test file download on //e with SSC and clock card  
- [ ] Verify clock accuracy after multiple transfers
- [ ] Test on //c with external modem and clock card
- [ ] Confirm IIgs still works (should be unaffected)
- [ ] Confirm LOCAL.DRIVER still works (should be unaffected)
- [ ] Test with various clock cards (Thunderclock, No-Slot Clock, etc.)

### Expected Results:
- Clock remains accurate during and after transfers
- No data corruption or transmission errors
- Negligible performance impact (SEI/CLI very brief)

## Historical Context
This bug has likely existed since the original implementation of the XModem external commands. It manifests as a subtle race condition that only occurs:
- On specific hardware (//e or //c with SSC)
- With a clock card installed
- During the brief moment when GETTIME is called
- If a serial interrupt happens during that moment

The probabilistic nature of the bug made it difficult to diagnose without careful code review.

## Credits
Bug analysis and fix: 2026
Original Warp Six BBS code: Jim Ferr (RIP)
Maintained by: Scott Johnson & Paul Lee

## License
Public Domain (matching the Warp Six BBS license)
