# Commander X16 implementation

The CX16 port is developed alongside the recovered C64 reference in `src/`. The CX16 implementation uses a single shared address contract in `memory.inc`; new code must use its symbols rather than duplicating numeric addresses.

## Implemented fixed-RAM foundation

| Module | Address | Purpose |
| --- | --- | --- |
| `bank_gateway.asm` | `$0400-$04FF` | Fixed-RAM gateway for calls into user RAM banks |
| `apollo_state.asm` | `$0500-$05FF` | 256-byte Apollo state block and bounded bank-call bookkeeping |
| `serial_uart.asm` | `$0600-$067F` | UART1 polling driver |
| `data_bank.asm` | Bank 3, `$A000-$A9FF` | Apollo message index, original receive/base/transmit buffers, and utility buffer |

X16 BASIC remains at its normal `$0801` start. The ROM initializes BASIC's bottom-of-memory pointer from KERNAL MEMBOT (`$0800`); Apollo does not move it. The old C64 low-memory reservations move to RAM bank 3: message index `$A100-$A4FF`, receive buffer `$A500-$A5FF`, base buffer `$A600-$A7D7`, transmit buffer `$A800-$A8FF`, and utility buffer `$A900-$A9FF`.

## Bank-call contract

Each banked module is loaded into a user RAM bank and provides a common entry point at `$A000`. BASIC and fixed-RAM code call `apollo_bank_call` with A set to the target bank. The gateway rejects bank zero, supports up to eight nested calls, restores the previous bank, and preserves A/X/Y and processor flags returned by the module.

The gateway and its bookkeeping remain in fixed RAM. IRQ handlers must also remain fixed-RAM resident and must not call the gateway. No banked code may assume that its bank remains selected after making a gateway call. Bank 3 provides a bounded data API: command 1 reads a byte, command 2 writes a byte, command 3 copies a page from bank 3 to the fixed staging area at `$0680`, and command 4 copies the staging area back to bank 3. The byte pointer must be in `$A100-$A7FF`; page copies require a page-aligned pointer and cannot run past `$A7FF`. A transfer length of zero means 256 bytes. BASIC-facing fixed stubs are at `$0480` (decimal 1152, read) and `$0490` (decimal 1168, write); the pointer is supplied at `$0541-$0542` (decimal 1345-1346), and the value/result is at `$0543` (decimal 1347). For a byte at `$A100`, set the pointer to 0,161 with POKE, then call SYS 1152 or SYS 1168.

The CX16 interface bank now contains the native terminal I/O path and a read-only Apollo message-index API: reset the index, select a base name, and scan message IDs from the user's first-new marker. The existing Punter source has a CX16 UART transport path, but transfer behavior still needs emulator validation. The original C64-only routines remain unchanged in the alternate assembly branch.

## Apollo BBS runtime port status

The CX16 installer now enters the original Apollo session, initializes UART1, answers modem RING with the original AT X1A command, recognizes CONNECT results, and dispatches the configured main menu. It handles caller login, new-account creation with original empty-slot ID reuse and phone/blacklist checks, account display, logoff, carrier-loss cleanup, terminal-mode selection, feedback, user zap, text/help files, file-area selection, catalog browsing/insertion/scratch, uploads and downloads through the existing Punter bank, and the SysOp menu.

The message-base path loads the original `+MESSAGE BASE` image into bank 3 and retains its original format. The CX16 interface supports base selection, unread-message traversal, insertion of newly posted message IDs, and deletion of message IDs. `INSTALL.BASL` reads and posts the original `+MSG<number>` files, persists index changes through a staged `+MESSAGE BASE.NEW` replacement, and supports message reread, private reply, and author/SysOp deletion. Private mail supports send, scan, read, autoreply, delete, and renumbering. Feedback is appended to `+FEEDBACK`.

Account records remain the original 18-field, CR-delimited `+USERLOG` records. Account updates use a sequential rewrite to `+USERLOG.NEW` with backup/rename rollback. Caller history and the four-field `+HOLD` record are updated on logoff. Configured device and partition values are used for the message base, system files, and file areas.

The SysOp menu includes the original user-record editor, user zap, feedback and system-log review/clear, file creation/read, DOS commands, and system-disk Punter upload/download. Some original commands are still not ported: RTC/date and time handling, public-message autoreply, credit accounting, the complete baud-rate workflow, overlays, and remaining menu commands.

CI assembles the CX16 modules and checks source contracts. The Punter paths, disk-format writes, terminal behavior, and full BBS session still require runtime testing in the Commander X16 emulator with the prepared Apollo data set.
## SysOp configuration port

The original `src/sysop.bas` configuration workflow is incorporated into the existing `INSTALL.BASL`; no additional BASIC source file is required. The CX16 editor retains the original message-base, catalog, file-area, command/access and miscellaneous settings, and reads/writes the original `+MESSAGE BASE`, `+HOLD`, `+CATALOGS`, `+CATALOGn` and `+CONFIG` formats.

The editor uses the CX16 UART terminal input/output routines and CMDR-DOS file operations. The legacy drive selector is mapped to CMDR-DOS partition 0 or 1; C64 DOS initialization commands are discarded. File and backup operations use CMDR-DOS partition-qualified paths. The save path stages `+A64.NEW`, renames the previous file to a matching `.OLD` backup, installs the staged file, restores the backup if replacement fails, and recovers interrupted saves on the next attempt. User-record positioning is sequential rather than using the C64 drive's relative-record `P` command.

The editor is exposed from the authenticated menu only to account ID 1. Static CI verifies the source contracts; interactive configuration and disk-write behavior still require emulator testing against a prepared Apollo data set.

## UART1 driver

`serial_uart.asm` targets UART1 at `$9FE0`, configured for 9600 baud, 8N1, FIFO enabled, and polling mode. It provides nonblocking and blocking byte receive/transmit routines. It deliberately does not install interrupts.

The UART divisor assumes a 14.7456 MHz UART input clock; verify the actual emulator/card clock before treating the default divisor as final.

## Build

Copy the six generated `.bin` files to the X16 SD card. The included `INSTALL.BASL` file is a Commander X16 BASLOAD program that uses the X16-specific `BLOAD` command to place the gateway, state, UART driver, interface bank, Punter bank, and data bank at their assigned addresses. On the X16, run `BASLOAD "INSTALL.BASL"` and then `RUN`. After loading the platform, use `BASLOAD "TEST-DATA.BASL"` and `RUN` to verify the bank 3 read/write service.

Build and run the static contract tests from the repository root:

```sh
make cx16-core
make cx16-test
```

This builds the six CX16 modules as independent binaries (and PRGs/label files where applicable):

- `build/cx16-gateway.bin` / `build/cx16-gateway.prg` / `build/cx16-gateway.lbl`
- `build/cx16-state.bin` / `build/cx16-state.prg` / `build/cx16-state.lbl`
- `build/cx16-serial.bin` / `build/cx16-serial.prg` / `build/cx16-serial.lbl`
- `build/cx16-data.bin` / `build/cx16-data.prg` / `build/cx16-data.lbl`

The target uses the repository's pinned 64tass toolchain. The X16 BASIC `BLOAD` form used by INSTALL.BASL is documented in the [Commander X16 BASIC reference](https://github.com/X16Community/x16-docs/blob/master/X16%20Reference%20-%2004%20-%20BASIC.md). It is independent of the default C64 D64 build. `make cx16-test` assembles all six modules and runs the static memory-contract tests. The BASIC data test exercises the live bank 3 byte API; UART loopback and full nested-bank runtime tests remain to be run in the X16 emulator.
