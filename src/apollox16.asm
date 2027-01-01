; ApolloCX16 - native 65C02 BBS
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
idx        = $21e6
key        = $21e7
msgptr     = $06
line_count = $08
message_number = $21e0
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
decimal_hundreds = $21b8
editor_ptr = $10
editor_read_ptr = $12
editor_remaining = $14
edit_line_number = $15
case_mode = $16
editor_buffer = $4000
carry_buffer = $5000
carry_pending = $18
carry_len = $19
wrap_mode = $1a
wrap_split = $1b
file_mode = $21b9
cursor_active = $21e8
display_len = $21e9
display_ptr = $21ea
display_status = $21ec
; Keep file-scan and file-I/O state out of KERNAL scratch zero page.
; OPEN/CHRIN/READST may use zero-page locations while touching the SD card.
max_message = $21e1
scan_message = $21e2
selected_message = $21e3
digit_value = $21e4
file_char = $21e5
message_name = $21c0
dos_command = $21d0
dos_status = $21da
dos_status2 = $21db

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
        jsr display_start_screen
        lda #<ask_handle
        ldy #>ask_handle
        jsr print_string
        lda #$20          ; handle storage is 32 bytes before linebuf
        sta input_limit
        lda #<handle
        ldy #>handle
        jsr read_line
        jsr display_welcome_screen
        jsr scan_messages

main_menu:
        jsr display_main_menu
        jsr get_key_blocking
        cmp #'M'
        beq menu_messages
        cmp #'m'
        beq menu_messages
        cmp #'F'
        bne main_skip_file_upper
        jmp menu_files
main_skip_file_upper:
        cmp #'f'
        bne main_skip_file_lower
        jmp menu_files
main_skip_file_lower:
        cmp #'N'
        bne main_skip_news_upper
        jmp menu_news
main_skip_news_upper:
        cmp #'n'
        bne main_skip_news_lower
        jmp menu_news
main_skip_news_lower:
        cmp #'S'
        bne main_skip_sysop_upper
        jmp menu_sysop
main_skip_sysop_upper:
        cmp #'s'
        bne main_skip_sysop_lower
        jmp menu_sysop
main_skip_sysop_lower:
        cmp #'1'
        beq menu_read
        cmp #'2'
        beq menu_post
        cmp #'3'
        beq menu_delete
        cmp #'4'
        beq menu_legacy
        cmp #'G'
        beq menu_bye
        cmp #'g'
        beq menu_bye
        cmp #'5'
        beq menu_bye
        cmp #'Q'
        beq menu_bye
        cmp #'q'
        beq menu_bye
        jmp main_menu

menu_messages:
        jsr message_menu
        jmp main_menu

; These sections are display-only until their command handlers are added.
; Q always returns cleanly to the main menu.
menu_files:
        jsr display_file_menu
        jsr wait_menu_quit
        jmp main_menu
menu_news:
        jsr display_news_menu
        jsr wait_menu_quit
        jmp main_menu
menu_sysop:
        jsr display_sysop_menu
        jsr wait_menu_quit
        jmp main_menu

wait_menu_quit:
        jsr get_key_blocking
        cmp #'Q'
        beq wait_menu_quit_done
        cmp #'q'
        bne wait_menu_quit
wait_menu_quit_done:
        rts

menu_read:
        jsr read_messages
        jmp main_menu

menu_post:
        jsr compose_message
        lda line_count
        bne menu_post_has_message
        jmp main_menu
menu_post_has_message:
        jsr append_message
        jmp main_menu

menu_delete:
        jsr delete_message
        jmp main_menu

menu_legacy:
        jsr read_legacy_archive
        jmp main_menu

menu_bye:
        jsr display_goodbye_screen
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
        stz case_mode
        stz carry_pending
        lda #$01
        sta wrap_mode
        lda #<subject_prompt
        ldy #>subject_prompt
        jsr print_string
        lda #$14
        sta input_limit
        lda #<subjectbuf
        ldy #>subjectbuf
        jsr read_line
        lda subjectbuf
        bne compose_subject_ready
        jmp compose_cancel
compose_subject_ready:
        lda #<editor_buffer
        sta editor_ptr
        lda #>editor_buffer
        sta editor_ptr+1
        lda #<editor_help
        ldy #>editor_help
        jsr print_string
compose_next_line:
        lda #$50
        sta input_limit
        lda #<post_prompt
        ldy #>post_prompt
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        lda linebuf
        bne compose_line_nonempty
        jmp compose_done
compose_line_nonempty:
        cmp #'!'
        bne compose_store_line
        lda linebuf+1
        cmp #'S'
        bne compose_not_send
        jmp compose_done
compose_not_send:
        cmp #'A'
        bne compose_not_abort
        jmp compose_cancel
