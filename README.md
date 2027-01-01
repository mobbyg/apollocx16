# ApolloCX16

A small, native 65C02 BBS inspired by Apollo64. This is a clean X16 implementation; it does not load or execute the original C64 BASIC program.

## Build

On macOS or Linux:

```sh
make
```

The result is `build/apollox16.prg`. The build uses the repository's pinned 64tass toolchain.

Run `make sdcard` to assemble `build/sdcard/` with the program and all editable `.ANS` / `.PET` display files. Copy the *contents* of that directory to the root of the Commander X16 SD card (not into an `assets` subdirectory). The runtime currently selects the `.PET` variants; ANSI/PETSCII mode negotiation is a later step. Then boot the X16 and enter:

```basic
LOAD "APOLLOX16.PRG",8
RUN
```

The program uses the X16 KERNAL for the local text console and SD-card file access. UART1 is configured for 115200 8N1 at the emulator-fork address `$9FE0`.

## Current functions

- Loads the editable `-START`, `-WELCOME`, and `-GOODBYE` screens from SD-card files.
- Loads the main, message, file, news, and SysOp menu screens from SD-card files. Message-menu choices connect to the current read/list/post functions; file, news, and SysOp menus are currently display-only.
- The first loader currently selects the `.PET` variants. ANSI/PET terminal negotiation and MCI expansion/pagination are not implemented yet.
- Handle prompt for each caller.
- Subject entry and an Apollo-style 44-line message editor. Editor commands: `!L` list lines, `!E` edit a numbered line, `!C` continue, `!S` send, `!A` abort, `!U` uppercase input, `!K` lowercase input, and `!W` toggle word wrapping.
- Input automatically continues on a new body line at the 80-character line limit; characters typed after the boundary are not discarded.
- Backspace and PETSCII DEL remove the previous character. Custom input explicitly enables the X16 KERNAL's blinking cursor (EXTAPI R49+); no fake cursor glyph is injected.
- Each new message is stored as its own numbered file (`+MSG0001` through `+MSG0255`), with its subject, sender, timestamp, and body.
- Read Messages scans the numbered files, displays a selectable list of message numbers, subjects, and senders, then opens the selected message.
- Delete Message displays the current message list, confirms the selected number, scratches that individual message file, and refreshes the message scan.
- The previous `BBSMSG.TXT` file is left intact and can still be viewed through the Legacy Archive menu option.
- Log off and return to the BBS start screen.
- Local keyboard and UART1 input are polled.

The native message store currently supports up to 255 messages at once, numbered 1 through 255. Message files use sequential KERNAL channels (not binary LOAD/SAVE channels). Listing and deletion show the stored message numbers, and a new post reuses the first free number so deleting a message frees a slot. Deletion checks the CMDR-DOS command-channel status instead of trusting OPEN alone. The old `BBSMSG.TXT` archive is preserved as a read-only legacy view; it is not silently discarded or rewritten.

The menu/screen, MCI, user-field and access-level design is recorded in [the BBS runtime specification](docs/bbs-runtime-spec.md). The next runtime pieces are MCI expansion and pagination, terminal-mode selection, then the BASIC command layer and user/access records.

This is still a native X16 implementation, not a complete port of every Apollo64 subsystem. It does not yet implement password accounts, multiple message bases, file transfers, or automatic modem answering. The current UART path is a raw serial session; the emulator's modem/connection setup must establish the serial connection before a caller can use the board.

**Protect your SD card.** Back up the SD card before testing message posting or deletion; both create and scratch operations modify the filesystem.

## Source

The original Apollo64 source and recovered system disk remain available on the `master` branch. This branch contains the independent native X16 implementation.
