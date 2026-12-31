# Apollo64 to Commander X16 memory map

Status: source-derived inventory plus implemented fixed-RAM gateway, shared state, UART slot, and bank 3 data service; interface and Punter conversion remain outstanding.

This is the working allocation contract for the port. Hardware-owned X16 ranges are authoritative. Apollo destination ranges are proposed reservations and must be reflected in one shared set of assembler definitions and BASIC-side constants.

## 1. Design decision

Do not carry the recovered C64 low-memory layout into the X16. The X16 ROM sets KERNAL MEMBOT to $0800 and initializes BASIC's TXTTAB from that value, so the normal BASIC program start is $0801. The port leaves this untouched; it does not relocate BASIC to $0F01.

Move Apollo state out of C64 KERNAL/BASIC workspace. Keep the fixed-RAM gateway and state block below $0800, place the UART driver in the remaining fixed-RAM slot, and move Apollo's former low-memory index and buffers into a dedicated user RAM bank. The original buffer offsets are preserved as a logical layout within that bank, not as fixed CPU addresses.

## 2. Commander X16 hardware map

| X16 address | X16 ownership | Apollo policy |
| --- | --- | --- |
| $0000-$0001 | RAM-bank and ROM-bank selectors | Reserved |
| $0002-$0021 | KERNAL API registers r0-r15 | Reserved while calling KERNAL APIs |
| $0022-$007F | User zero page | Small, explicitly allocated Apollo temporaries only |
| $0080-$00FF | KERNAL/DOS/BASIC/math workspace | Do not reuse C64 zero-page aliases |
| $0100-$01FF | CPU stack | Reserved |
| $0200-$03FF | KERNAL and BASIC variables/vectors | Reserved; Apollo state moves elsewhere |
| $0400-$04FF | 256 bytes fixed RAM | Apollo bank-call gateway |
| $0500-$05FF | 256 bytes fixed RAM | Apollo shared state and bank-call bookkeeping |
| $0600-$067F | 128 bytes fixed RAM | UART1 polling driver |
| $0680-$07FF | 384 bytes fixed RAM | Reserved fixed staging/scratch area |
| $0800-$9EFF | Fixed RAM used by BASIC program/variables | Leave to X16 BASIC; normal program start is $0801 |
| $9F00-$9F0F | VIA 1 | Platform service only |
| $9F10-$9F1F | VIA 2 | Platform service only |
| $9F20-$9F3F | VERA registers | Display service only |
| $9F40-$9F41 | YM2151 audio | Optional audio service |
| $9F42-$9F5F | Unavailable/reserved | Do not allocate |
| $9F60-$9FDF | Expansion-card MMIO ranges | Not RAM |
| $9FE0-$9FFF | Expansion IO7 range; user's emulator maps UART1 at $9FE0 | Serial driver owns configured UART registers only |
| $A000-$BFFF | 8 KB window into selected RAM bank | Proposed Apollo banked code/data window |
| $C000-$FFFF | Banked system ROM/cartridge ROM/RAM window | Not a fixed-RAM destination; use documented KERNAL APIs |

The current X16 BASIC ROM's zero-page declarations leave $22-$2A unused between temporary descriptors and TXTTAB; Apollo reserves $22-$23 as a transient indirect pointer for the bank 3 byte service. The X16 bank selector at zero-page $00 selects the visible 8 KB RAM bank at $A000-$BFFF; $01 selects the ROM/cartridge bank at $C000-$FFFF. RAM bank 0 is system-reserved; user banks begin at bank 1. The I/O range is not RAM. See the [official X16 memory-map reference](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2008%20-%20Memory%20Map.md).

## 3. Proposed Apollo CX16 allocation

### Fixed RAM

| Proposed range | Purpose | Notes |
| --- | --- | --- |
| $0400-$04FF | Resident Apollo jump table and bank-call gateway | 256 bytes. Must remain visible while switching RAM banks. SYS stubs and common bank-call/return logic live here. |
| $0500-$05FF | Apollo shared state block | 256 bytes. Replaces scattered C64 state at $033C-$0362, Punter result at $0200 and other Apollo-owned bytes currently in OS workspace. |
| $0600-$067F | Resident UART1 driver | 128-byte fixed-RAM slot; assembly range assertion enforces the limit. |
| $0680-$07FF | Fixed staging/scratch | 384 bytes available for bounded platform copies and transient data. |
| $0801-$9EFF | Main BASIC program, variables and strings | Leave the X16 BASIC memory-bottom setting at its normal $0800 value. Measure tokenized size and free-space margin at the real $0801 start. |