compose_not_abort:
        cmp #'L'
        bne compose_not_list
        jmp compose_list
compose_not_list:
        cmp #'E'
        bne compose_not_edit
        jmp compose_edit
compose_not_edit:
        cmp #'U'
        beq compose_uppercase
        cmp #'K'
        beq compose_lowercase
        cmp #'W'
        beq compose_toggle_wrap
        cmp #'C'
        beq compose_next_line
        bra compose_store_line
compose_uppercase:
        lda #$01
        sta case_mode
        bra compose_next_line
compose_lowercase:
        stz case_mode
        jmp compose_next_line
compose_toggle_wrap:
        lda wrap_mode
        eor #$01
        sta wrap_mode
        jmp compose_next_line
compose_store_line:
        ldy #$00
compose_store_line_loop:
        lda linebuf,y
        sta (editor_ptr),y
        beq compose_store_line_done
        iny
        bra compose_store_line_loop
compose_store_line_done:
        inc line_count
        clc
        lda editor_ptr
        adc #81
        sta editor_ptr
        lda editor_ptr+1
        adc #$00
        sta editor_ptr+1
        lda line_count
        cmp #$2c
        bcs compose_max_lines
        jmp compose_next_line
compose_max_lines:
        jmp compose_done

compose_list:
        lda #<editor_list_header
        ldy #>editor_list_header
        jsr print_string
        lda #<editor_buffer
        sta editor_read_ptr
        lda #>editor_buffer
        sta editor_read_ptr+1
        lda #$01
        sta edit_line_number
compose_list_loop:
        lda edit_line_number
        cmp line_count
        bcc compose_list_show
        beq compose_list_show
        jmp compose_next_line
compose_list_show:
        lda edit_line_number
        jsr print_decimal_byte
        lda #':'
        jsr put_char
        lda #' '
        jsr put_char
        lda editor_read_ptr
        ldy editor_read_ptr+1
        jsr print_string
        lda #<crlf
        ldy #>crlf
        jsr print_string
        clc
        lda editor_read_ptr
        adc #81
        sta editor_read_ptr
        lda editor_read_ptr+1
        adc #$00
        sta editor_read_ptr+1
        inc edit_line_number
        bra compose_list_loop

compose_edit:
        lda #<editor_edit_prompt
        ldy #>editor_edit_prompt
        jsr print_string
        lda #$02
        sta input_limit
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        jsr parse_message_number
        beq compose_edit_invalid
        lda selected_message
        cmp line_count
        bcc compose_edit_find
        beq compose_edit_find
compose_edit_invalid:
        lda #<editor_edit_error
        ldy #>editor_edit_error
        jsr print_string
        jmp compose_next_line
compose_edit_find:
        lda #<editor_buffer
        sta editor_ptr
        lda #>editor_buffer
        sta editor_ptr+1
        lda selected_message
        sec
        sbc #$01
        sta edit_line_number
        beq compose_edit_prompt
compose_edit_offset:
        clc
        lda editor_ptr
        adc #81
        sta editor_ptr
        lda editor_ptr+1
        adc #$00
        sta editor_ptr+1
        dec edit_line_number
        bne compose_edit_offset
compose_edit_prompt:
        lda #<editor_retype_prompt
        ldy #>editor_retype_prompt
        jsr print_string
        lda #$50
        sta input_limit
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        ldy #$00
compose_edit_copy:
        lda linebuf,y
        sta (editor_ptr),y
        bne compose_edit_more
        jmp compose_next_line
compose_edit_more:
        iny
        bra compose_edit_copy

compose_done:
        jsr build_message_body
        rts
compose_cancel:
        stz line_count
        stz carry_pending
        rts

; Convert fixed 81-byte editor slots to CR/LF-delimited message_buffer.
build_message_body:
        lda #<editor_buffer
        sta editor_read_ptr
        lda #>editor_buffer
        sta editor_read_ptr+1
        lda #<message_buffer
        sta msgptr
        lda #>message_buffer
        sta msgptr+1
        lda line_count
        sta editor_remaining
        beq build_message_body_done
build_message_body_line:
        ldy #$00
build_message_body_copy:
        lda (editor_read_ptr),y
        beq build_message_body_eol
        sta (msgptr)
        jsr advance_msgptr
        iny
        bra build_message_body_copy
build_message_body_eol:
        lda #$0d
        sta (msgptr)
        jsr advance_msgptr
        lda #$0a
        sta (msgptr)
        jsr advance_msgptr
        clc
        lda editor_read_ptr
        adc #81
        sta editor_read_ptr
        lda editor_read_ptr+1
        adc #$00
        sta editor_read_ptr+1
        dec editor_remaining
        bne build_message_body_line
