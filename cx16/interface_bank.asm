; ApolloCX16 port of Apollo64 terminal I/O.
;
; This replaces the temporary console demonstration with the terminal path
; used by the original Apollo interface (my_chrout, my_getin, term,
; modem_in and modem_out). The original BBS command/message engine remains
; intact in the C64 branch of src/interface.asm; its CX16 conversion is not
; yet complete.
;
; STATE_INTERFACE_COMMAND:
;   1 initialize UART1 and mark the caller online
;   2 output STATE_INTERFACE_CHAR locally and to the caller
;   3 non-blocking input, serial first then local keyboard
;   4 blocking input, serial first then local keyboard
;   5 Apollo terminal mode; underscore exits, as in the original term routine
;   6 modem input only (non-blocking)
;   7 modem output only
;
; Results:
;   STATE_INTERFACE_CHAR and STATE_INPUT_KEY contain received input.
;   STATE_INTERFACE_RESULT is 1 when input is available, otherwise 0.
;
; The module is called through the fixed-RAM gateway in bank 1.

.include "memory.inc"

X16_CHROUT = $FFD2
X16_GETIN  = $FFE4
UART_MSR   = $9FE6

; Stable fixed-RAM UART API.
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
        bne apollo_dispatch_05
        jmp apollo_interface_get_input
apollo_dispatch_05:
        cmp #$05
        bne apollo_dispatch_06
        jmp apollo_interface_term
apollo_dispatch_06:
        cmp #$06
        bne apollo_dispatch_07
        jmp apollo_interface_modem_input
apollo_dispatch_07:
        cmp #$07
        bne apollo_dispatch_invalid
        jmp apollo_interface_modem_output
apollo_dispatch_invalid:
        lda #$ff
        sta STATE_INTERFACE_RESULT
        sec
        rts

; Initialize the caller transport. The BBS sets carrier/online policy.
apollo_interface_init:
        jsr SERIAL_INIT
        stz STATE_ABORT_FLAG
        lda UART_MSR
        and #$80
        sta STATE_CARRIER
        sta STATE_ONLINE
        stz STATE_INTERFACE_RESULT
        clc
        rts

; Apollo my_chrout equivalent: local display plus caller output, honoring
; REMOTE_ONLY and ADD_LF. Terminal translation is applied to both channels.
apollo_interface_output:
        ; The local screen receives Apollo's native character. Only the
        ; modem path applies the PETSCII-to-ASCII terminal conversion.
        lda STATE_INTERFACE_CHAR
        sta apollo_char_temp
        lda STATE_REMOTE_ONLY
        bne apollo_output_remote
        lda apollo_char_temp
        jsr X16_CHROUT

apollo_output_remote:
        lda STATE_ONLINE
        bne apollo_modem_output_send
        jmp apollo_output_done
apollo_modem_output_send:
        lda apollo_char_temp
        jsr apollo_translate_output
        jsr SERIAL_PUT
        cmp #$0d
        bne apollo_output_done
        lda STATE_ADD_LF
        beq apollo_output_done
        lda #$0a
        jsr SERIAL_PUT

apollo_output_done:
        stz STATE_INTERFACE_RESULT
        clc
        rts

; Apollo my_getin equivalent. Prefer the caller, then poll the local keyboard.
apollo_interface_try_input:
        jsr SERIAL_TRY_GET
        bcs apollo_input_ready
        jsr X16_GETIN
        beq apollo_input_empty
        jsr apollo_translate_input

apollo_input_ready:
        sta STATE_INTERFACE_CHAR
        sta STATE_INPUT_KEY
        lda #$01
        sta STATE_INTERFACE_RESULT
        lda STATE_INTERFACE_CHAR
        clc
        rts

apollo_input_empty:
        stz STATE_INTERFACE_RESULT
        lda #$00
        clc
        rts

apollo_interface_get_input:
        jsr apollo_interface_try_input
        lda STATE_INTERFACE_RESULT
        beq apollo_interface_get_input
        lda STATE_INTERFACE_CHAR
        rts

; Original Apollo term loop: local keyboard bytes go to the caller, incoming
; caller bytes go to the local display. The original underscore exit key is kept.
apollo_interface_term:
        jsr SERIAL_INIT
        lda #$ff
        sta STATE_ONLINE
        stz STATE_ABORT_FLAG

apollo_term_loop:
        jsr SERIAL_TRY_GET
        bcc apollo_term_keyboard
        jsr apollo_translate_input
        pha
        lda STATE_REMOTE_ONLY
        bne apollo_term_remote_received
        pla
        jsr X16_CHROUT
        jmp apollo_term_loop

apollo_term_remote_received:
        pla
        jmp apollo_term_loop

apollo_term_keyboard:
        jsr X16_GETIN
        beq apollo_term_loop
        cmp #$5f
        beq apollo_term_exit
        jsr apollo_translate_output
        jsr SERIAL_PUT
        jmp apollo_term_loop

apollo_term_exit:
        stz STATE_ONLINE
        stz STATE_CARRIER
        lda #$01
        sta STATE_ABORT_FLAG
        stz STATE_INTERFACE_RESULT
        clc
        rts

; modem_in: caller data only, without falling back to the local keyboard.
apollo_interface_modem_input:
        jsr SERIAL_TRY_GET
        bcc apollo_input_empty
        jsr apollo_translate_input
        jmp apollo_input_ready

; modem_out: send the shared character without local echo.
apollo_interface_modem_output:
        lda STATE_INTERFACE_CHAR
        jsr apollo_translate_output
        sta apollo_char_temp
        lda STATE_ONLINE
        bne apollo_modem_output_send_only
        jmp apollo_output_done
apollo_modem_output_send_only:
        lda apollo_char_temp
        jsr SERIAL_PUT
        stz STATE_INTERFACE_RESULT
        clc
        rts

; Apollo's PETSCII/ASCII case conversion. ANSI mode preserves printable bytes;
; the full color/escape mapping is retained for the subsequent interface pass.
apollo_translate_output:
        ldx STATE_TERMINAL_MODE
        cpx #$01
        bne apollo_translate_output_done
        cmp #$41
        bcc apollo_translate_output_lower
        cmp #$5b
        bcs apollo_translate_output_lower
        clc
        adc #$20
        rts
apollo_translate_output_lower:
        cmp #$61
        bcc apollo_translate_output_done
        cmp #$7b
        bcs apollo_translate_output_done
        sec
        sbc #$20
apollo_translate_output_done:
        rts

apollo_translate_input:
        ldx STATE_TERMINAL_MODE
        cpx #$01
        bne apollo_translate_input_done
        cmp #$41
        bcc apollo_translate_input_lower
        cmp #$5b
        bcs apollo_translate_input_lower
        clc
        adc #$20
        rts
apollo_translate_input_lower:
        cmp #$61
        bcc apollo_translate_input_shifted
        cmp #$7b
        bcs apollo_translate_input_shifted
        sec
        sbc #$20
        rts
apollo_translate_input_shifted:
        cmp #$08
        bne apollo_translate_input_done
        lda #$14
apollo_translate_input_done:
        rts

apollo_char_temp:
        .byte $00

.cerror * > $C000, "Apollo CX16 terminal interface exceeds RAM bank 1"
