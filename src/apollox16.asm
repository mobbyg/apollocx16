; Apollo X16 - compact native 65C02 BBS
; UART1: TL16C2550 at $9FE0 (emulator fork), 115200 8N1.
; Local keyboard and VERA text console are also supported.
; Build: make

UART       = $9fe0
RBR_THR    = UART
IER_DLM    = UART+1
FCR        = UART+2
LCR        = UART+3
MCR        = UART+4
UART_LSR        = UART+5
GETIN      = $ffe4
CHROUT     = $ffd2
SETLFS     = $ffba
SETNAM     = $ffbd
OPEN       = $ffc0
CLOSE      = $ffc3
CHKIN      = $ffc6
CHKOUT     = $ffc9
CLRCHN     = $ffcc
CHRIN      = $ffcf
READST     = $ffb7

ptr        = $02
idx        = $04
key        = $05
handle     = $2100
linebuf    = $2140

* = $0801
        .word basic_end
        .word 10
        .byte $9e
        .text "2061"
        .byte 0
basic_end:
        .word 0

* = $080d
start:
        sei
        jsr uart_init
        cli
        jsr clear_screen
        lda #<banner
        ldy #>banner
        jsr print_string
        lda #<ask_handle
        ldy #>ask_handle
        jsr print_string
        lda #<handle
        ldy #>handle
        jsr read_line
        jsr show_menu

main_menu:
        lda #<menu_text
        ldy #>menu_text
        jsr print_string
        jsr get_key_blocking
        cmp #'1'
        beq menu_read
        cmp #'2'
        beq menu_post
        cmp #'3'
        beq menu_bye
        cmp #'Q'
        beq menu_bye
        cmp #'q'
        beq menu_bye
        bra main_menu

menu_read:
        jsr read_messages
        bra main_menu

menu_post:
        lda #<post_prompt
        ldy #>post_prompt
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        jsr append_message
        bra main_menu

menu_bye:
        lda #<goodbye
        ldy #>goodbye
        jsr print_string
        jmp start

; Standard 1.8432 MHz UART clock: divisor 1 = 115200 baud, 8N1.
uart_init:
        stz IER_DLM
        lda #$80
        sta LCR
        lda #$01
        sta RBR_THR
        stz IER_DLM
        lda #$03
        sta LCR
        lda #$07
        sta FCR
        lda #$03
        sta MCR
        rts

clear_screen:
        lda #$0e          ; PETSCII: switch to lowercase/uppercase character set
        jsr CHROUT
        lda #$93          ; clear screen
        jsr CHROUT
        rts

; A=low byte, Y=high byte of zero-terminated string.
print_string:
        sta ptr
        sty ptr+1
        ldy #$00
print_next:
        lda (ptr),y
        beq print_done
        phy
        jsr put_char
        ply
        iny
        bne print_next
        inc ptr+1
        bra print_next
print_done:
        rts

; Output a character to local screen and UART1.
put_char:
        pha
        ldx #$ff
uart_wait_tx:
        lda UART_LSR
        and #$20
        bne uart_tx_ready
        dex
        bne uart_wait_tx
        bra local_output
uart_tx_ready:
        pla
        sta RBR_THR
        pha
local_output:
        pla
        jsr CHROUT
        rts

; Return one character in A, zero if neither input has data.
get_key:
        jsr GETIN
        bne key_ready
        lda UART_LSR
        and #$01
        beq key_none
        lda RBR_THR
key_ready:
        rts
key_none:
        lda #$00
        rts

get_key_blocking:
        jsr get_key
        beq get_key_blocking
        rts

; Read a line into the pointer supplied in A/Y. CR ends the line.
read_line:
        sta ptr
        sty ptr+1
        stz idx
read_wait:
        jsr get_key
        beq read_wait
        cmp #$0a
        beq read_wait
        cmp #$0d
        beq read_done
        cmp #$08
        beq read_backspace
        cmp #$14
        beq read_backspace
        cmp #$7f
        beq read_backspace
        ldx idx
        cpx #$3e
        bcs read_wait
        sta key
        ldy idx
        sta (ptr),y
        inc idx
        lda key
        jsr put_char
        bra read_wait
read_backspace:
        lda idx
        beq read_wait
        dec idx
        lda #$08
        jsr put_char
        lda #' '
        jsr put_char
        lda #$08
        jsr put_char
        bra read_wait
read_done:
        ldy idx
        lda #$00
        sta (ptr),y
        lda #$0d
        jsr put_char
        lda #$0a
        jsr put_char
        rts

show_menu:
        lda #<welcome
        ldy #>welcome
        jsr print_string
        lda #<handle
        ldy #>handle
        jsr print_string
        lda #<crlf
        ldy #>crlf
        jsr print_string
        rts

read_messages:
        lda #<reading
        ldy #>reading
        jsr print_string
        lda #MSGNAME_LEN
        ldx #<msg_filename
        ldy #>msg_filename
        jsr SETNAM
        lda #$02          ; logical file 2 (avoid X16 magic channels 0/1)
        ldx #$08
        ldy #$02
        jsr SETLFS
        jsr OPEN
        bcs no_messages
        ldx #$02
        jsr CHKIN
        bcs read_channel_error
read_file_loop:
        jsr CHRIN
        pha
        jsr READST
        sta key           ; preserve the single status result
        lda key
        and #$40          ; X16 reports EOF with the final byte
        bne read_file_last_byte
        lda key
        and #$02          ; timeout without EOF is a read error
        bne read_file_error
        pla
        jsr put_char
        bra read_file_loop
read_file_last_byte:
        pla
        jsr put_char
        bra read_file_end
read_file_error:
        pla
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        lda #<file_read_error
        ldy #>file_read_error
        jsr print_string
        rts
read_file_end:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        lda #<read_done_text
        ldy #>read_done_text
        jsr print_string
        rts
read_channel_error:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        lda #<file_read_error
        ldy #>file_read_error
        jsr print_string
        rts
no_messages:
        lda #<empty_board
        ldy #>empty_board
        jsr print_string
        rts

append_message:
        lda #<saving
        ldy #>saving
        jsr print_string
        lda #MSGAPPEND_LEN
        ldx #<msg_append_name
        ldy #>msg_append_name
        jsr SETNAM
        lda #$02          ; logical file 2 (avoid X16 magic channels 0/1)
        ldx #$08
        ldy #$02
        jsr SETLFS
        jsr OPEN
        bcc save_open_ok
        ; The first post has no file to append to yet.  Create it in
        ; write mode; this cannot overwrite an existing file.
        lda #MSGCREATE_LEN
        ldx #<msg_create_name
        ldy #>msg_create_name
        jsr SETNAM
        lda #$02
        ldx #$08
        ldy #$02
        jsr SETLFS
        jsr OPEN
        bcc save_created_ok
        jmp save_open_failed
save_created_ok:
save_open_ok:
        ldx #$02
        jsr CHKOUT
        bcc save_channel_ok
        jmp save_channel_error
save_channel_ok:
        ldy #$00
write_handle:
        lda handle,y
        beq write_separator
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        iny
        bra write_handle
write_separator:
        lda #':'
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        lda #' '
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        ldy #$00
write_body:
        lda linebuf,y
        beq write_eol
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        iny
        bra write_body
write_eol:
        lda #$0d
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        lda #$0a
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        ; CMDR-DOS reports some disk errors only on its status channel.
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        jsr check_dos_status
        bcc save_status_ok
        jmp save_dos_failed
save_status_ok:
        lda #<saved
        ldy #>saved
        jsr print_string
        rts
save_write_error:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        jmp save_write_failed
save_channel_error:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        jmp save_channel_failed
save_open_failed:
        lda #<open_error
        ldy #>open_error
        jsr print_string
        rts
save_channel_failed:
        lda #<channel_error
        ldy #>channel_error
        jsr print_string
        rts