build_message_body_done:
        lda #$00
        sta (msgptr)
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
        ldx cursor_active
        beq local_output_plain
        pha
        lda #$14          ; EXTAPI blink_enable
        ldx #$01          ; disable while CHROUT touches the cursor cell
        jsr $feab
        pla
        jsr CHROUT
        pha
        lda #$14
        ldx #$00          ; re-enable blinking during custom input
        jsr $feab
        pla
        rts
local_output_plain:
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
        lda #$01
        sta cursor_active
        lda #$14          ; EXTAPI blink_enable (X=0 enables)
        ldx #$00
        jsr $feab
        lda input_limit
        cmp #$50
        bne read_cursor_init
        lda carry_pending
        beq read_cursor_init
        stz carry_pending
        ldy #$00
read_prefill_loop:
        lda carry_buffer,y
        beq read_prefill_done
        sta (ptr),y
        phy
        jsr put_char
        ply
        iny
        bra read_prefill_loop
read_prefill_done:
        sty idx
read_cursor_init:
read_wait:
        jsr get_key
        beq read_wait
        cmp #$0a
        beq read_wait
        cmp #$0d
        bne read_not_enter
        jmp read_done
read_not_enter:
        cmp #$08
        bne read_not_backspace1
        jmp read_backspace
read_not_backspace1:
        cmp #$14
        bne read_not_backspace2
        jmp read_backspace
read_not_backspace2:
        cmp #$7f
        beq read_delete_key
        cmp #$94          ; alternate PETSCII DEL from some keyboard paths
        bne read_not_delete
read_delete_key:
        jmp read_backspace
read_not_delete:
        ldx idx
        cpx input_limit   ; buffer-specific limit prevents adjacent-data overwrite
        bcs read_wait
        sta key
        lda case_mode
        beq read_case_ready
        lda key
        cmp #'a'
        bcc read_case_ready
        cmp #'z'+1
        bcs read_case_ready
        and #$df
        sta key
read_case_ready:
        ldy idx
        lda key
        sta (ptr),y
        inc idx
        jsr put_char
        lda idx
        cmp input_limit
        bcc read_wait
        lda input_limit
        cmp #$50
        beq read_body_line
        jmp read_wait
read_body_line:
        lda line_count
        cmp #$2b
        bcc read_wrap_allowed
        jmp read_finish
read_wrap_allowed:
        jsr wrap_message_line
        jmp read_finish
; If enabled, move the last partial word to the next editor line.
; The current line remains in the caller's input buffer; carry_buffer is
; preloaded by the next read_line call.
wrap_message_line:
        lda wrap_mode
        beq wrap_message_done
        ldy idx
        dey
wrap_message_find_space:
        lda (ptr),y
        cmp #' '
        beq wrap_message_space
        dey
        bpl wrap_message_find_space
        bra wrap_message_done
wrap_message_space:
        cpy #$00
        beq wrap_message_done
        sty wrap_split
        iny
        ldx #$00
wrap_message_copy_tail:
        cpy idx
        beq wrap_message_tail_done
        lda (ptr),y
        sta carry_buffer,x
        inx
        iny
        bra wrap_message_copy_tail
wrap_message_tail_done:
        lda #$00
        sta carry_buffer,x
        stx carry_len
        lda #$01
        sta carry_pending
        ; Erase the moved tail (including its separating space) from the
        ; terminal before ending this line. Otherwise the old tail remains
        ; visible even though it has been moved into carry_buffer.
        ldy idx
wrap_message_erase_tail:
        cpy wrap_split
        beq wrap_message_tail_erased
        lda #$08
        jsr put_char
        lda #' '
        jsr put_char
        lda #$08
        jsr put_char
        dey
        bra wrap_message_erase_tail
wrap_message_tail_erased:
        lda #$00
        sta (ptr),y
        sty idx
wrap_message_done:
        rts

read_backspace:
        lda idx
        bne read_has_chars
        jmp read_wait
read_has_chars:
        dec idx
        lda #$08
        jsr put_char
        lda #' '
        jsr put_char
        lda #$08
        jsr put_char
        jmp read_wait
read_done:
read_finish:
        stz cursor_active
        lda #$14          ; disable cursor blink before final CHROUT calls
        ldx #$01
        jsr $feab
        ldy idx
        lda #$00
        sta (ptr),y
        lda #$0d
        jsr put_char
        lda #$0a
        jsr put_char
        rts

; Display-file loader. A=filename length, X/Y=filename address.
; Files are read from the SD-card root through sequential KERNAL channel 3.
; A missing optional screen is non-fatal; the caller continues normally.
display_file:
        sta display_len
        stx display_ptr
        sty display_ptr+1
        lda display_len
        ldx display_ptr
        ldy display_ptr+1
        jsr SETNAM
        lda #$03
        ldx #$08
        ldy #$02
        jsr SETLFS
        jsr OPEN
        bcs display_file_missing
        ldx #$03
        jsr CHKIN
        bcs display_file_close
