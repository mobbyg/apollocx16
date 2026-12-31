# Commander X16 port: recovered interface contract

Status: discovery baseline, not an implementation. The C64 sources remain the behavioral reference. This document records the contracts that must survive while the hardware implementation is replaced.

## Porting rule

Keep Apollo's BBS behavior and its BASIC-facing interface recognizable. Do not try to make the C64 machine code run unchanged by relocating it. Split the work into:

1. a platform-neutral BBS/application layer;
2. an Apollo compatibility layer that implements the BASIC calls and shared state;
3. Commander X16 drivers for screen, keyboard, clock/timer, storage and serial I/O.

The C64 implementation is still the oracle for behavior. The CX16 implementation may use different memory layouts and drivers, but must preserve observable prompts, menus, account/message/file behavior and transfer protocol semantics.

## Source map

| Source | Responsibility | Porting treatment |
| --- | --- | --- |
| `src/apollo.bas` | Main BBS, callers, registration, messages, file areas, menus and transfers | Preserve logic initially; replace hardware calls behind compatibility routines |
| `src/boot.bas` | Startup and splash | Rebuild startup for CX16 BASIC and its storage APIs |
| `src/sysop.bas` | Sysop configuration overlay | Preserve configuration behavior; replace overlay/file operations |
| `src/interface.asm` | C64 terminal, IRQ, keyboard, screen, BASIC extensions, message/file helpers | Replace as a CX16-native interface module; do not transplant C64 register/ROM assumptions |
| `src/punter.asm` | Punter transfer protocol and C64 serial transport | Preserve protocol state machine; replace serial, timer, file and buffer backends |

The repository's `Makefile` currently assembles the two 6510 modules and builds the C64 D64 image. It is a classic-build pipeline, not yet a CX16 build.

## BASIC-to-interface ABI

The interface image is assembled at `$B000`. Its public jump table is fixed at the following C64 addresses. These addresses are part of the original ABI, not valid CX16 addresses.

| C64 SYS | Entry | Observed role |
| ---: | --- | --- |
| 49152 | `start` | Install IRQ/interface, buffers, BASIC extensions and output hook |
| 49155 | `do_list` | Directory/list operation |
| 49158 | `read_field` | Read a CR-delimited field from logical file 5 |
| 49161 | `dump` | Dump/output a file |
| 49164 | `term` | Terminal mode |
| 49167 | `load_overlay` | Load an overlay |
| 49170 | `load_absolute` | Load an absolute-address file |
| 49173 | `force_chat` | Enter chat |
| 49176 | `show_panel` | Draw the status/sysop panel |
| 49179 | `display` | Message display/list helper |
| 49182 | `display2` | Companion display helper |
| 49185 | `read_message` | Read message |
| 49188 | `reread` | Reread/continue message |
| 49191 | `post` | Post message |
| 49194 | `autoreply` | Auto-reply operation |
| 49197 | `delete` | Delete operation |
| 49200 | `save_base` | Save message base |
| 49203 | `read_set` | Read message/base set |
| 49206 | `blocks` | Directory/block allocation helper |
| 49209 | `normalize_date` | Normalize date string; return MM/DD/YYYY and parsed date fields |

The CX16 compatibility layer should expose named routines for these operations. BASIC call sites should be migrated to those names or to a compact CX16 jump table, rather than preserving magic C64 addresses.

### Custom BASIC `@` commands

The error-vector hook recognizes `@` only when BASIC reports a syntax error at that character. The parser dispatches the following commands:

| Command | Implementation | Observed behavior |
| --- | --- | --- |
| `@P...` | `print` | Print literal text and string expressions; supports semicolon continuation |
| `@M...` | `gr_line` | Character/graphics line editor; returns entered string |
| `@I...` | `reg_line` | Registration/input line editor; returns entered string |
| `@K...` | `get_key` | Read key and return the result through the utility buffer |
| `@J,address` | `jump` | Call a machine-code address after banking BASIC out |
| `@G...` | `get` | Read one input character and return it |
| `@D...` | `do_list` | Directory/list helper |
| `@F...` | `read_field` | Read a CR-terminated field from logical file 5 |
| `@L...` | `load_overlay` | Load an overlay |

