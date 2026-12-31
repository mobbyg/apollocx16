; ApolloCX16 fixed-RAM bank-call gateway.
;
; Calling convention:
;   A = user RAM bank to call (1..255; bank zero is reserved)
;   JSR apollo_bank_call
;   The selected bank must contain a module entry at $A000.
;   The module returns with RTS.
;
; On success, A/X/Y and processor flags are returned unchanged from the
; banked module. The previous RAM bank is restored automatically.
;
; Nested calls are supported to APOLLO_MAX_BANK_DEPTH. The gateway itself
; and its bookkeeping state remain in fixed RAM. IRQ handlers must remain
; fixed-RAM resident and must never call this gateway.
;
; The gateway uses the stack only for preserving the module's return
; registers/status; the saved-bank stack is held in the fixed state block.
; This avoids executing a return instruction from a bank that has just
; been switched out.

.include "memory.inc"

* = APOLLO_GATEWAY

apollo_bank_call:
        cmp #$00
        beq apollo_bank_call_error
        ldx STATE_BANK_DEPTH
        cpx #APOLLO_MAX_BANK_DEPTH
        bcs apollo_bank_call_error

        sta STATE_BANK_TARGETS,x
        lda X16_RAM_BANK
        sta STATE_BANK_SAVED,x
        inc STATE_BANK_DEPTH

        lda STATE_BANK_TARGETS,x
        sta X16_RAM_BANK
        jsr APOLLO_BANK_ENTRY

        ; Preserve the banked routine's complete return state while
        ; restoring the caller's RAM bank.
        php
        pha
        phx
        ldx STATE_BANK_DEPTH
        dex
        stx STATE_BANK_DEPTH
        lda STATE_BANK_SAVED,x
        sta X16_RAM_BANK
        plx
        pla
        plp
        rts

apollo_bank_call_error:
        lda #$FF
        sec
        rts

.cerror * > APOLLO_DATA_READ_API_ADDR, "Apollo bank gateway overlaps fixed API stubs"

* = APOLLO_DATA_READ_API

; BASIC-facing read API. POKE the absolute data pointer into STATE_DATA_POINTER,
; then SYS APOLLO_DATA_READ_API. The result is stored in STATE_DATA_VALUE.
apollo_data_read_api:
        lda #$01
        sta STATE_DATA_COMMAND
        lda #APOLLO_DATA_BANK
        jsr apollo_bank_call
        sta STATE_DATA_VALUE
        rts

* = APOLLO_DATA_WRITE_API_ADDR

; BASIC-facing write API. POKE pointer and value into the shared state block,
; then SYS APOLLO_DATA_WRITE_API.
apollo_data_write_api:
        lda #$02
        sta STATE_DATA_COMMAND
        lda #APOLLO_DATA_BANK
        jsr apollo_bank_call
        rts

* = APOLLO_CALL_INTERFACE_ADDR

; Fixed BASIC/assembly entry stubs for the main modules.
apollo_call_interface:
        lda #APOLLO_INTERFACE_BANK
        jmp apollo_bank_call

* = APOLLO_CALL_PUNTER_ADDR
apollo_call_punter:
        lda #APOLLO_PUNTER_BANK
        jmp apollo_bank_call

* = APOLLO_DATA_TO_STAGE_API_ADDR

; Copy one page (or STATE_DATA_LENGTH bytes) from bank 3 to $0680.
; A length of zero means 256 bytes.
apollo_data_to_stage_api:
        lda #$03
        sta STATE_DATA_COMMAND
        lda #APOLLO_DATA_BANK
        jsr apollo_bank_call
        rts

* = APOLLO_DATA_FROM_STAGE_API_ADDR

; Copy $0680 to bank 3. Pointer must be page aligned.
; A length of zero means 256 bytes.
apollo_data_from_stage_api:
        lda #$04
        sta STATE_DATA_COMMAND
        lda #APOLLO_DATA_BANK
        jsr apollo_bank_call
        rts

.cerror * > APOLLO_GATEWAY_END, "Apollo gateway and API stubs exceed $0400-$04FF"