display_file_read:
        jsr CHRIN
        pha
        jsr READST
        sta display_status
        and #$02
        bne display_file_read_error
        pla
        jsr put_char
        lda display_status
        and #$40
        bne display_file_eof
        bra display_file_read
display_file_eof:
        jsr CLRCHN
        lda #$03
        jsr CLOSE
        clc
        rts
display_file_read_error:
        pla
        jsr CLRCHN
        lda #$03
        jsr CLOSE
        sec
        rts
display_file_close:
        jsr CLRCHN
        lda #$03
        jsr CLOSE
display_file_missing:
        sec
        rts

display_start_screen:
        lda #display_start_name_end-display_start_name
        ldx #<display_start_name
        ldy #>display_start_name
        jmp display_file

display_welcome_screen:
        lda #display_welcome_name_end-display_welcome_name
        ldx #<display_welcome_name
        ldy #>display_welcome_name
        jmp display_file

display_goodbye_screen:
        lda #display_goodbye_name_end-display_goodbye_name
        ldx #<display_goodbye_name
        ldy #>display_goodbye_name
        jmp display_file

display_main_menu:
        lda #display_main_menu_name_end-display_main_menu_name
        ldx #<display_main_menu_name
        ldy #>display_main_menu_name
        jmp display_file

display_message_menu:
        lda #display_message_menu_name_end-display_message_menu_name
        ldx #<display_message_menu_name
        ldy #>display_message_menu_name
        jmp display_file

display_file_menu:
        lda #display_file_menu_name_end-display_file_menu_name
        ldx #<display_file_menu_name
        ldy #>display_file_menu_name
        jmp display_file

display_news_menu:
        lda #display_news_menu_name_end-display_news_menu_name
        ldx #<display_news_menu_name
        ldy #>display_news_menu_name
        jmp display_file

display_sysop_menu:
        lda #display_sysop_menu_name_end-display_sysop_menu_name
        ldx #<display_sysop_menu_name
        ldy #>display_sysop_menu_name
        jmp display_file

message_menu:
message_menu_loop:
        jsr display_message_menu
        jsr get_key_blocking
        cmp #'R'
        beq message_menu_read
        cmp #'r'
        beq message_menu_read
        cmp #'L'
        beq message_menu_read
        cmp #'l'
        beq message_menu_read
        cmp #'N'
        beq message_menu_read
        cmp #'n'
        beq message_menu_read
        cmp #'P'
        beq message_menu_post
        cmp #'p'
        beq message_menu_post
        cmp #'Q'
        beq message_menu_done
        cmp #'q'
        beq message_menu_done
        bra message_menu_loop
message_menu_read:
        jsr read_messages
        bra message_menu_loop
message_menu_post:
        jsr compose_message
        lda line_count
        beq message_menu_loop
        jsr append_message
        bra message_menu_loop
message_menu_done:
        rts

show_menu:
        jsr display_main_menu
        rts

; Message storage uses one file per message: +MSG0001 through +MSG0255.
; This avoids append-file EOF/record-boundary ambiguity and permits true deletion.
scan_messages:
        stz max_message
        lda #$01
        sta scan_message
scan_messages_loop:
        lda scan_message
        sta message_number
        jsr open_message_read
        bcs scan_messages_next
        lda scan_message
        sta max_message
        lda #$02
        jsr CLOSE
scan_messages_next:
        inc scan_message
        bne scan_messages_loop
        rts

; Build +MSG0nnn plus the requested DOS suffix.
; file_mode: 0 = ,s,r; 1 = ,s,w; 2 = bare name for scratch.
build_message_name:
        lda #'+'
        sta message_name
        lda #'M'
        sta message_name+1
        lda #'S'
        sta message_name+2
        lda #'G'
        sta message_name+3
        lda #'0'
        sta message_name+4
        lda message_number
        sta decimal_value
        stz decimal_tens
        stz decimal_hundreds
build_hundreds:
        lda decimal_value
        cmp #100
        bcc build_tens
        sec
        sbc #100
        sta decimal_value
        inc decimal_hundreds
        bra build_hundreds
build_tens:
        lda decimal_value
        cmp #10
        bcc build_digits
        sec
        sbc #10
        sta decimal_value
        inc decimal_tens
        bra build_tens
