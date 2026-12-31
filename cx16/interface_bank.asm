; ApolloCX16 bank 1 interface service.
; This is the first CX16-native replacement for Apollo's C64 interface.
; It deliberately keeps the original BASIC/assembly boundary simple:
; BASIC sets STATE_INTERFACE_COMMAND and STATE_INTERFACE_CHAR, then calls
; the fixed gateway stub at $04A0 (SYS 1184).
;
; Commands:
;   1 - initialize UART1
;   2 - output STATE_INTERFACE_CHAR to the local VERA console and UART1
;   3 - non-blocking input; serial first, then local keyboard
;   4 - blocking input; serial first, then local keyboard
; Results:
;   STATE_INTERFACE_CHAR receives input byte for commands 3 and 4.
;   STATE_INTERFACE_RESULT is zero when no byte was available, one otherwise.
;
; The UART routines live in fixed RAM at $0600, so this banked module can
; call them without switching banks again.

.include "memory.inc"

X16_CHROUT = $FFD2
X16_GETIN  = $FFE4

; Stable jump-table entries in the fixed-RAM UART driver.
SERIAL_INIT     = APOLLO_PLATFORM
SERIAL_TRY_GET  = APOLLO_PLATFORM + 3
SERIAL_GET      = APOLLO_PLATFORM + 6
SERIAL_TRY_PUT  = APOLLO_PLATFORM + 9
SERIAL_PUT      = APOLLO_PLATFORM + 12

* = APOLLO_BANK_ENTRY

apollo_interface_entry:
        lda STATE_INTERFACE_COMMAND
        cmp #$01
        beq apollo_interface_init
        cmp #$02
        beq apollo_interface_output
        cmp #$03
        beq apollo_interface_try_input
        cmp #$04
        beq apollo_interface_get_input
        cmp #$05
        beq apollo_interface_console
        lda #$FF
        sta STATE_INTERFACE_RESULT
        sec
        rts

apollo_interface_init:
        jsr SERIAL_INIT
        lda #$00
        sta STATE_INTERFACE_RESULT
        clc
        rts

; Output remains visible locally while being sent to the caller.
apollo_interface_output:
        lda STATE_INTERFACE_CHAR
        pha
        jsr X16_CHROUT
        pla
        jsr SERIAL_PUT
        lda #$00
        sta STATE_INTERFACE_RESULT
        clc
        rts

; Return the next serial byte, falling back to the local keyboard.
apollo_interface_try_input:
        jsr SERIAL_TRY_GET
        bcs apollo_interface_input_ready
        jsr X16_GETIN
        beq apollo_interface_no_input
apollo_interface_input_ready:
        sta STATE_INTERFACE_CHAR
        lda #$01
        sta STATE_INTERFACE_RESULT
        clc
        rts

apollo_interface_no_input:
        lda #$00
        sta STATE_INTERFACE_RESULT
        clc
        rts

apollo_interface_get_input:
        jsr SERIAL_TRY_GET
        bcs apollo_interface_input_ready
        jsr X16_GETIN
        beq apollo_interface_get_input
        jmp apollo_interface_input_ready

; Command 5: interactive UART console. Serial input is displayed locally;
; local keyboard input is echoed and transmitted. ESC returns to BASIC.
apollo_interface_console:
        jsr SERIAL_INIT
        ldx #$00
apollo_interface_banner:
        lda apollo_console_banner,x
        beq apollo_interface_console_loop
        phx
        jsr X16_CHROUT
        plx
        inx
        bne apollo_interface_banner

apollo_interface_console_loop:
        jsr SERIAL_TRY_GET
        bcc apollo_interface_console_keyboard
        jsr X16_CHROUT
        jmp apollo_interface_console_loop

apollo_interface_console_keyboard:
        jsr X16_GETIN
        beq apollo_interface_console_loop
        cmp #$1B
        beq apollo_interface_console_exit
        pha
        jsr X16_CHROUT
        pla
        jsr SERIAL_PUT
        jmp apollo_interface_console_loop

apollo_interface_console_exit:
        lda #$00
        sta STATE_INTERFACE_RESULT
        clc
        rts

apollo_console_banner:
        .text "APOLLO CX16 UART CONSOLE"
        .byte 13
        .text "9600 8N1 - PRESS ESC TO EXIT"
        .byte 13, 0

.cerror * > $C000, "Apollo CX16 interface exceeds RAM bank 1"
