# Apollo BASIC to CX16 migration ledger

Status: fixed memory/API foundation committed; BASIC source conversion not yet applied. The files in `src/` remain the C64 reference and must not be edited as though they were already CX16-compatible.

## 1. Preserve the C64 reference, build a CX16 source set

The recovered BASIC programs are `src/boot.bas`, `src/apollo.bas`, and `src/sysop.bas`. Their numeric memory accesses are part of the C64 implementation contract. The CX16 version must use the shared state block and banked data service below rather than mechanically adding a constant offset to every address.

## 2. Apollo state address migration

The CX16 state fields are packed into `$0500-$0544`. The original C64 block contains unused gaps, so addresses above `$034A` do not all translate by one constant delta.

| C64 address | Meaning | CX16 address | Decimal for BASIC |
| --- | --- | --- | ---: |
| `$033C` | terminal_mode | `$0500` | 1280 |
| `$033D` | add_lf | `$0501` | 1281 |
| `$033E` | remote_only | `$0502` | 1282 |
| `$033F` | day | `$0503` | 1283 |
| `$0340` | month | `$0504` | 1284 |
| `$0341` | online | `$0505` | 1285 |
| `$0342` | input_key | `$0506` | 1286 |
| `$0343` | minutes_left | `$0507` | 1287 |
| `$0344-$0345` | message_id | `$0508-$0509` | 1288-1289 |
| `$0346-$0347` | first_new | `$050A-$050B` | 1290-1291 |
| `$0348-$0349` | drive | `$050C-$050D` | 1292-1293 |
| `$034A` | carrier | `$050E` | 1294 |
| `$034D` | wrap_position | `$050F` | 1295 |
| `$034E` | abort_flag | `$0510` | 1296 |
| `$034F` | rainbow_mode | `$0511` | 1297 |
| `$0351` | idle_carrier | `$0512` | 1298 |
| `$0352-$0355` | daily_stats | `$0513-$0516` | 1299-1302 |
| `$0357` | feedback_count | `$0517` | 1303 |
| `$0359` | page_size | `$0518` | 1304 |
| `$035A` | page_lines | `$0519` | 1305 |
| `$035B` | auto_caps | `$051A` | 1306 |
| `$035C` | previous_char | `$051B` | 1307 |
| `$035D` | fast_mode | `$051C` | 1308 |
| `$035E` | year | `$051D` | 1309 |
| `$035F` | clock_state | `$051E` | 1310 |
| `$0360-$0362` | parsed date results | `$051F-$0521` | 1311-1313 |
| `$0200` | Punter result | `$0522` | 1314 |
| `$03FC` | interface result | `$0523` | 1315 |
| `$03FC` | Punter file type (separate semantic field) | `$0524` | 1316 |
| `$03FD` | interface option | `$0525` | 1317 |
| `$02C6` | status baud field | `$0528` | 1320 |
| `$02BC` | status/name buffer | `$0530-$053F` | 1328-1343 |

The shared block also reserves `$0540` for the banked-data command, `$0541-$0542` for its absolute pointer, `$0543` for the byte value/result, `$0544` for status, and `$0550-$0560` for bounded bank-call bookkeeping. These are defined in `cx16/memory.inc`.

## 3. Banked Apollo data

The C64 buffer addresses are not safe fixed-RAM locations on the X16 because BASIC owns the region beginning at `$0801`. The data bank is bank 3:

| C64 address/range | CX16 bank 3 address/range | Meaning |
| --- | --- | --- |
| `$0800-$0BFF` | `$A100-$A4FF` | Message index |
| `$0C00-$0CFF` | `$A500-$A5FF` | Receive/base buffer; base buffer offset remains `$28` |
| `$0D00-$0DFF` | `$A600-$A6FF` | Transmit buffer |
| `$0E00-$0EFF` | `$A700-$A7FF` | Utility buffer |

The bank 3 entry at `$A000` implements byte read/write and bounded page-copy commands. BASIC-facing fixed-RAM stubs:

- `SYS 1152` (`$0480`): read the byte at the pointer in `$0541-$0542`; result is placed in `$0543`.
- `SYS 1168` (`$0490`): write the byte in `$0543` to the pointer in `$0541-$0542`.
- `SYS 1200` (`$04B0`): copy from the page-aligned bank 3 pointer to fixed staging memory `$0680`.
- `SYS 1216` (`$04C0`): copy from fixed staging memory `$0680` to the page-aligned bank 3 pointer.

For page copies, write the byte count to `$0545`; zero means 256 bytes. A page copy from `$A700` must specify a nonzero count so it cannot cross the end of the allocated data bank. For the original message index, copy page `$A100` to staging with pointer 0,161 and length 0; then the original `PEEK(2049)`, `PEEK(2050)`, and `PEEK(2056+VAL(A$))` become staging reads at `PEEK(1665)`, `PEEK(1666)`, and `PEEK(1672+VAL(A$))`.

Example: to write 85 to `$A100`, use `POKE 1345,0:POKE 1346,161:POKE 1347,85:SYS 1168`. To read it, use `SYS 1152` and then `PEEK(1347)`. `cx16/TEST-DATA.BASL` exercises this path and checks that the prior RAM bank is restored.

The old `PEEK(2049)`, `PEEK(2050)`, `PEEK(2056+VAL(A$))`, and `DEFFNA(X)=PEEK(X)+PEEK(X+1)*256` expressions must be rewritten to call this service. They cannot be converted by changing the numeric address alone.

## 4. Remaining C64 platform dependencies found in BASIC

| C64 source access | Occurrence/use | CX16 replacement |
| --- | --- | --- |
| `PEEK(197)` | Keyboard input/status | KERNAL keyboard input service or BASIC `GET`; do not read C64 keyboard zero page. |
| `PEEK(631-632)` | C64 keyboard buffer | Replace with input service. |
| `PEEK(56577)` | CIA2 carrier/user-port bit | UART/modem carrier-status service. |
| `PEEK(53280)` | VIC-II border color | VERA display/palette service. |
| `POKE(2040,...)` | VIC-II sprite pointer | VERA sprite attributes. |
| `SYS 61310` | C64 software RS-232 setup | `SYS 1536` invokes the current UART1 `serial_init` entry at `$0600`; modem protocol integration remains outstanding. |
| `SYS 49152-$C000` family | C64 interface jump table | Replace with fixed interface entry/dispatch API and bank 1 module. |
| `@J,40963/40966/40972/40981` | Punter transfer/type/serial routines | Replace with bank 2 Punter entry/dispatch API and UART service. |
| `@L` | Overlay loader | Replace with X16 `BLOAD`/banked module loader. |

C64 software RS-232 timing, CIA clock/timer reads, SID volume, VIC-II screen/color RAM, and C64 KERNAL channel calls inside `src/interface.asm` and `src/punter.asm` remain unported. The original files are still the source of truth for the behavior that must be preserved.

## 5. Safe conversion order

1. Convert BASIC shared-state PEEK/POKE references using the exact table in section 2; keep all original line numbers and logic.
2. Replace message-index and buffer accesses with small BASIC helper subroutines around `SYS 1152`/`SYS 1168`. Add a bulk-copy API before converting Punter packet loops.
3. Implement the bank 1 interface dispatcher for the 20 original C64 jump-table entries, then update BASIC `SYS` call sites.
4. Port Punter into bank 2, replacing C64 KERNAL RS-232 ring-buffer and disk-channel dependencies with UART and storage services.
5. Replace keyboard, clock, carrier, VERA display, and file/overlay services.
6. Only then assemble and tokenize the CX16 BASIC application and test login, menus, messages, uploads/downloads, and SysOp operations end-to-end.

Do not mass-replace addresses in `src/`: those files remain the C64 baseline. The converted CX16 program belongs in its own source directory and must be checked against this ledger.