build_digits:
        lda decimal_hundreds
        clc
        adc #'0'
        sta message_name+5
        lda decimal_tens
        clc
        adc #'0'
        sta message_name+6
        lda decimal_value
        clc
        adc #'0'
        sta message_name+7
        lda file_mode
        cmp #$02
        beq build_name_bare
        lda #','
        sta message_name+8
        lda #'S'
        sta message_name+9
        lda #','
        sta message_name+10
        lda file_mode
        beq build_name_read
        lda #'W'
        bra build_name_suffix
build_name_read:
        lda #'R'
build_name_suffix:
        sta message_name+11
        rts
build_name_bare:
        rts

open_message_read:
        stz file_mode
        jsr build_message_name
        lda #$0c
        ldx #<message_name
        ldy #>message_name
        jsr SETNAM
        lda #$02
        ldx #$08
        ldy #$02          ; sequential read channel, not LOAD mode
        jsr SETLFS
        jsr OPEN
        bcs open_message_read_failed
        ; KERNAL OPEN sends the request; CMDR-DOS reports file-not-found
        ; on channel 15. Carry from OPEN alone does not prove existence.
        jsr check_dos_status
        bcc open_message_read_ok
open_message_read_failed:
        lda #$02
        jsr CLOSE
        sec
        rts
open_message_read_ok:
        clc
        rts

open_message_write:
        lda #$01
        sta file_mode
        jsr build_message_name
        lda #$0c
        ldx #<message_name
        ldy #>message_name
        jsr SETNAM
        lda #$02
        ldx #$08
        ldy #$02          ; sequential channel; ,S,W selects write mode
        jsr SETLFS
        jsr OPEN
        bcs open_message_write_failed
        jsr check_dos_status
        bcc open_message_write_ok
open_message_write_failed:
        lda #$02
        jsr CLOSE
        sec
        rts
open_message_write_ok:
        clc
        rts

; Read the drive status. OPEN's carry flag does not report ordinary DOS
; file errors such as 62, FILE NOT FOUND.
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
        bcs check_dos_status_failed
        ldx #$0f
        jsr CHKIN
        bcs check_dos_status_close_failed
        jsr CHRIN
        sta dos_status
        jsr CHRIN
        sta dos_status2
check_dos_status_drain:
        jsr CHRIN
        cmp #$0d
        bne check_dos_status_drain
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
        lda dos_status
        cmp #'0'
        bne check_dos_status_failed
        lda dos_status2
        cmp #'0'
        bne check_dos_status_failed
        clc
        rts
check_dos_status_close_failed:
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
check_dos_status_failed:
        sec
        rts

; Read one CR/LF-delimited line from logical file 2 into linebuf.
; Carry is set only when EOF is reached before any character is read.
read_message_line:
        stz idx
read_message_line_next:
        jsr CHRIN
        sta file_char
        jsr READST
        sta key
        lda key
        and #$40
        bne read_message_line_eof
        lda key
        and #$02
        bne read_message_line_eof
        lda file_char
        cmp #$0d
        beq read_message_line_end
        cmp #$0a
        beq read_message_line_next
        ldx idx
        cpx #$50
        bcs read_message_line_end
        ldy idx
        sta linebuf,y
        inc idx
        bra read_message_line_next
read_message_line_eof:
        lda idx
        beq read_message_line_empty_eof
read_message_line_end:
        ldy idx
        lda #$00
        sta linebuf,y
        clc
        rts
read_message_line_empty_eof:
        sec
        rts

; Display an indexed list (number, subject, sender), then read one selected item.
read_messages:
        jsr scan_messages
        lda max_message
        bne read_messages_have_items
        jmp no_messages
read_messages_have_items:
        lda #<reading
        ldy #>reading
        jsr print_string
        lda #$01
        sta scan_message
list_messages_loop:
        lda scan_message
        cmp max_message
        bcc list_messages_open
        beq list_messages_open
        bra list_messages_prompt
list_messages_open:
        lda scan_message
        sta message_number
        jsr open_message_read
        bcs list_messages_next
        ldx #$02
        jsr CHKIN
        bcs list_messages_close
        jsr read_message_line
        bcs list_messages_close
        lda #<list_number_prefix
        ldy #>list_number_prefix
        jsr print_string
        lda scan_message
        jsr print_decimal_byte
        lda #<list_subject_prefix
        ldy #>list_subject_prefix
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr print_string
        jsr read_message_line
        bcs list_messages_close
        lda #<list_from_prefix
        ldy #>list_from_prefix
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr print_string
        lda #<crlf
        ldy #>crlf
        jsr print_string
list_messages_close:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
list_messages_next:
        inc scan_message
        bne list_messages_loop
        bra list_messages_prompt
list_messages_prompt:
        lda #<select_message_prompt
        ldy #>select_message_prompt
        jsr print_string
        lda #$03
        sta input_limit
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        jsr parse_message_number
        beq read_messages_return
        lda selected_message
        cmp max_message
        bcc read_selected_message
        beq read_selected_message
        lda #<bad_message_number
        ldy #>bad_message_number
        jsr print_string
        rts
