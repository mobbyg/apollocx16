; ApolloCX16 fixed shared-state block.
; All state previously scattered through C64 KERNAL/BASIC workspace is
; consolidated here. This block is initialized to zero when loaded.

.include "cx16/memory.inc"

* = APOLLO_STATE

apollo_state:
state_terminal_mode:       .byte 0
state_add_lf:              .byte 0
state_remote_only:         .byte 0
state_day:                 .byte 0
state_month:               .byte 0
state_online:              .byte 0
state_input_key:           .byte 0
state_minutes_left:        .byte 0
state_message_id:          .word 0
state_first_new:           .word 0
state_drive:               .word 0
state_carrier:             .byte 0
state_wrap_position:       .byte 0
state_abort_flag:          .byte 0
state_rainbow_mode:        .byte 0
state_idle_carrier:        .byte 0
state_daily_stats:         .fill 4, 0
state_feedback_count:      .byte 0
state_page_size:           .byte 0
state_page_lines:          .byte 0
state_auto_caps:           .byte 0
state_previous_char:       .byte 0
state_fast_mode:           .byte 0
state_year:                .byte 0
state_clock_state:         .byte 0
state_parsed_month:        .byte 0
state_parsed_day:          .byte 0
state_parsed_year:         .byte 0
state_punter_result:       .byte 0
state_interface_result:    .byte 0
state_file_type:           .byte 0
state_interface_option:    .byte 0
state_baud_divisor:        .word 0
state_status_baud:         .byte 0
        .fill STATE_STATUS_NAME - *, 0
state_status_name:         .fill 16, 0

        .fill STATE_DATA_COMMAND - *, 0
state_data_command:        .byte 0
state_data_pointer:        .word 0
state_data_value:          .byte 0
state_data_status:         .byte 0
state_data_length:         .byte 0
state_data_zp_save:        .fill 4, 0

        .fill STATE_BANK_DEPTH - *, 0
; The bank gateway's bounded nesting stack.
state_bank_depth:          .byte 0
state_bank_targets:        .fill APOLLO_MAX_BANK_DEPTH, 0
state_bank_saved:          .fill APOLLO_MAX_BANK_DEPTH, 0

        .fill APOLLO_STATE_END - *, 0

.cerror * != APOLLO_STATE_END, "Apollo shared state must occupy exactly 256 bytes"
