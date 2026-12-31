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

.include "cx16/memory.inc"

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

.cerror * > APOLLO_GATEWAY_END, "Apollo bank gateway exceeds $0400-$04FF"
