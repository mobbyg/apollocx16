; Self-contained Commander X16 Apollo bootstrap.
; Build after the CX16 module binaries. The resulting PRG is loaded at $2000,
; copies fixed-RAM modules, installs bank 1 and bank 3 images, then starts
; the UART console through the fixed gateway.
;
; Run with:
;   x16emu -uart1 ximodem -prg build/cx16-boot.prg -run

.cpu "65c02"
.include "memory.inc"

BOOT_LOAD = $2000

* = BOOT_LOAD

apollo_cx16_boot:
        ; Fixed-RAM services are always visible in RAM bank zero.
        lda #$00
        sta X16_RAM_BANK

        lda #<gateway_image
        sta APOLLO_ZP_PTR
        lda #>gateway_image
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_GATEWAY
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_GATEWAY
        sta APOLLO_ZP_STAGE_PTR+1
        lda #<(gateway_image_end-gateway_image)
        sta copy_count
        lda #>(gateway_image_end-gateway_image)
        sta copy_count+1
        jsr copy_bytes

        lda #<state_image
        sta APOLLO_ZP_PTR
        lda #>state_image
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_STATE
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_STATE
        sta APOLLO_ZP_STAGE_PTR+1
        lda #<(state_image_end-state_image)
        sta copy_count
        lda #>(state_image_end-state_image)
        sta copy_count+1
        jsr copy_bytes

        lda #<serial_image
        sta APOLLO_ZP_PTR
        lda #>serial_image
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_PLATFORM
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_PLATFORM
        sta APOLLO_ZP_STAGE_PTR+1
        lda #<(serial_image_end-serial_image)
        sta copy_count
        lda #>(serial_image_end-serial_image)
        sta copy_count+1
        jsr copy_bytes

        ; Install the interface at $A000 in user RAM bank 1.
        lda #APOLLO_INTERFACE_BANK
        sta X16_RAM_BANK
        lda #<interface_image
        sta APOLLO_ZP_PTR
        lda #>interface_image
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_BANK_ENTRY
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_BANK_ENTRY
        sta APOLLO_ZP_STAGE_PTR+1
        lda #<(interface_image_end-interface_image)
        sta copy_count
        lda #>(interface_image_end-interface_image)
        sta copy_count+1
        jsr copy_bytes

        ; Install the original Apollo Punter protocol in user RAM bank 2.
        lda #APOLLO_PUNTER_BANK
        sta X16_RAM_BANK
        lda #<punter_image
        sta APOLLO_ZP_PTR
        lda #>punter_image
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_BANK_ENTRY
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_BANK_ENTRY
        sta APOLLO_ZP_STAGE_PTR+1
        lda #<(punter_image_end-punter_image)
        sta copy_count
        lda #>(punter_image_end-punter_image)
        sta copy_count+1
        jsr copy_bytes

        ; Install Apollo's data services and buffers in bank 3.
        lda #APOLLO_DATA_BANK
        sta X16_RAM_BANK
        lda #<data_image
        sta APOLLO_ZP_PTR
        lda #>data_image
        sta APOLLO_ZP_PTR+1
        lda #<APOLLO_DATA_ENTRY
        sta APOLLO_ZP_STAGE_PTR
        lda #>APOLLO_DATA_ENTRY
        sta APOLLO_ZP_STAGE_PTR+1
        lda #<(data_image_end-data_image)
        sta copy_count
        lda #>(data_image_end-data_image)
        sta copy_count+1
        jsr copy_bytes

        ; Return to system RAM before calling the fixed bank gateway.
        lda #$00
        sta X16_RAM_BANK
        lda #$05
        sta STATE_INTERFACE_COMMAND
        jsr APOLLO_CALL_INTERFACE_ADDR
        rts

; Copy copy_count bytes from (APOLLO_ZP_PTR) to (APOLLO_ZP_STAGE_PTR).
; Both pointers advance independently across page boundaries.
copy_bytes:
        ldy #$00
copy_bytes_loop:
        lda (APOLLO_ZP_PTR),y
        sta (APOLLO_ZP_STAGE_PTR),y
        inc APOLLO_ZP_PTR
        bne copy_bytes_source_ready
        inc APOLLO_ZP_PTR+1
copy_bytes_source_ready:
        inc APOLLO_ZP_STAGE_PTR
        bne copy_bytes_destination_ready
        inc APOLLO_ZP_STAGE_PTR+1
copy_bytes_destination_ready:
        lda copy_count
        bne copy_bytes_decrement_low
        dec copy_count+1
copy_bytes_decrement_low:
        dec copy_count
        lda copy_count
        ora copy_count+1
        bne copy_bytes_loop
        rts

copy_count:
        .word 0

; Embedded module images. The lower RAM source addresses remain visible while
; the $A000-$BFFF window is switched between user banks.
gateway_image:
        .binary "../build/cx16-gateway.bin"
gateway_image_end:
state_image:
        .binary "../build/cx16-state.bin"
state_image_end:
serial_image:
        .binary "../build/cx16-serial.bin"
serial_image_end:
interface_image:
        .binary "../build/cx16-interface.bin"
interface_image_end:
punter_image:
        .binary "../build/cx16-punter.bin"
punter_image_end:
data_image:
        .binary "../build/cx16-data.bin"
data_image_end:

