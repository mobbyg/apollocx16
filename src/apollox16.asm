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
msgptr     = $06
line_count = $08
message_number = $09
input_limit = $0a
handle     = $2100
linebuf    = $2140
subjectbuf = $21a0
stamp_year = $21b0
stamp_month = $21b1
stamp_day = $21b2
stamp_hour = $21b3
stamp_minute = $21b4
stamp_second = $21b5
decimal_value = $21b6
decimal_tens = $21b7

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
        stz message_number
        cli
        jsr clear_screen
        lda #<banner
        ldy #>banner
        jsr print_string
        lda #<ask_handle
        ldy #>ask_handle
        jsr print_string
        lda #$20          ; handle storage is 32 bytes before linebuf
        sta input_limit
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
        jsr compose_message
        lda line_count
        beq main_menu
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

; Apollo-style message entry: subject plus up to 44 80-column lines.
; A blank body line ends the message.
compose_message:
        stz line_count
        lda #<subject_prompt
        ldy #>subject_prompt
        jsr print_string
        lda #$14          ; Apollo subjects are limited to 20 characters
        sta input_limit
        lda #<subjectbuf
        ldy #>subjectbuf
        jsr read_line
        lda subjectbuf
        beq compose_cancel
        lda #<message_buffer
        sta msgptr
        lda #>message_buffer
        sta msgptr+1
compose_next_line:
        lda #$50          ; body lines may use the full 80 columns
        sta input_limit
        lda #<post_prompt
        ldy #>post_prompt
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        lda linebuf
        beq compose_done
        ldy #$00
compose_copy_line:
        lda linebuf,y
        beq compose_line_end
        sta (msgptr)
        jsr advance_msgptr
        iny
        bra compose_copy_line
compose_line_end:
        lda #$0d
        sta (msgptr)
        jsr advance_msgptr
        lda #$0a
        sta (msgptr)
        jsr advance_msgptr
        inc line_count
        lda line_count
        cmp #$2c          ; original Apollo editor permits 44 lines
        bcc compose_next_line
compose_done:
        lda #$00
        sta (msgptr)
        rts
compose_cancel:
        stz line_count
        rts

advance_msgptr:
        inc msgptr
        bne advance_msgptr_done
        inc msgptr+1
advance_msgptr_done:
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
        cpx input_limit   ; buffer-specific limit prevents adjacent-data overwrite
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
        ldy #$00          ; secondary address 0 opens the file for input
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

; Write zero-terminated string at A/Y to the currently selected output channel.
write_file_zstring:
        sta ptr
        sty ptr+1
        ldy #$00
write_file_zstring_loop:
        lda (ptr),y
        beq write_file_zstring_done
        jsr CHROUT
        jsr READST
        and #$01
        bne write_file_zstring_error
        iny
        bne write_file_zstring_loop
        inc ptr+1
        bra write_file_zstring_loop
write_file_zstring_done:
        clc
        rts
write_file_zstring_error:
        sec
        rts

write_file_crlf:
        lda #$0d
        jsr CHROUT
        jsr READST
        and #$01
        bne write_file_crlf_error
        lda #$0a
        jsr CHROUT
        jsr READST
        and #$01
        bne write_file_crlf_error
        clc
        rts
write_file_crlf_error:
        sec
        rts

; X16 RTC timestamp. clock_get_date_time returns binary fields in r0-r2.
write_timestamp:
        jsr $ff50
        lda $02
        sta stamp_year
        lda $03
        sta stamp_month
        lda $04
        sta stamp_day
        lda $05
        sta stamp_hour
        lda $06
        sta stamp_minute
        lda $07
        sta stamp_second
        lda #<record_date
        ldy #>record_date
        jsr write_file_zstring
        bcs write_timestamp_error
        lda stamp_year
        cmp #100
        bcc write_timestamp_year
        sec
        sbc #100
write_timestamp_year:
        jsr write_two_digits
        bcs write_timestamp_error
        lda #'-'
        jsr write_file_char
        bcs write_timestamp_error
        lda stamp_month
        jsr write_two_digits
        bcs write_timestamp_error
        lda #'-'
        jsr write_file_char
        bcs write_timestamp_error
        lda stamp_day
        jsr write_two_digits
        bcs write_timestamp_error
        lda #<record_time
        ldy #>record_time
        jsr write_file_zstring
        bcs write_timestamp_error
        lda stamp_hour
        jsr write_two_digits
        bcs write_timestamp_error
        lda #':'
        jsr write_file_char
        bcs write_timestamp_error
        lda stamp_minute
        jsr write_two_digits
        bcs write_timestamp_error
        lda #':'
        jsr write_file_char
        bcs write_timestamp_error
        lda stamp_second
        jsr write_two_digits
        bcs write_timestamp_error
        jsr write_file_crlf
        rts
write_timestamp_error:
        sec
        rts

; A=0..99; write exactly two decimal digits.
write_two_digits:
        sta decimal_value
        stz decimal_tens
write_two_digits_loop:
        lda decimal_value
        cmp #10
        bcc write_two_digits_emit
        sec
        sbc #10
        sta decimal_value
        inc decimal_tens
        bra write_two_digits_loop
write_two_digits_emit:
        lda decimal_tens
        clc
        adc #'0'
        jsr write_file_char
        bcs write_two_digits_error
        lda decimal_value
        clc
        adc #'0'
        jsr write_file_char
        rts
write_two_digits_error:
        sec
        rts

; Write one character in A and return carry on I/O error.
write_file_char:
        jsr CHROUT
        jsr READST
        and #$01
        beq write_file_char_ok
        sec
        rts
write_file_char_ok:
        clc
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
        ldy #$01          ; secondary address 1 opens the file for output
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
        ldy #$01          ; secondary address 1 opens the file for output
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
        ; Separate records, including older one-line posts, cleanly.
        jsr write_file_crlf
        bcs save_write_error
        ; Store a readable record header before the body.
        lda #<record_subject
        ldy #>record_subject
        jsr write_file_zstring
        bcs save_write_error
        lda #<subjectbuf
        ldy #>subjectbuf
        jsr write_file_zstring
        bcs save_write_error
        jsr write_file_crlf
        bcs save_write_error
        lda #<record_from
        ldy #>record_from
        jsr write_file_zstring
        bcs save_write_error
        lda #<handle
        ldy #>handle
        jsr write_file_zstring
        bcs save_write_error
        jsr write_file_crlf
        bcs save_write_error
        jsr write_file_crlf
        bcs save_write_error
        jsr write_timestamp
        bcs save_write_error
        lda #<message_buffer
        sta msgptr
        lda #>message_buffer
        sta msgptr+1
write_body:
        ldy #$00
        lda (msgptr),y
        beq write_eol
        jsr CHROUT
        jsr READST
        and #$01          ; bit 0 = write timeout
        bne save_write_error
        jsr advance_msgptr
        bra write_body
write_eol:
        jsr write_file_crlf
        bcs save_write_error
        lda #<record_separator
        ldy #>record_separator
        jsr write_file_zstring
        bcs save_write_error
        jsr write_file_crlf
        bcs save_write_error
        inc message_number
        jsr CLRCHN
        lda #$02
        jsr CLOSE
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
subject_prompt:
        .byte $0d,$0a
        .text "sUBJ: "
        .byte 0
post_prompt:
        .byte $0d,$0a
        .text "> "
        .byte 0
record_subject:
        .text "sUBJECT: "
        .byte 0
record_from:
        .text "fROM: "
        .byte 0
record_separator:
        .text "----------------------------------------"
        .byte 0
record_date:
        .text "dATE: "
        .byte 0
record_time:
        .text "  tIME: "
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
file_read_error:
        .text "FILE MISSING OR READ ERROR."
        .byte $0d,$0a
        .byte 0
goodbye:
        .byte $0d,$0a
        .text "tHANKS FOR CALLING aPOLLO. gOODBYE."
        .byte $0d,$0a
        .byte 0
message_buffer = $2200

msg_filename:
        .text "bbsmsg.txt"
MSGNAME_LEN = *-msg_filename
msg_append_name:
        .text "bbsmsg.txt,s,a"
MSGAPPEND_LEN = *-msg_append_name
msg_create_name:
        .text "bbsmsg.txt,s,w"
MSGCREATE_LEN = *-msg_create_name
