; ApolloCX16 bank 3 data service.
; Bank 3 layout: message index $A100-$A4FF, receive $A500-$A5FF,
; base buffer $A600-$A7D7, transmit $A800-$A8FF, utility $A900-$A9FF.
; Invoke through apollo_bank_call with A=APOLLO_DATA_BANK.
; STATE_DATA_COMMAND: 1=read byte, 2=write byte.
; STATE_DATA_POINTER: absolute address in $A100-$A9FF.
; STATE_DATA_VALUE: byte to write. Read returns byte in A.
; Errors return A=$FF with carry set.

.include "memory.inc"

* = APOLLO_DATA_ENTRY

lbl_apollo_data_entry:
        lda STATE_DATA_COMMAND
        cmp #$01
        beq apollo_data_read
        cmp #$02
        beq apollo_data_write
        cmp #$03
        beq apollo_data_to_stage
        cmp #$04
        beq apollo_data_from_stage
        jmp apollo_data_error

apollo_data_read:
        jsr apollo_data_prepare
        bcc apollo_data_read_ready
        jmp apollo_data_error
apollo_data_read_ready:
        ldy #$00
        lda (APOLLO_ZP_PTR),y
        pha
        jsr apollo_data_restore_zp
        pla
        clc
        rts

apollo_data_write:
        jsr apollo_data_prepare
        bcc apollo_data_write_ready
        jmp apollo_data_error
apollo_data_write_ready:
        ldy #$00
        lda STATE_DATA_VALUE
        sta (APOLLO_ZP_PTR),y
        jsr apollo_data_restore_zp
        lda #$00
        clc
        rts

; Copy bank 3 data to the fixed 256-byte staging page at $0680.
apollo_data_to_stage:
        jsr apollo_data_prepare_page
        bcc apollo_data_to_stage_ready
        jmp apollo_data_error
apollo_data_to_stage_ready:
        ldy #$00
apollo_data_to_stage_loop:
        lda (APOLLO_ZP_PTR),y
        sta (APOLLO_ZP_STAGE_PTR),y
        iny
        cpy STATE_DATA_LENGTH
        bne apollo_data_to_stage_loop
        jsr apollo_data_restore_zp
        lda #$00
        clc
        rts

; Copy the fixed staging page at $0680 into bank 3.
apollo_data_from_stage:
        jsr apollo_data_prepare_page
        bcc apollo_data_from_stage_ready
        jmp apollo_data_error
apollo_data_from_stage_ready:
        ldy #$00
apollo_data_from_stage_loop:
        lda (APOLLO_ZP_STAGE_PTR),y
        sta (APOLLO_ZP_PTR),y
        iny
        cpy STATE_DATA_LENGTH
        bne apollo_data_from_stage_loop
        jsr apollo_data_restore_zp
        lda #$00
        clc
        rts

; Validate the address, preserve the BASIC-owned zero-page bytes, and
; install the two transient pointers used by the banked service.
apollo_data_prepare:
        lda STATE_DATA_POINTER+1
        cmp #$A1
        bcc apollo_data_pointer_bad
        cmp #$AA
        bcs apollo_data_pointer_bad
        lda APOLLO_ZP_PTR
        sta STATE_DATA_ZP_SAVE
        lda APOLLO_ZP_PTR+1
        sta STATE_DATA_ZP_SAVE+1
        lda APOLLO_ZP_STAGE_PTR
        sta STATE_DATA_ZP_SAVE+2
        lda APOLLO_ZP_STAGE_PTR+1
        sta STATE_DATA_ZP_SAVE+3
        lda STATE_DATA_POINTER
        sta APOLLO_ZP_PTR
        lda STATE_DATA_POINTER+1
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_DATA_STAGE
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_DATA_STAGE
        sta APOLLO_ZP_STAGE_PTR+1
        clc
        rts

apollo_data_prepare_page:
        lda STATE_DATA_POINTER
        bne apollo_data_pointer_bad
        lda STATE_DATA_POINTER+1
        cmp #$AA
        bcs apollo_data_pointer_bad
        jmp apollo_data_prepare

apollo_data_restore_zp:
        lda STATE_DATA_ZP_SAVE
        sta APOLLO_ZP_PTR
        lda STATE_DATA_ZP_SAVE+1
        sta APOLLO_ZP_PTR+1
        lda STATE_DATA_ZP_SAVE+2
        sta APOLLO_ZP_STAGE_PTR
        lda STATE_DATA_ZP_SAVE+3
        sta APOLLO_ZP_STAGE_PTR+1
        rts

apollo_data_pointer_bad:
        sec
        rts

apollo_data_error:
        lda #$FF
        sec
        rts

.cerror * > APOLLO_DATA_MESSAGE_INDEX, "Apollo data service exceeds $A000-$A0FF"

* = APOLLO_DATA_MESSAGE_INDEX
apollo_message_index:
        .fill $0400, 0

* = APOLLO_DATA_RX_BUFFER
apollo_receive_buffer:
        .fill $0100, 0

* = APOLLO_DATA_BASE_BUFFER
apollo_base_buffer:
        .fill $01D8, 0

* = APOLLO_DATA_TX_BUFFER
apollo_transmit_buffer:
        .fill $0100, 0

* = APOLLO_DATA_UTILITY
apollo_utility_buffer:
        .fill $0100, 0
lbl_apollo_data_end:

.cerror lbl_apollo_data_end != APOLLO_DATA_END, "Apollo data bank layout must end at $AA00"
