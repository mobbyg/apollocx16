; ApolloCX16 serial driver
; Commander X16 serial/network card UART1, mapped at $9FE0.
; Register layout follows the TL16C2550/16550-compatible UART interface.
;
; API:
;   serial_init       Configure UART1 for 9600 baud, 8 data bits, no parity,
;                     one stop bit, FIFOs enabled, polling mode.
;   serial_set_divisor
;                     Input: A = divisor low byte, X = divisor high byte.
;   serial_try_get    Non-blocking receive. A = byte, carry set if received;
;                     carry clear if RX FIFO empty.
;   serial_get        Blocking receive. Returns byte in A.
;   serial_try_put    Non-blocking transmit. Input A = byte; carry set if
;                     accepted by UART, carry clear if transmitter not ready.
;   serial_put        Blocking transmit. Input A = byte.
;
; This driver intentionally uses polling. Interrupt-driven buffering will be
; added only after the CX16 IRQ ownership and UART interrupt path are tested.

.cpu "65c02"
.include "memory.inc"

UART_BASE       = $9FE0
UART_RBR_THR    = UART_BASE + 0
UART_IER        = UART_BASE + 1
UART_IIR_FCR    = UART_BASE + 2
UART_LCR        = UART_BASE + 3
UART_MCR        = UART_BASE + 4
UART_LSR        = UART_BASE + 5
UART_MSR        = UART_BASE + 6
UART_SCR        = UART_BASE + 7

UART_LSR_DR     = $01
UART_LSR_THRE   = $20
UART_LCR_DLAB   = $80
UART_LCR_8N1    = $03
UART_FCR_ENABLE_CLEAR = $07
UART_MCR_DTR_RTS_OUT2 = $0B

* = APOLLO_PLATFORM

; Stable fixed-RAM API jump table. Banked modules call these addresses;
; implementation offsets may change without breaking callers.
serial_init_api:       jmp serial_init
serial_try_get_api:    jmp serial_try_get
serial_get_api:        jmp serial_get
serial_try_put_api:    jmp serial_try_put
serial_put_api:        jmp serial_put

; Configure the UART for 9600 baud, 8N1, polling operation.
serial_init:
        lda #$00
        sta UART_IER
        lda #$07
        sta UART_IIR_FCR
        lda #$60
        ldx #$00
        jsr serial_set_divisor
        lda #UART_FCR_ENABLE_CLEAR
        sta UART_IIR_FCR
        lda #UART_MCR_DTR_RTS_OUT2
        sta UART_MCR
        rts

; Set baud divisor.
; Input A = DLL, X = DLM. UART clock is 14.7456 MHz; divisor is
; 14,745,600 / (16 * baud). Common divisors: 50=18432, 300=3072,
; 600=1536, 1200=768, 2400=384, 4800=192, 9600=96.
serial_set_divisor:
        sta serial_divisor_low
        stx serial_divisor_high
        lda #$00
        sta UART_IER
        lda #UART_LCR_DLAB
        sta UART_LCR
        lda serial_divisor_low
        sta UART_RBR_THR
        lda serial_divisor_high
        sta UART_IER
        lda #UART_LCR_8N1
        sta UART_LCR
        rts

; A = received byte, C=1 when available, C=0 when empty.
serial_try_get:
        lda UART_LSR
        and #UART_LSR_DR
        beq serial_rx_empty
        lda UART_RBR_THR
        sec
        rts
serial_rx_empty:
        clc
        rts

; Wait for and return one received byte in A.
serial_get:
        jsr serial_try_get
        bcc serial_get
        rts

; Input A = byte. C=1 if written, C=0 if transmitter is not ready.
serial_try_put:
        pha
        lda UART_LSR
        and #UART_LSR_THRE
        beq serial_tx_full
        pla
        sta UART_RBR_THR
        sec
        rts
serial_tx_full:
        pla
        clc
        rts

; Blocking transmit. Input A = byte.
serial_put:
        jsr serial_try_put
        bcc serial_put
        rts

serial_divisor_low:
        .byte $60
serial_divisor_high:
        .byte $00

.cerror * > APOLLO_PLATFORM_END, "UART driver exceeds $0600-$067F"