read_selected_message:
        lda selected_message
        sta message_number
        jsr open_message_read
        bcs read_selected_missing
        ldx #$02
        jsr CHKIN
        bcc read_selected_opened
        jsr CLRCHN
        lda #$02
        jsr CLOSE
read_selected_missing:
        jmp no_such_message
read_selected_opened:
        lda #<crlf
        ldy #>crlf
        jsr print_string
        jsr read_file_loop
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        rts
read_messages_return:
        rts

; Convert the decimal text in linebuf to selected_message (0..255).
parse_message_number:
        stz selected_message
        ldy #$00
parse_message_number_loop:
        lda linebuf,y
        beq parse_message_number_done
        cmp #'0'
        bcc parse_message_number_invalid
        cmp #'9'+1
        bcs parse_message_number_invalid
        sec
        sbc #'0'
        sta digit_value
        lda selected_message
        asl a
        sta decimal_value
        asl a
        asl a
        clc
        adc decimal_value
        bcs parse_message_number_invalid
        clc
        adc digit_value
        bcs parse_message_number_invalid
        sta selected_message
        iny
        bra parse_message_number_loop
parse_message_number_done:
        lda selected_message
        rts
parse_message_number_invalid:
        stz selected_message
        lda #$00
        rts

; Print A as an unsigned decimal byte.
print_decimal_byte:
        sta decimal_value
        stz decimal_hundreds
        stz decimal_tens
print_decimal_hundreds:
        lda decimal_value
        cmp #100
        bcc print_decimal_tens
        sec
        sbc #100
        sta decimal_value
        inc decimal_hundreds
        bra print_decimal_hundreds
print_decimal_tens:
        lda decimal_value
        cmp #10
        bcc print_decimal_emit
        sec
        sbc #10
        sta decimal_value
        inc decimal_tens
        bra print_decimal_tens
print_decimal_emit:
        lda decimal_hundreds
        beq print_decimal_no_hundreds
        clc
        adc #'0'
        jsr put_char
        lda decimal_tens
        clc
        adc #'0'
        jsr put_char
        bra print_decimal_ones
print_decimal_no_hundreds:
        lda decimal_tens
        beq print_decimal_ones
        clc
        adc #'0'
        jsr put_char
print_decimal_ones:
        lda decimal_value
        clc
        adc #'0'
        jsr put_char
        rts

; Delete one message by scratching its individual DOS file.
; Scratch the file identified by message_number through CMDR-DOS.
scratch_message_file:
        lda #$02
        sta file_mode
        jsr build_message_name
        lda #'S'
        sta dos_command
        lda #'0'           ; Apollo's original DOS command is S0:filename
        sta dos_command+1
        lda #':'
        sta dos_command+2
        ldx #$00
scratch_copy_name:
        lda message_name,x
        sta dos_command+3,x
        inx
        cpx #$08
        bne scratch_copy_name
        lda #$0b
        ldx #<dos_command
        ldy #>dos_command
        jsr SETNAM
        lda #$0f
        ldx #$08
        ldy #$0f
        jsr SETLFS
        jsr OPEN
        bcs scratch_message_failed
        ; CMDR-DOS reports command success/failure on channel 15. OPEN can
        ; succeed even when the command itself returns a DOS error, so read
        ; the status record before claiming that the file was scratched.
        ldx #$0f
        jsr CHKIN
        bcs scratch_message_close_failed
        jsr CHRIN
        sta dos_status
        jsr CHRIN
        sta dos_status2
scratch_message_drain_status:
        jsr CHRIN
        cmp #$0d
        bne scratch_message_drain_status
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
        lda dos_status
        cmp #'0'
        bne scratch_message_failed
        lda dos_status2
        cmp #'0'
        bne scratch_message_failed
        clc
        rts
scratch_message_close_failed:
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
scratch_message_failed:
        sec
        rts

delete_message:
        jsr scan_messages
        lda max_message
        bne delete_has_items
        jmp no_messages
delete_has_items:
        ; Show the actual stored messages before asking which one to delete.
        lda #<reading
        ldy #>reading
        jsr print_string
        lda #$01
        sta scan_message
delete_list_loop:
        lda scan_message
        cmp max_message
        bcc delete_list_open
        beq delete_list_open
        jmp delete_list_done
