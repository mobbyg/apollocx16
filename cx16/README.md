# Commander X16 implementation

The CX16 port lives here, separately from the recovered C64 reference source in `src/`.

## Current modules

- `serial_uart.asm` — initial polling driver for UART1 at `$9FE0`, targeting the TL16C2550/16550-compatible serial/network card interface. It configures 9600 8N1, provides nonblocking and blocking byte receive/transmit routines, and deliberately does not install interrupts yet.

## Build

From the repository root:

```sh
make cx16-serial
```

This produces:

- `build/cx16-serial.prg`
- `build/cx16-serial.lbl`

The target uses the repository's pinned 64tass toolchain. It is independent of the default C64 D64 build.

## Driver contract

The module is assembled at `$0400`, in fixed RAM reserved by the X16 memory map for machine-code helpers. It does not alter BASIC or KERNAL vectors.

- `serial_init`: configure UART1 for 9600 baud, 8N1, FIFO enabled, polling mode.
- `serial_set_divisor`: A = divisor low byte, X = divisor high byte.
- `serial_try_get`: A = received byte, carry set when available; carry clear when empty.
- `serial_get`: wait for one byte and return it in A.
- `serial_try_put`: A = byte to send; carry set when accepted, clear when transmitter is not ready.
- `serial_put`: wait until the byte can be sent.

This is the first hardware driver, not yet a complete BBS serial subsystem. It has not yet been exercised on the user's emulator build or physical card. The next validation step is to assemble it, load it in the X16 emulator with UART1 enabled, and run a loopback/terminal byte test before building the buffered modem layer on top.