The parser accepts a command letter and, for most commands, advances to its operands using BASIC's CHRGET/CHRGET-style text pointer. Reimplementing these as ordinary CX16 BASIC subroutines is preferable to reproducing the C64 BASIC error-vector trick. Confirm exact argument conventions against each call site before replacing a command.

## Shared memory contract

The original assembly deliberately exposes state for BASIC PEEK/POKE. The following symbols are defined in `src/interface.asm` and are directly referenced by BASIC. Their numeric C64 addresses must not be carried over blindly.

| Symbol | C64 address | Meaning |
| --- | ---: | --- |
| `terminal_mode` | $033C | Terminal mode |
| `add_lf` | $033D | Add line feed |
| `remote_only` | $033E | Remote-only flag |
| `day` | $033F | Day |
| `month` | $0340 | Month |
| `online` | $0341 | Online state |
| `input_key` | $0342 | Input key |
| `minutes_left` | $0343 | Remaining caller time |
| `message_id` | $0344 | Message ID |
| `first_new` | $0346 | First-new marker |
| `drive` | $0348 | Selected drive |
| `carrier` | $034A | Carrier state |
| `wrap_position` | $034D | Text wrap position |
| `abort_flag` | $034E | Abort state |
| `rainbow_mode` | $034F | Rainbow text mode |
| `idle_carrier` | $0351 | Idle/carrier state |
| `daily_stats` | $0352 | Daily statistics |
| `page_size` | $0359 | Page size |
| `page_lines` | $035A | Page line count |
| `auto_caps` | $035B | Automatic capitalization |
| `previous_char` | $035C | Previous character |
| `fast_mode` | $035D | Fast output mode |
| `year` | $035E | Years since 1900 |
| `clock_state` | $035F | Clock-setting/midnight state |
| `parsed_month` | $0360 | Parsed month; zero means invalid |
| `parsed_day` | $0361 | Parsed day |
| `parsed_year` | $0362 | Parsed year, years since 1900 |

Date parsing also writes month/day/year bytes at C64 addresses 864–866, as consumed by BASIC. Provide a named result structure or documented variables in the CX16 port.

A complete source audit is still required to enumerate every BASIC PEEK/POKE address and distinguish shared Apollo state from incidental C64/KERNAL state. Treat this table as the assembly's named shared-state contract, not the full PEEK/POKE inventory.

## Hardware and operating-system dependencies

The current interface assembly depends on all of the following C64-specific facilities:

- 6510 processor port at `$0001`, used to bank BASIC ROM out and expose RAM at `$A000-$BFFF`.
- C64 BASIC ROM entry points such as CHRGET, FRMEVL, QINT, SCAN NEXT, error handling and string conversion.
- C64 KERNAL vectors and routines for IRQ, character I/O, channels, disk file operations and serial I/O.
- VIC-II screen, sprite, border/background and color RAM registers at `$D000-$DFFF`.
- SID sound registers at `$D400-$D418`.
- CIA timers, clock and user-port registers at `$DCxx` and `$DDxx`.
- C64 keyboard buffer, zero-page variables, screen memory at `$0400`, and color RAM at `$D800`.
- Fixed memory reservations including the interface at `$B000`, utility buffers around `$0C00-$0EFF`, cursor sprite data at `$0380`, and the Punter image at `$A000`.

The X16 has a different memory map, VERA display hardware, different KERNAL APIs and banked RAM/ROM windows. In particular, the C64 image at `$B000` lies in the X16 banked RAM window, while the C64 code assumes it can bank BASIC out through the 6510 processor port. This is a fundamental incompatibility, not a simple address adjustment.



## Implemented CX16 message-file reader

The existing `cx16/INSTALL.BASL` now contains the Apollo message-file reader at lines 63200-63380. It opens the original `+MSG<number>` sequential file on the configured message-storage device/partition, reads Apollo's seven CR-delimited header fields, and streams the remaining body through the CX16 terminal output service. It uses the caller's stored lines-per-page setting and allows the reader to be stopped at a page prompt.

This is the CX16 replacement for the file/header/body portion of the original `src/apollo.bas` routine at 20500-20630 and the interface `dump` call. It is a callable subroutine, but the BBS message menu has not yet been wired to it. It has source-contract coverage only; message rendering and paging still require emulator verification against the supplied Apollo disk data.

## Implemented CX16 message-index read API

The CX16 branch of `src/interface.asm` now provides the first read-only part of Apollo's original message-index interface through the existing fixed call gateway at `SYS 1184`. Set `STATE_INTERFACE_COMMAND` and call the gateway:

| Command | Purpose | Inputs | Results |
| ---: | --- | --- | --- |
| 8 | Reset message-index cursor to the first base | none | `STATE_MSG_POINTER` points after Apollo's initial two-byte FF separator |
| 9 | Select a message base | `STATE_MSG_BASE_INDEX` (1-based), `STATE_MSG_BASE_COUNT` | NUL-terminated base name in `STATE_MSG_NAME_BUFFER`, length in `STATE_MSG_NAME_LENGTH`; cursor points to that base's message IDs |
| 10 | Read the next unread message ID | `STATE_FIRST_NEW` (16-bit) | ID in `STATE_MSG_ID`; result 1 for an eligible message or 50 at the base terminator/end of index |

The message index remains in the original 1 KB allocation in data bank 3 at `$A100-$A4FF`; its header occupies the first 18 bytes and the first base starts at `$A112`. The port follows Apollo's two-byte and four-byte FF delimiters and reads through the existing bounded data-bank API. Reads stop at the end of the original index allocation rather than continuing into the adjacent buffers.

This is only the index-navigation foundation. Message body reading, display formatting, posting, autoreply, deletion, index insertion/compaction, and saving `+MESSAGE BASE` are not yet ported. The BASIC message menus are not yet wired to these commands. CI verifies assembly and source contracts; the API still needs an emulator test against an actual Apollo message-base file before being treated as runtime-verified.

## Punter boundary

`src/punter.asm` contains the Punter protocol implementation but also owns C64-specific transport details: KERNAL RS-232 ring buffers, CIA idle timing, KERNAL channel/character calls and fixed packet buffers. Keep protocol concepts (packet framing, sequence/handshake behavior, checksums, retry policy, abort/carrier-loss outcomes) separate from:

- byte-oriented serial receive/transmit;
- monotonic timeout/timer service;
- file create/read/write/close;
- packet-buffer allocation.

The CX16 serial backend should use the actual serial device/API selected for the target setup. The in-process ZiModem UART emulator is a development/test transport, not a reason to hard-code its register interface into the BBS.

## Known unresolved call sites

- BASIC calls `SYS61310` in file-transfer paths. The Punter source defines `rs232_setup = $EF7E` (decimal 61310), and its `init_serial` routine calls that same KERNAL entry. This is the C64 KERNAL RS-232 setup routine, not an Apollo jump-table entry. Replace it with the CX16 serial-device initialization service.
- The `@J` command invokes arbitrary numeric machine-code addresses; each call site must be classified. Do not implement a generic arbitrary-address jump on CX16 as a substitute for understanding the target routine.
- The exact argument/return contracts for `@M`, `@I`, `@K`, `@G`, `@D`, `@F` and `@L` need a call-site-by-call-site pass before the compatibility implementation is frozen.
- The source comments identify `src/interface.asm` as a disassembly with reconstructed labels/comments. Confirm behavior against the assembled C64 image and existing VICE regression suite whenever interpretation is uncertain.

## Recommended implementation sequence

1. **Freeze the contract:** complete the PEEK/POKE/SYS/@-command inventory and add tests for BASIC-visible behavior.
2. **Create CX16 platform modules:** screen/terminal, keyboard, clock/timer, storage, serial and memory/buffer services.
3. **Implement the Apollo compatibility API:** named replacements for the SYS table, shared state and @ commands.
4. **Port the application incrementally:** start with boot, login/local caller flow, then menus and message bases, followed by sysop and file areas.
5. **Port Punter last as a transport-backed protocol:** preserve the protocol and validate against loopback/modem tests.
6. **Keep the C64 build green:** the classic D64 build and VICE suites remain regression references while CX16 targets are added.

No C64 source has been modified by this discovery pass.


## BASIC hardware-address inventory

A numeric-literal scan of `src/boot.bas`, `src/apollo.bas` and `src/sysop.bas` found these PEEK/POKE operands. This is a mechanical inventory, not a claim that every address is actively used on every execution path.

