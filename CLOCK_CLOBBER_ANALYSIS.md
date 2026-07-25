# Clock Clobbering Bug Analysis - Download/Upload External Commands

## Problem Description
When using the download (SEND) or upload (RECV) external commands on an enhanced Apple //e or //c, the system clock gets clobbered. This bug does NOT occur on the Apple IIgs when using its native drivers.

## Root Cause Analysis

After thorough code review, I have identified **the likely cause** of the clock clobbering issue:

### The Core Issue: Missing SEI/CLI in External Commands

The SEND and RECV external commands (found in `SEND.S` and `RECV.S`) make calls to:
- **`GETTIME`** (ProDOS MLI call $82) to read the system clock
- Various other ProDOS MLI calls during file operations

**The critical problem**: These external modules do NOT properly manage interrupt state during critical operations.

### Specific Code Locations

#### 1. RECV.S - Line 44
```assembly
JSR GETTIME ;get current date/time
```
This call happens WITHOUT any SEI/CLI protection, while the SSC driver's interrupt handler may be actively running.

#### 2. SEND.S - No direct GETTIME call
SEND doesn't directly call GETTIME, but relies on the main driver's time keeping.

### Why This Only Affects //e and //c (Not IIgs)

**Enhanced //e and //c**: Use the Super Serial Card (SSC) with the 6551 ACIA chip
- The SSC driver (`SSC.RTNS.S`) uses IRQ-based interrupt handling
- The IRQ handler (`IRQIN` at line 508) reads from the serial port hardware registers
- **Critical**: The 6551 ACIA shares some address space characteristics with certain clock cards

**Apple IIgs**: Uses the built-in Z8530 SCC chip  
- Different hardware architecture
- Different interrupt mechanism
- Does NOT share address space conflicts with clock hardware

### The Address Space Conflict

Many Apple II clock cards (like the Thunderclock, No-Slot Clock, etc.) use specific I/O addresses. When the SSC driver's interrupt handler fires during a ProDOS clock access:

1. The RECV module calls `GETTIME` (MLI $82)
2. ProDOS attempts to access the clock card hardware
3. **Simultaneously**, the SSC IRQ handler (`IRQIN`) may fire
4. The IRQ handler accesses the 6551 ACIA registers at `$C088 + slot*16`
5. These concurrent hardware accesses can corrupt the clock card's state machine

### Supporting Evidence

#### In SSC.RTNS.S (lines 508-546):
```assembly
IRQIN PHA ;save registers
     PHX
     PHY

     LDY SLOT16 ;get status
     LDA STATREG,Y    ; <- Hardware access during IRQ
     
     TAX ;save 6551 status
     AND #%01000000 ;save DCD state
     STA DCDSTATE ;non-zero means offline
     ...
     LDA DATAREG,Y    ; <- More hardware access
```

The IRQ can fire at ANY time, including during ProDOS MLI calls that access clock hardware.

#### In RECV.S (lines 42-44):
```assembly
* Get ready to create the file to receive

JSR GETTIME ;get current date/time
```

No interrupt protection around this call.

### Why GS.RTNS.S Doesn't Have This Problem

The IIgs driver uses a different architecture:
- Master interrupt handler at line 35 (`IRQMAST`)
- Quick exit mechanism that doesn't interfere with system operations
- Z8530 SCC hardware is memory-mapped differently and doesn't conflict with clock cards
- The IIgs has its own built-in clock that ProDOS 8 accesses differently

## The Fix

The external commands (SEND and RECV) need to disable interrupts around clock access:

### In RECV.S (around line 44):

**Before:**
```assembly
JSR GETTIME ;get current date/time
```

**After:**
```assembly
SEI              ;disable interrupts
JSR GETTIME      ;get current date/time
CLI              ;re-enable interrupts
```

### Additional Considerations

The fix should also be applied to any other critical sections where the external commands might be vulnerable to similar timing issues. However, excessive use of SEI/CLI will impact serial performance, so it should only be used around:

1. Clock access (GETTIME calls)
2. Critical ProDOS MLI calls that might access shared hardware

### Why This Bug is Subtle

1. **Timing dependent**: Only occurs when an IRQ fires during clock access
2. **Hardware dependent**: Only affects systems with:
   - Super Serial Card (//e, //c)
   - External clock card that shares I/O space characteristics
3. **Works on IIgs**: Different hardware architecture masks the issue
4. **Works on LOCAL.DRIVER**: No serial interrupts, so no conflict

## Testing Recommendations

After applying the fix:
1. Test on enhanced //e with SSC and clock card during file transfers
2. Verify that clock remains accurate during multiple send/receive operations
3. Test on //c with external modem
4. Ensure IIgs still works correctly (should be unaffected)
5. Test LOCAL.DRIVER (should be unaffected)

## Files Requiring Modification

1. **RECV.S** - Add SEI/CLI around GETTIME call (line 44)
2. **SEND.S** - Review for any timing-critical operations (no direct GETTIME, but may need protection for other MLI calls)
3. **RECV.MASTER.S** - Recompile after fixing RECV.S
4. **SEND.MASTER.S** - Recompile after fixing SEND.S

## Conclusion

The clock clobbering bug is caused by a race condition between the SSC serial port interrupt handler and ProDOS clock card access. The external commands SEND and RECV do not properly protect critical sections with SEI/CLI, allowing serial interrupts to fire during clock hardware access, corrupting the clock card's state.

The fix is straightforward: wrap GETTIME calls (and potentially other timing-critical MLI calls) in SEI/CLI pairs within the external command modules.