save_write_failed:
        lda #<write_error
        ldy #>write_error
        jsr print_string
        rts
save_dos_failed:
        lda #<dos_error
        ldy #>dos_error
        jsr print_string
        rts

; Read the CMDR-DOS status channel after closing a file.
; A non-zero DOS error code is returned as carry set.
check_dos_status:
        lda #$00
        ldx #$00
        ldy #$00
        jsr SETNAM
        lda #$0f
        ldx #$08
        ldy #$0f
        jsr SETLFS
        jsr OPEN
        bcs dos_status_error
        ldx #$0f
        jsr CHKIN
        bcs dos_status_close_error
        ; CMDR-DOS status arrives as ASCII, e.g. "00, OK,00,00".
        jsr CHRIN
        cmp #'0'
        bne dos_status_bad
        jsr CHRIN
        cmp #'0'
        bne dos_status_bad
        ; Drain the remaining status text and trailing fields.
dos_status_drain:
        jsr CHRIN
        cmp #$0d
        bne dos_status_drain
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
        clc
        rts
dos_status_bad:
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
dos_status_error:
        sec
        rts
dos_status_close_error:
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
        sec
        rts

banner:
        .byte $0d,$0a
        .text "********************************"
        .byte $0d,$0a
        .text "*          apollo bbs          *"
        .byte $0d,$0a
        .text "*    commander x16 edition     *"
        .byte $0d,$0a
        .text "********************************"
        .byte $0d,$0a,$0d,$0a
        .text "a SMALL BOARD FOR THE x16. oRIGINAL aPOLLO SPIRIT."
        .byte $0d,$0a,$0d,$0a
        .byte 0
ask_handle:
        .text "handle: "
        .byte 0
welcome:
        .byte $0d,$0a
        .text "wELCOME, "
        .byte 0
crlf:
        .byte $0d,$0a
        .byte 0
menu_text:
        .byte $0d,$0a
        .text "  1. rEAD MESSAGES"
        .byte $0d,$0a
        .text "  2. pOST A MESSAGE"
        .byte $0d,$0a
        .text "  3. lOG OFF"
        .byte $0d,$0a,$0d,$0a
        .text "sELECTION: "
        .byte 0
post_prompt:
        .byte $0d,$0a
        .text "mESSAGE (MAX 62 CHARS): "
        .byte 0
reading:
        .byte $0d,$0a
        .text "--- message board ---"
        .byte $0d,$0a
        .byte 0
empty_board:
        .text "nO MESSAGES YET. bE THE FIRST TO POST!"
        .byte $0d,$0a
        .byte 0
read_done_text:
        .byte $0d,$0a
        .text "--- end ---"
        .byte $0d,$0a
        .byte 0
saving:
        .text "sAVING... "
        .byte 0
saved:
        .text "pOSTED."
        .byte $0d,$0a
        .byte 0
open_error:
        .text "dOS FILE OPEN FAILED."
        .byte $0d,$0a
        .byte 0
channel_error:
        .text "dOS OUTPUT CHANNEL FAILED."
        .byte $0d,$0a
        .byte 0
write_error:
        .text "dOS FILE WRITE FAILED."
        .byte $0d,$0a
        .byte 0
dos_error:
        .text "dOS CLOSE STATUS FAILED."
        .byte $0d,$0a
        .byte 0
file_read_error:
        .text "FILE MISSING OR READ ERROR."
        .byte $0d,$0a
        .byte 0
goodbye:
        .byte $0d,$0a
        .text "tHANKS FOR CALLING aPOLLO. gOODBYE."
        .byte $0d,$0a
        .byte 0
msg_filename:
        .text "bbsmsg.txt"
MSGNAME_LEN = *-msg_filename
msg_append_name:
        .text "bbsmsg.txt,s,a"
MSGAPPEND_LEN = *-msg_append_name
msg_create_name:
        .text "bbsmsg.txt,s,w"
MSGCREATE_LEN = *-msg_create_name