| Address | Hex | Likely C64 role / disposition |
| ---: | ---: | --- |
| 44 | $002C | BASIC program-start high byte; startup memory layout |
| 197–198 | $00C5–$00C6 | KERNAL keyboard input / key count |
| 254–255 | $00FE–$00FF | Zero-page pointer used by Apollo message logic |
| 512 | $0200 | KERNAL status/input buffer byte used by transfer flow |
| 631–632 | $0277–$0278 | Keyboard buffer |
| 659, 661–662, 665–666 | $0293, $0295–$0296, $0299–$029A | C64 software RS-232 baud/timing parameters |
| 699–700 | $02BB–$02BC | Apollo status/name buffer |
| 709–713 | $02C5–$02C9 | C64 modem initialization/parameter bytes |
| 828–853 | $033C–$0355 | Apollo shared flags, clock fields, drive/carrier state and daily counters |
| 855, 857, 859, 861–866 | $0357, $0359, $035B, $035D–$0362 | Apollo editor/input state and date parser results |
| 1000–1001 | $03E8–$03E9 | C64 CIA-derived baud timer storage |
| 1020–1021 | $03FC–$03FD | Apollo interface result/option bytes |
| 2040 | $07F8 | C64 screen sprite pointer table |
| 2048–2065 | $0800–$0811 | Apollo message/index area adjacent to BASIC program start |
| 3840 | $0F00 | Startup buffer / screen-area scratch byte |
| 53272 | $D018 | VIC-II screen/character memory configuration |
| 53280–53281 | $D020–$D021 | VIC-II border/background colors |
| 54296 | $D418 | SID volume |
| 56577 | $DD01 | CIA2 user port |
| 56584–56587 | $DD08–$DD0B | CIA2 TOD clock registers |

The scan found 68 distinct literal addresses. Any computed PEEK/POKE (for example, indexed address expressions) must be audited separately. The named Apollo state at $033C onward should become a structured compatibility state block; keyboard, screen, SID, VIC-II, CIA and software-RS232 addresses must be replaced with platform services.

## SYS and command token inventory

The BASIC source contains calls to the interface jump-table targets listed above, plus `SYS61310` for the C64 KERNAL RS-232 setup routine (`$EF7E`). The values 0–9 that appear in the sysop source are DATA strings labelled SYS0–SYS9, not SYS machine-code calls.

Observed custom command spellings include:

- Print: `@P`, `@PA`, `@PB`, `@PC`, `@PF`, `@PL`, `@PM`, `@PN`, `@PS`, `@PV`, `@PY`, `@PZ`.
- Input/edit: `@I`, `@MC`, `@MM`, `@KA`, `@KB`, `@KC`, `@KZ`.
- Other: `@J`, `@F`, `@L`, `@GA`, `@GB`, `@GC`, `@GX`, `@DC`.

The suffixes are operands/variants passed through the parser and the called routines; they are not separate parser opcodes. The implementation dispatches by the first command letter (P/M/I/K/J/G/D/F/L). Keep each distinct observed spelling in the regression fixtures so the new parser/API does not accidentally normalize away meaningful operand behavior.


## Commander X16 target constraints confirmed against the platform reference

- Fixed RAM is `$0000-$9EFF`; I/O is `$9F00-$9FFF`; `$A000-$BFFF` is an 8 KB banked-RAM window; `$C000-$FFFF` is banked system/cartridge ROM/RAM. The current C64 placement at `$B000` therefore cannot be reused as if it were ordinary fixed memory. See the [X16 memory map](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2008%20-%20Memory%20Map.md).
- The X16 CPU is a 65C02S, and its ROM/KERNAL is derived from the C64 but is not a C64 hardware clone. The supported compatibility surface is the documented KERNAL API and vectors, not arbitrary C64 ROM internals. See the [KERNAL reference](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2005%20-%20KERNAL.md).
- Stock X16 KERNAL does not provide the C64 software RS-232 device-2 driver. The user port is connected to VIA #2 at `$9F10-$9F1F`; the optional serial/network card is a separate UART device. See the [hardware reference](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2014%20-%20Hardware.md) and [I/O programming reference](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2012%20-%20IO%20Programming.md).
- The user's current emulator build maps its ZiModem UART at `$9FE0`. That is the serial-card interface selected for development; keep it behind a serial driver so the BBS is not coupled to a particular emulator fork or card revision. The serial card family uses a 16550-compatible UART and ESP32 ZiModem, but the exact register/interrupt behavior must be taken from the selected emulator/card implementation and verified before coding against it.