The resident gateway is implemented in cx16/bank_gateway.asm. A contains the target bank; the selected bank must expose its module entry at $A000. The gateway rejects bank zero, supports eight nested calls using fixed-state bookkeeping, restores the previous bank, and preserves A/X/Y and processor flags. IRQ handlers must remain fixed-RAM resident and must not call the gateway. Bank 3 now has byte read/write and page-copy services for addresses $A100-$A7FF. Fixed BASIC stubs are at $0480 (read), $0490 (write), $04B0 (bank to staging), and $04C0 (staging to bank). The data pointer is at $0541-$0542, value/result at $0543, and transfer length at $0545 (zero means 256 bytes). Page copies use the fixed staging page at $0680 and require a page-aligned data pointer.

### Banked RAM

| RAM bank | Window address | Proposed contents | Reason |
| --- | --- | --- | --- |
| 1 | $A000-$BFFF | Apollo interface/application machine code | The recovered interface occupies the C64 $B000-$CFFF region and is constrained to less than 8 KB. Relocate/reassemble into this 8 KB window after replacing C64 BASIC/KERNAL dependencies. |
| 2 | $A000-$BFFF | Punter protocol code, workspace and two packet pages | Punter starts at $A000, uses workspace at $AA00 and packet pages at $AB00/$AC00. This layout spans about 3.3 KB and fits one 8 KB bank, subject to final assembled-size verification. |
| 3 | $A000-$A7FF | Apollo data service and former low-memory buffers | Entry/API at $A000-$A0FF; message index at $A100-$A4FF; receive buffer at $A500-$A5FF; transmit at $A600-$A6FF; utility at $A700-$A7FF. |
| 4+ | $A000-$BFFF | Future overlays, additional data, file cache and working buffers | Reserve after measuring actual memory needs. |
| 0 | $A000-$BFFF | X16 KERNAL/DOS reserved | Never use for Apollo. |

The C64 BASIC ROM keyword table at $A09E is referenced by the interface's directory-listing token expansion. It is a C64 BASIC ROM dependency, not Apollo writable RAM. Replace it with a CX16/PETSCII token-expansion table or translation service.

## 4. Original Apollo memory inventory

### Apollo-owned state and results

The original interface labels the shared block at $033C-$0362. Preserve meanings, not C64 addresses.

| C64 address | Symbol / observed use | CX16 destination |
| --- | --- | --- |
| $033C | terminal_mode | Shared state block |
| $033D | add_lf | Shared state block |
| $033E | remote_only | Shared state block |
| $033F | day | Shared state block |
| $0340 | month | Shared state block |
| $0341 | online | Shared state block |
| $0342 | input_key | Shared state block |
| $0343 | minutes_left | Shared state block |
| $0344-$0345 | message_id (16-bit) | Shared state block |
| $0346-$0347 | first_new (16-bit) | Shared state block |
| $0348-$0349 | drive and related drive value | Shared state block |
| $034A | carrier | Shared state block, populated by serial/modem service |
| $034D | wrap_position | Shared state block |
| $034E | abort_flag | Shared state block |
| $034F | rainbow_mode | Shared state block |
| $0351 | idle_carrier | Shared state block |
| $0352-$0355 | daily_stats / caller and post counters | Shared state block |
| $0357 | Feedback counter | Shared state block |
| $0359 | page_size | Shared state block |
| $035A | page_lines | Shared state block |
| $035B | auto_caps | Shared state block |
| $035C | previous_char | Shared state block |
| $035D | fast_mode | Shared state block |
| $035E | year, years since 1900 | Shared state block |
| $035F | clock_state | Shared state block |
| $0360-$0362 | Parsed month/day/year results | Shared state block |

Other Apollo-owned values currently placed in C64 OS workspace:

| C64 address | Use | CX16 treatment |
| --- | --- | --- |
| $0200 | Punter transfer result, read by BASIC as PEEK(512) | Named result byte in shared state |
| $03FC | Interface result; also used for Punter file type | Separate result and file-type fields in shared state |
| $03FD | Interface option | Shared state or call parameter |
| $02BC | Status/name buffer | Documented status buffer, not KERNAL workspace |
| $02C6 | Status baud field | Serial configuration state |
| $0380-$039F | Cursor sprite data | VERA VRAM sprite/tile storage |
| $07F8-$07F9 | Status width and sprite pointer table | Display state and VERA sprite attributes |

### Existing Apollo buffers and code

| C64 address/range | Source | Use | CX16 treatment |
| --- | --- | --- | --- |
| $0400-$07E7 | interface.asm | C64 screen character memory | Replace with VERA text/graphics output; no shadow screen unless the display driver needs one. |
| $0800-$0BFF | interface.asm | Message index; next_message=$0801; BASIC scans entries around $0800-$0811 and indexes the table | Relocate to bank 3 at $A100-$A4FF; convert BASIC direct PEEK/POKE to the data service. |
| $0C00-$0CFF | Recovered loader/interface | Receive/base buffer; base_buffer=$0C28 | Relocate to bank 3 at $A500-$A5FF; base buffer offset remains $28. |
| $0D00-$0DFF | Recovered loader | Transmit buffer | Relocate to bank 3 at $A600-$A6FF. |
| $0E00-$0EFF | interface.asm | utl_buffer=$0E00 | Relocate to bank 3 at $A700-$A7FF. |
| $0F01 onward | BASIC loader | C64 BASIC program start after loader relocation | Do not use as X16 BASIC start; X16 remains at $0801. |
| $A000 onward | +PRT 1 / punter.asm | Punter code | Relocate into dedicated user RAM bank, starting at bank-window $A000. |
| $AA00-$AA1E | punter.asm | Protocol workspace: rolling window, counters, checksums and flags | Keep offsets in Punter's dedicated bank or consolidate into named workspace. |
| $AB00-$ACFF | punter.asm | Two alternating 256-byte packet pages | Keep in Punter's dedicated bank. |
| $B000-$CFFF | INTERFACE / interface.asm | Main interface machine code and jump table at $C000 | Relocate/reassemble into interface bank 1 at $A000-$BFFF; expose fixed-RAM gateway entries. |
| $A09E | C64 BASIC ROM | BASIC keyword/token table used by directory listing | Replace with CX16/PETSCII translation table; not writable Apollo state. |

### C64 zero page, KERNAL workspace and vectors

These are not safe CX16 destinations merely because the same numeric addresses exist.

| C64 address(es) | Original use | CX16 treatment |
| --- | --- | --- |
| $0001 | 6510 processor port; banks BASIC ROM out/in | Remove; use X16 RAM/ROM bank APIs and fixed gateway. |
| $0002-$0003 | BASIC line limits | CX16 BASIC-owned. |
| $0022, $002B-$0031, $0049-$004D, $005F-$0061, $007A | C64 BASIC pointers, FAC and string/evaluation workspace | Replace C64 BASIC ROM internals with supported CX16 BASIC/KERNAL interfaces. |
| $0090, $009A, $009E, $00A0, $00A6-$00A7, $00B2, $00B6 | C64 KERNAL status, device, clock, tape and RS-232 state | Replace with platform service calls and Apollo-owned state. |
| $00C5-$00C7, $00D1, $00D3-$00D8 | C64 keyboard and screen/cursor state | Replace with keyboard/display services. |
| $00F7-$00FF | C64 RS-232 pointers and Apollo message pointer | Replace with named fixed/banked buffer pointers. |
| $0100-$01FF | CPU stack | Reserved on X16 too. |
| $0277-$0278 | C64 keyboard buffer | Replace with X16 keyboard input service. |
| $0286, $028D | C64 text color and shift flags | Replace with display/input state. |
| $029B-$029E, $02A1 | C64 RS-232 ring pointers and CIA mask | Replace with UART driver state and serial status. |
| $02A7, $0300-$0303, $0314-$0317, $0326-$0327 | C64 IRQ/error/warm-start/CHROUT vectors | Use X16 KERNAL-supported hooks and one documented IRQ owner. |
| $0200-$03FF generally | C64 KERNAL/BASIC workspace and Apollo result fields | X16 reserves this for its own KERNAL/BASIC state; Apollo uses proposed $0500-$05FF. |

### C64 hardware registers

