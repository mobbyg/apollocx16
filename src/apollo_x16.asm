; Apollo X16 - native 65C02 UART BBS
; Runs entirely in machine code. BASIC is used only for the one-line SYS launcher.
; UART1 is the TL16C2550 in the user's X16 emulator fork at $9FE0.

        .cpu "65c02"

        * = $0801
        .word basic_end
        .word 10
        .byte $9e
        .text "2061"
        .byte 0
basic_end:
        .word 0

        * = $080d

UART_DATA = $9fe0
UART_IER  = $9fe1
UART_FCR  = $9fe2
UART_LCR  = $9fe3
UART_MCR  = $9fe4
UART_LSR  = $9fe5

        jmp start

; ----------------------------------------------------------------------
; Startup and session
; ----------------------------------------------------------------------
start:
        sei
        cld
        jsr uart_init
        cli
        lda #<banner
        ldy #>banner
        jsr puts
login:
        lda #<name_prompt
        ldy #>name_prompt
        jsr puts
        jsr read_line
        lda line_buffer
        beq login
        lda #<welcome
        ldy #>welcome
        jsr puts
        lda #<line_buffer
        ldy #>line_buffer
        jsr puts
        lda #<crlf
        ldy #>crlf
        jsr puts

main_menu:
        lda #<menu_text
        ldy #>menu_text
        jsr puts
        jsr read_line
        lda line_buffer
        cmp #'1'
        beq read_messages
        cmp #'2'
        beq post_message
        cmp #'3'
        beq logoff
        cmp #'S'
        beq sysop_menu
        cmp #'s'
        beq sysop_menu
        lda #<invalid
        ldy #>invalid
        jsr puts
        bra main_menu

read_messages:
        lda #<messages_title
        ldy #>messages_title
        jsr puts
        ldx #0
read_loop:
        stx slot_idx
        txa
        asl
        asl
        asl
        asl
        asl
        asl
        clc
        adc #<messages
        sta ptr
        lda #>messages
        adc #0
        sta ptr+1
        ldy #0
        lda (ptr),y
        beq read_next
        lda #<message_prefix
        ldy #>message_prefix
        jsr puts
        ldy #0
print_message:
        lda (ptr),y
        beq read_next
        jsr putchar
        iny
        cpy #64
        bne print_message
read_next:
        ldx slot_idx
        inx
        cpx #4
        bne read_loop
        lda #<crlf
        ldy #>crlf
        jsr puts
        bra main_menu

post_message:
        lda #<post_prompt
        ldy #>post_prompt
        jsr puts
        jsr read_line
        lda line_buffer
        beq main_menu
        ldx next_slot
        txa
        asl
        asl
        asl
        asl
        asl
        asl
        clc
        adc #<messages
        sta ptr
        lda #>messages
        adc #0
        sta ptr+1
        ldy #0
copy_message:
        lda line_buffer,y
        sta (ptr),y
        beq post_saved
        iny
        cpy #63
        bne copy_message
        lda #0
        sta (ptr),y
post_saved:
        inc next_slot
        lda next_slot
        and #3
        sta next_slot
        lda #<posted
        ldy #>posted
        jsr puts
        bra main_menu

sysop_menu:
        lda #<sysop_text
        ldy #>sysop_text
        jsr puts
        jsr read_line
        lda line_buffer
        cmp #'C'
        beq clear_messages
        cmp #'c'
        beq clear_messages
        cmp #'R'
        beq main_menu
        cmp #'r'
        beq main_menu
        lda #<invalid
        ldy #>invalid
        jsr puts
        bra sysop_menu

clear_messages:
        ldx #0
        lda #0
clear_loop:
        sta messages,x
        sta messages+$100,x
        inx
        bne clear_loop
        stz next_slot
        lda #<cleared
        ldy #>cleared
        jsr puts
        bra sysop_menu

logoff:
        lda #<goodbye
        ldy #>goodbye
        jsr puts
        jmp login

; ----------------------------------------------------------------------
; UART1: 8N1, divisor 1 (115200 baud with a 1.8432 MHz UART clock).
; The emulator backend must be configured for the matching modem speed.
; ----------------------------------------------------------------------
uart_init:
        lda #$00
        sta UART_IER
        lda #$80
        sta UART_LCR
        lda #$01
        sta UART_DATA
        lda #$00
        sta UART_IER
        lda #$03
        sta UART_LCR
        lda #$07
        sta UART_FCR
        lda #$03
        sta UART_MCR
        rts

putchar:
        pha
tx_wait:
        lda UART_LSR
        and #$20
        beq tx_wait
        pla
        sta UART_DATA
        rts

getchar:
rx_wait:
        lda UART_LSR
        and #$01
        beq rx_wait
        lda UART_DATA
        rts

puts:
        sta ptr
        sty ptr+1
        ldy #0
puts_loop:
        lda (ptr),y
        beq puts_done
        jsr putchar
        iny
        bne puts_loop
        inc ptr+1
        bra puts_loop
puts_done:
        rts

; Read a line, echo characters, support backspace, cap at 63 bytes.
read_line:
        ldx #0
read_key:
        jsr getchar
        cmp #$0a
        beq read_key
        cmp #$0d
        beq line_done
        cmp #$08
        beq erase_char
        cmp #$7f
        beq erase_char
        cpx #63
        bcs read_key
        sta line_buffer,x
        jsr putchar
        inx
        bra read_key
erase_char:
        cpx #0
        beq read_key
        dex
        lda #$08
        jsr putchar
        lda #' '
        jsr putchar
        lda #$08
        jsr putchar
        bra read_key
line_done:
        lda #0
        sta line_buffer,x
        lda #<crlf
        ldy #>crlf
        jsr puts
        rts

; ----------------------------------------------------------------------
; State and text
; ----------------------------------------------------------------------
ptr:            .word 0
slot_idx:       .byte 0
next_slot:      .byte 0
line_buffer:    .fill 64,0

banner:         .byte 13,10
                .text "********************************"
                .byte 13,10
                .text "*       APOLLO X16 BBS         *"
                .byte 13,10
                .text "*    NATIVE COMMANDER X16      *"
                .byte 13,10
                .text "********************************"
                .byte 13,10,13,10,0
name_prompt:    .text "HANDLE: ",0
welcome:        .text "WELCOME, ",0
menu_text:      .byte 13,10
                .text "1) READ MESSAGES"
                .byte 13,10
                .text "2) POST MESSAGE"
                .byte 13,10
                .text "3) LOG OFF"
                .byte 13,10
                .text "S) SYSOP"
                .byte 13,10
                .text "COMMAND: ",0
invalid:        .byte 13,10
                .text "INVALID COMMAND."
                .byte 13,10,0
messages_title: .byte 13,10
                .text "--- MESSAGE BOARD ---"
                .byte 13,10,0
message_prefix: .byte 13,10
                .text "> ",0
post_prompt:    .byte 13,10
                .text "MESSAGE (63 CHARS): ",0
posted:         .byte 13,10
                .text "MESSAGE STORED IN THIS SESSION."
                .byte 13,10,0
sysop_text:     .byte 13,10
                .text "SYSOP: C) CLEAR BOARD  R) RETURN"
                .byte 13,10
                .text "COMMAND: ",0
cleared:        .byte 13,10
                .text "BOARD CLEARED."
                .byte 13,10,0
goodbye:        .byte 13,10
                .text "THANK YOU FOR CALLING."
                .byte 13,10,0
crlf:           .byte 13,10,0

        .align 256
messages:
        .fill 256,0
