# Apollo BBS for Commander X16

A small, native 65C02 BBS inspired by Apollo64. This is a clean X16 implementation; it does not load or execute the original C64 BASIC program.

## Build

On macOS or Linux:

```sh
make
```

The result is `build/apollox16.prg`. The build uses the repository's pinned 64tass toolchain.

Copy `build/apollox16.prg` to the root of the Commander X16 SD card, boot the X16, then enter:

```basic
LOAD "APOLLOX16.PRG",8
RUN
```

The program uses the X16 KERNAL for the local text console and SD-card file access. UART1 is configured for 115200 8N1 at the emulator-fork address `$9FE0`.

## Current functions

- Handle prompt for each caller.
- Read the shared message board from `BBSMSG.TXT`.
- Post a message under the caller's handle; messages are appended to `BBSMSG.TXT` on the SD card.
- Log off and return to the BBS start screen.
- Local keyboard and UART1 input are polled.

This is deliberately a small first board, not a claim that the entire Apollo64 feature set has been ported. It does not yet implement password accounts, multiple message bases, file transfers, or automatic modem answering. The current UART path is a raw serial session; the emulator's modem/connection setup must establish the serial connection before a caller can use the board.

**Protect your SD card.** CMDR-DOS append mode is documented as having a risk of filesystem corruption. Back up the SD card before testing message posting.

## Source

The original Apollo64 source and recovered system disk remain available on the `master` branch. This branch contains the independent native X16 implementation.