delete_list_open:
        lda scan_message
        sta message_number
        jsr open_message_read
        bcs delete_list_next
        ldx #$02
        jsr CHKIN
        bcs delete_list_close
        jsr read_message_line
        bcs delete_list_close
        lda #<list_number_prefix
        ldy #>list_number_prefix
        jsr print_string
        lda scan_message
        jsr print_decimal_byte
        lda #<list_subject_prefix
        ldy #>list_subject_prefix
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr print_string
        jsr read_message_line
        bcs delete_list_close
        lda #<list_from_prefix
        ldy #>list_from_prefix
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr print_string
        lda #<crlf
        ldy #>crlf
        jsr print_string
delete_list_close:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
delete_list_next:
        inc scan_message
        bne delete_list_loop
delete_list_done:
        lda #<delete_prompt
        ldy #>delete_prompt
        jsr print_string
        lda #$03
        sta input_limit
        lda #<linebuf
        ldy #>linebuf
        jsr read_line
        jsr parse_message_number
        bne delete_has_number
        jmp delete_return
delete_has_number:
        lda selected_message
        cmp max_message
        bcc delete_confirm
        beq delete_confirm
        jmp no_such_message
delete_confirm:
        lda selected_message
        sta message_number
        jsr open_message_read
        bcc delete_message_exists
        jmp no_such_message
delete_message_exists:
        ldx #$02
        jsr CHKIN
        bcs delete_selected_read_failed
        lda #<delete_selected_prefix
        ldy #>delete_selected_prefix
        jsr print_string
        jsr read_message_line
        bcs delete_selected_read_failed
        lda #<list_subject_prefix
        ldy #>list_subject_prefix
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr print_string
        jsr read_message_line
        bcs delete_selected_read_failed
        lda #<list_from_prefix
        ldy #>list_from_prefix
        jsr print_string
        lda #<linebuf
        ldy #>linebuf
        jsr print_string
        lda #<crlf
        ldy #>crlf
        jsr print_string
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        lda #<delete_confirm_prompt
        ldy #>delete_confirm_prompt
        jsr print_string
        bra delete_wait_confirmation
delete_selected_read_failed:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        jmp delete_failed
delete_wait_confirmation:
        jsr get_key_blocking
        cmp #'Y'
        beq delete_confirm_yes
        cmp #'y'
        beq delete_confirm_yes
        jmp delete_return
delete_confirm_yes:
        jsr scratch_message_file
        bcs delete_failed
        ; Verify the target is actually gone; DOS may report command errors
        ; through its status channel without failing KERNAL OPEN.
        jsr open_message_read
        bcs delete_confirm_deleted
        lda #$02
        jsr CLOSE
        jmp delete_failed
delete_confirm_deleted:
        lda #<message_deleted
        ldy #>message_deleted
        jsr print_string
        jsr scan_messages
        rts
delete_failed_close:
        jsr CLRCHN
        lda #$0f
        jsr CLOSE
delete_failed:
        lda #<delete_error
        ldy #>delete_error
        jsr print_string
delete_return:
        rts

no_such_message:
        lda #<bad_message_number
        ldy #>bad_message_number
        jsr print_string
        rts

no_messages:
        lda #<empty_board
        ldy #>empty_board
        jsr print_string
        rts

read_legacy_archive:
        lda #<legacy_reading
        ldy #>legacy_reading
        jsr print_string
        lda #LEGACY_NAME_LEN
        ldx #<legacy_msg_filename
        ldy #>legacy_msg_filename
        jsr SETNAM
        lda #$02
        ldx #$08
        ldy #$02          ; sequential text-file input
        jsr SETLFS
        jsr OPEN
        bcs legacy_archive_missing
        ldx #$02
        jsr CHKIN
        bcs legacy_archive_close
        jsr read_file_loop
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        rts
legacy_archive_close:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
legacy_archive_missing:
        lda #<legacy_missing
        ldy #>legacy_missing
        jsr print_string
        rts

read_file_loop:
        jsr CHRIN
        pha
        jsr READST
        sta key
        lda key
        and #$40
        bne read_file_last_byte
        lda key
        and #$02
        bne read_file_error
        pla
        jsr put_char
        bra read_file_loop
read_file_last_byte:
        pla
        jsr put_char
        rts
read_file_error:
        pla
        lda #<file_read_error
        ldy #>file_read_error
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
        ; Reuse the first free message number. A deleted message must free
        ; its slot; the 255 ceiling is simultaneous stored files, not lifetime
        ; posts. This also avoids getting stuck at 255 after old deletions.
        lda #$01
        sta scan_message
find_free_message_slot:
        lda scan_message
        sta message_number
        jsr open_message_read
        bcs save_message_slot_available
        lda #$02
        jsr CLOSE
        inc scan_message
        bne find_free_message_slot
        jmp message_limit_reached
save_message_slot_available:
        lda scan_message
        sta message_number
        lda #<saving
        ldy #>saving
        jsr print_string
        jsr open_message_write
        bcc save_file_opened
        jmp save_open_failed