| C64 address(es) | Original use | CX16 replacement |
| --- | --- | --- |
| $D000-$D01F | VIC-II sprite position/enable registers | VERA sprite attributes/registers |
| $D018 | VIC-II screen/character memory configuration | VERA layer configuration and VRAM layout |
| $D020-$D021 | VIC-II border/background colors | VERA palette/layer configuration |
| $D028 | VIC-II sprite color | VERA sprite attributes/palette |
| $D404-$D418 | SID voice/effect/volume registers | Optional YM2151/VERA audio service; no direct register translation assumed |
| $D800-$DBFF | C64 color RAM | VERA palette/tilemap color attributes |
| $DC08-$DC0A | CIA TOD/timer values used for idle timeout | X16 monotonic timer/clock service |
| $DD01 | CIA2 user-port status, including carrier test | Serial/modem carrier-status service |
| $DD04-$DD05, $DD08-$DD0E | CIA2 timer and time-of-day clock | X16 timer/clock service |

## 5. BASIC PEEK/POKE literal-address inventory

The source scan of src/boot.bas, src/apollo.bas and src/sysop.bas found these literal addresses. Computed expressions are listed separately below.

| C64 decimal | C64 hex | Observed purpose / disposition |
| ---: | --- | --- |
| 44 | $002C | C64 BASIC start-page pointer; do not copy the C64 relocation logic. X16 initializes TXTTAB from KERNAL MEMBOT, normally $0800. |
| 197-198 | $00C5-$00C6 | Keyboard input/key count; replace with input service. |
| 254-255 | $00FE-$00FF | Message pointer passed to assembly; replace with named pointer/parameter block. |
| 512 | $0200 | Punter result; move to shared state. |
| 631-632 | $0277-$0278 | Keyboard buffer; replace with input service. |
| 659, 661-662, 665-666 | $0293, $0295-$0296, $0299-$029A | C64 software RS-232 timing/baud configuration; replace with UART configuration. |
| 699-700 | $02BB-$02BC | Status/name storage; move to Apollo state/status buffer. |
| 709-713 | $02C5-$02C9 | Modem initialization characters/parameters; store in modem configuration data. |
| 828-853 | $033C-$0355 | Apollo shared flags, caller time, online/carrier state, drive and daily counters; migrate to shared state. |
| 855, 857, 859, 861-866 | $0357, $0359, $035B, $035D-$0362 | Feedback counter, paging/editor flags and date parser results; migrate to shared state. |
| 1000-1001 | $03E8-$03E9 | C64 CIA-derived baud timer; replace with serial/timer service. |
| 1020-1021 | $03FC-$03FD | Interface result/option; move to shared state/parameter block. |
| 2040 | $07F8 | VIC-II sprite pointer table; replace with VERA sprite attributes. |
| 2048-2065 | $0800-$0811 | Apollo message index/count; relocate to bank 3 and access through the data service. |
| 3840 | $0F00 | C64 loader clears the byte before its relocated BASIC start; remove from the X16 loader. |
| 53272 | $D018 | VIC-II memory configuration; replace with VERA display service. |
| 53280-53281 | $D020-$D021 | VIC-II border/background; replace with VERA. |
| 54296 | $D418 | SID volume; optional audio service or no-op. |
| 56577 | $DD01 | CIA2 user port/carrier bit; replace with serial carrier-status service. |
| 56584-56587 | $DD08-$DD0B | CIA2 time-of-day clock; replace with X16 clock service. |

Computed BASIC accesses also need migration: PEEK(2056+VAL(A$)) indexes the message-base table; PEEK(X)/PEEK(X+1) and POKE(X,...) use helpers for 16-bit values; POKE(709+A,...) writes modem initialization characters. These must become named table/state/configuration accesses, not be missed by a literal scan.

## 6. SYS and direct machine-code entry points

The original interface exports a 20-entry, three-byte jump table:

| C64 SYS | Entry | CX16 treatment |
| ---: | --- | --- |
| 49152 | start | Resident initialization gateway |
| 49155 | do_list | Directory/list API |
| 49158 | read_field | File-field API |
| 49161 | dump | File display/output API |
| 49164 | term | Terminal mode API |
| 49167 | load_overlay | Overlay loader API |
| 49170 | load_absolute | Absolute/module loader API |
| 49173 | force_chat | Chat API |
| 49176 | show_panel | Status panel/display API |
| 49179 | display | Message display API |
| 49182 | display2 | Message companion API |
| 49185 | read_message | Message read API |
| 49188 | reread | Message continuation API |
| 49191 | post | Message post API |
| 49194 | autoreply | Auto-reply API |
| 49197 | delete | Message delete API |
| 49200 | save_base | Message-base save API |
| 49203 | read_set | Message/base set API |
| 49206 | blocks | Directory/block allocation API |
| 49209 | normalize_date | Date normalization API |

The CX16 fixed gateway exposes these operations through named stubs and documented parameter/result blocks. The C64 numeric SYS addresses are not preserved.

Other direct calls:

- SYS61310 is C64 KERNAL $EF7E, the software RS-232 setup routine. Replace with serial initialization/configuration.
- @J,40963, @J,40966, @J,40972 and @J,40981 enter specific Punter routines in +PRT 1. Replace arbitrary address jumps with named Punter operations through the bank gateway.
- The @J command must not remain a general arbitrary-address jump in the CX16 port.

## 7. C64 custom @ command dependencies

The C64 interface intercepts BASIC syntax errors beginning with @. The CX16 port will provide named API calls (and BASIC wrappers where useful), not recreate the error-vector trick.

| Command | Original behavior | CX16 replacement |
| --- | --- | --- |
| @P | Apollo print/output formatting | Terminal output service with PETSCII/ANSI translation |
| @M | Graphics/message line editor | Shared line-editor API |
| @I | Registration/input line editor | Shared line-editor API |
| @K | Key input | Keyboard/remote input API |
| @J | Arbitrary machine-code jump | Remove; use named API calls |
| @G | Read input character | Input API |
| @D | Directory/list helper | Storage/directory API |
| @F | Read CR-delimited field from logical file 5 | Record/file API |
| @L | Load overlay | CX16 module/overlay loader |

Argument and return contracts must be taken from every BASIC call site before freezing the ABI.

## 8. Bank-call model

1. BASIC runs at the normal X16 address $0801 and calls the fixed gateway at $0400.
2. The caller places any operation arguments in the Apollo state block and passes the target bank in A.
3. The gateway selects the bank and calls its common entry at $A000.
4. The module returns to the fixed gateway, which restores the prior bank and returns to the caller.
5. Interface code uses bank 1, Punter uses bank 2, and the data service uses bank 3. Cross-bank calls must pass through the fixed gateway.
6. UART registers remain accessible in I/O space regardless of the selected RAM bank.

The gateway and data-bank entry are implemented; runtime bank-switch and nested-call tests are still required. Gateway code and interrupt handlers remain in fixed RAM; no interrupt may execute code from a bank that the interrupted routine can switch.

## 9. Measurements and verification before freezing the map

1. Measure tokenized CX16 BASIC size and variable/string high-water mark with the main program loaded at $0801; verify the SysOp overlay fits and preserves variables.
2. Assemble relocated interface and Punter modules; record exact start/end addresses and sizes. Interface must fit one 8 KB bank; Punter plus workspace/packet pages must fit its bank.
3. Runtime-test bank 3 data reads/writes with cx16/TEST-DATA.BASL; confirm the gateway restores the prior RAM bank and BASIC LOAD/RUN does not overwrite Apollo fixed-RAM modules.
4. Confirm X16 KERNAL/DOS API entry points and bank-switch conventions for the emulator ROM revision.
5. Replace every C64 BASIC ROM/KERNAL call, including keyword table $A09E, CHRGET/FRMEVL/SCAN NEXT, IRQ, screen hooks, disk channels and RS-232.
6. Confirm UART1 register map and clock/divisor behavior; keep it behind the serial service.
7. Audit computed PEEK/POKE expressions and every assembly absolute operand after source migration.

The hardware-owned X16 ranges above are authoritative. The X16 ROM source confirms MEMBOT defaults to $0800 and BASIC initializes TXTTAB from MEMBOT. See [X16 ROM memory driver](https://github.com/X16Community/x16-rom/blob/master/kernal/drivers/x16/memory.s) and [BASIC initialization](https://github.com/X16Community/x16-rom/blob/master/basic/init.s). The fixed-RAM gateway, state block, UART slot, and bank 3 data layout now have assembler definitions. Interface/Punter relocation and all runtime checks remain incomplete.
