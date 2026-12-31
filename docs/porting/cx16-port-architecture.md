# Apollo CX16: unified port architecture

Status: agreed implementation direction. This document supersedes any interpretation of the discovery notes that suggests building unrelated replacement pieces and integrating them at the end.

## Objective

Port Apollo64 V1.1 as one coherent BBS system for the Commander X16. Preserve Apollo's application behavior, command flow, data formats and Punter protocol wherever practical. Replace C64-specific machine and operating-system assumptions behind one deliberate CX16 platform/compatibility boundary.

This is a port of Apollo, not a rewrite of its product behavior and not a collection of standalone demos.

## The integration rule

Design the complete target system before migrating individual call sites:

1. Establish one authoritative CX16 memory map and module/link layout.
2. Define one Apollo compatibility ABI for BASIC-visible state and operations.
3. Define platform services for display, keyboard/input, clock/timers, storage, serial and file transfer.
4. Map every original BASIC PEEK/POKE, SYS call, custom @ command and assembly hardware dependency to that ABI or a platform service.
5. Migrate the original application and assembly against those definitions as a coordinated change.

The code may be compiled and tested at checkpoints, but those checkpoints validate the same integrated design. They are not disposable mini-projects that will later need to be joined.

## What is preserved

- Apollo's BBS workflows, prompts, menus, registration and SysOp behavior.
- User, message-base and file-area semantics and existing data formats unless the X16 storage environment requires a documented adaptation.
- The Punter packet format, checksums, sequencing, retry behavior and handshake semantics.
- The BASIC-facing concepts represented by Apollo's original SYS jump table, shared variables and custom @ commands.

## What is replaced

- C64 zero-page/KERNAL variables and undocumented BASIC/KERNAL entry points.
- VIC-II, SID and CIA register access.
- C64 keyboard-buffer and screen-memory assumptions.
- C64 KERNAL disk-channel and RS-232 implementation details.
- The original C64 overlay/loading mechanism where it depends on fixed C64 memory placement.

No C64 hardware address is carried forward merely because the same numeric address happens to be writable on the X16.

## Memory-map policy

The source-derived inventory and proposed address allocation are maintained in [cx16-memory-map.md](cx16-memory-map.md). That document is the working address authority for this port; update it before changing any shared address or bank assignment.


The Commander X16 has fixed RAM at $0000-$9EFF, I/O at $9F00-$9FFF, an 8 KB banked-RAM window at $A000-$BFFF, and a 16 KB banked ROM/cartridge window at $C000-$FFFF. RAM bank selection is controlled through zero-page location $00; ROM bank selection through $01. Bank 0 contains system-reserved RAM in its $A000-$BEFF region; user banked RAM begins with bank 1.

Consequences for Apollo:

- Never allocate Apollo state or code in $9F00-$9FFF; that is I/O.
- Never assume $A000-$BFFF is a single permanent physical RAM region. It is a bank window and every use must have an explicit bank ownership rule.
- Never treat $C000-$FFFF as ordinary fixed RAM; it is the banked ROM/cartridge window.
- Preserve the X16 KERNAL/BASIC zero-page and workspace contracts. Do not repurpose zero-page locations casually.
- Keep the 6502 hardware stack and interrupt ownership under platform control.
- Allocate all Apollo-owned fixed RAM, banked code/data, packet buffers, screen-related state and BASIC program space in one documented map.
- The final addresses must be chosen only after the full source and runtime allocation audit. Earlier example addresses in discussion are illustrative and are not allocations.

The map will be expressed once in shared assembler definitions and a matching BASIC-side constants/contract file. All modules include or consume those definitions. No duplicate numeric address tables.

## Compatibility ABI

The CX16 port will provide a single named Apollo API covering:

- The original SYS jump-table operations (directory/list, field/file operations, terminal/chat, message operations, overlay/load helpers and date normalization).
- Apollo shared state currently exposed through PEEK/POKE.
- The custom @ command family currently implemented through the C64 BASIC error-vector hook.
- Explicit return/status conventions and parameter blocks for every operation.

The implementation may use a new CX16 jump-table address and a different internal calling convention. BASIC call sites will be converted to the new named contract. We will not preserve arbitrary C64 addresses or emulate the C64 BASIC error-vector trick just for superficial source similarity.

Any operation that needs a string or larger parameter set will use a documented parameter block or buffer, not undocumented register side effects.

## Platform services

The application and compatibility layer will call a consistent set of platform services:

- Display and terminal output, including PETSCII/character translation.
- Keyboard and remote input, with one common input contract.
- Clock/date and elapsed-time services.
- Storage and file operations.
- Serial byte transport and carrier/modem status.
- Punter timeout and packet-buffer services.

The UART driver already started in `cx16/serial_uart.asm` is one backend service, not the BBS architecture. Its address, register behavior and baud assumptions remain subject to the selected card/emulator configuration and verification.

## Whole-system migration workflow

### A. Freeze the source contract

Complete a single cross-reference of:
- Every numeric PEEK/POKE in all BASIC files.
- Every SYS call and its argument/return behavior.
- Every custom @ command and all its call sites.
- Every assembly entry point, shared symbol and fixed buffer.
- Every C64 hardware, BASIC ROM and KERNAL dependency.
- Every file/channel operation and every Punter transport/timer dependency.

Classify each item as Apollo-owned state, application behavior, or C64 platform dependency. Resolve ambiguous cases from the source and tests before assigning target addresses.

### B. Design the complete target layout

Produce the definitive fixed-RAM map, banked-RAM allocation plan, BASIC program placement, module load/link arrangement, buffer ownership and jump-table contract. Include explicit rules for switching RAM banks and for code/data that must remain visible during interrupts or callbacks.

### C. Implement the integrated platform and compatibility layer

Implement the complete set of named interfaces against the target layout. Stubs are permitted only where they let the integrated application build while a service is being completed; they must be clearly marked and must not silently pretend to provide functionality.

### D. Migrate Apollo against that contract

Update the original BASIC and assembly sources as one coordinated port. Preserve behavior and data compatibility. Replace direct hardware access with the named API. Rework the original overlay and loading assumptions to fit the X16 memory model.

### E. Validate the system as a whole

Keep the original C64 build and tests as the behavioral reference. Add CX16 build checks and runtime tests for startup, local login, terminal I/O, menus, user records, message bases, SysOp functions, file operations and Punter transfers. Test on the X16 emulator and, where possible, real hardware.

## Completion criteria

The port is not considered integrated merely because individual drivers assemble. The target must boot into Apollo, accept local and remote callers, execute the core BBS workflows, persist data, and complete compatible file transfers. Any intentionally deferred feature must be listed explicitly.

## Reference

- [Commander X16 official memory-map reference](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2008%20-%20Memory%20Map.md)
- Existing source inventory and recovered behavior: `docs/porting/cx16-interface-contract.md`