save_file_opened:
        ldx #$02
        jsr CHKOUT
        bcc save_channel_ready
        jmp save_channel_error
save_channel_ready:
        lda #<subjectbuf
        ldy #>subjectbuf
        jsr write_file_zstring
        bcs save_write_error
        jsr write_file_crlf
        bcs save_write_error
        lda #<handle
        ldy #>handle
        jsr write_file_zstring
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
        and #$01
        bne save_write_error
        jsr advance_msgptr
        bra write_body
write_eol:
        jsr write_file_crlf
        bcs save_write_error
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        lda #<saved
        ldy #>saved
        jsr print_string
        jsr scan_messages
        rts
save_write_error:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        jsr scratch_message_file
        jmp save_write_failed
save_channel_error:
        jsr CLRCHN
        lda #$02
        jsr CLOSE
        jsr scratch_message_file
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
message_limit_reached:
        lda #<message_limit_text
        ldy #>message_limit_text
        jsr print_string
        rts
display_start_name:
        .text "-START.PET,S,R"
display_start_name_end:
display_welcome_name:
        .text "-WELCOME.PET,S,R"
display_welcome_name_end:
display_goodbye_name:
        .text "-GOODBYE.PET,S,R"
display_goodbye_name_end:
display_main_menu_name:
        .text "+MMENU.PET,S,R"
display_main_menu_name_end:
display_message_menu_name:
        .text "+MSGMENU.PET,S,R"
display_message_menu_name_end:
display_file_menu_name:
        .text "+FMENU.PET,S,R"
display_file_menu_name_end:
display_news_menu_name:
        .text "+NEWS.PET,S,R"
display_news_menu_name_end:
display_sysop_menu_name:
        .text "+SYSOP.PET,S,R"
display_sysop_menu_name_end:
banner:
        .byte $0d,$0a
        .text "********************************"
        .byte $0d,$0a
        .text "*         apolloCX16           *"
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
        .text "  3. dELETE A MESSAGE"
        .byte $0d,$0a
        .text "  4. lEGACY ARCHIVE"
        .byte $0d,$0a
        .text "  5. lOG OFF"
        .byte $0d,$0a,$0d,$0a
        .text "sELECTION: "
        .byte 0
subject_prompt:
        .byte $0d,$0a
        .text "sUBJ: "
        .byte 0
editor_help:
        .byte $0d,$0a
        .text "!L LIST  !E EDIT LINE  !C CONTINUE"
        .byte $0d,$0a
        .text "!S SEND  !A ABORT  !U UPPERCASE  !K LOWERCASE  !W WRAP"
        .byte $0d,$0a
        .byte 0
editor_list_header:
        .byte $0d,$0a
        .text "--- MESSAGE LINES ---"
        .byte $0d,$0a
        .byte 0
editor_edit_prompt:
        .byte $0d,$0a
        .text "EDIT LINE NUMBER: "
        .byte 0
editor_retype_prompt:
        .byte $0d,$0a
        .text "RETYPE LINE: "
        .byte 0
editor_edit_error:
        .text "INVALID LINE NUMBER."
        .byte $0d,$0a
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
list_number_prefix:
        .text "#"
        .byte 0
list_subject_prefix:
        .text "  " 
        .byte 0
list_from_prefix:
        .text "  FROM: " 
        .byte 0
select_message_prompt:
        .byte $0d,$0a
        .text "READ NUMBER (0=BACK): " 
        .byte 0
delete_prompt:
        .byte $0d,$0a
        .text "DELETE NUMBER (0=BACK): " 
        .byte 0
delete_selected_prefix:
        .byte $0d,$0a
        .text "YOU SELECTED:"
        .byte $0d,$0a
        .byte 0
delete_confirm_prompt:
        .text "DELETE THIS MESSAGE? (Y/N): " 
        .byte 0
message_deleted:
        .text "MESSAGE DELETED."
        .byte $0d,$0a
        .byte 0
delete_error:
        .text "DOS DELETE FAILED."
        .byte $0d,$0a
        .byte 0
bad_message_number:
        .text "INVALID OR MISSING MESSAGE NUMBER."
        .byte $0d,$0a
        .byte 0
message_limit_text:
        .text "ALL 255 MESSAGE SLOTS ARE IN USE. DELETE ONE TO REUSE A SLOT."
        .byte $0d,$0a
        .byte 0
legacy_reading:
        .byte $0d,$0a
        .text "--- legacy message archive ---"
        .byte $0d,$0a
        .byte 0
legacy_missing:
        .text "LEGACY ARCHIVE NOT FOUND."
        .byte $0d,$0a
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

legacy_msg_filename:
        .text "bbsmsg.txt"
LEGACY_NAME_LEN = *-legacy_msg_filename
