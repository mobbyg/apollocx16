from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]


class CX16MemoryContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.memory = (ROOT / "cx16/memory.inc").read_text()
        cls.gateway = (ROOT / "cx16/bank_gateway.asm").read_text()
        cls.state = (ROOT / "cx16/apollo_state.asm").read_text()
        cls.data = (ROOT / "cx16/data_bank.asm").read_text()
        cls.serial = (ROOT / "cx16/serial_uart.asm").read_text()
        cls.original_interface = (ROOT / "src/interface.asm").read_text()
        cls.interface = cls.original_interface
        cls.punter = (ROOT / "src/punter.asm").read_text()
        cls.boot = (ROOT / "cx16/boot.asm").read_text()
        cls.installer = (ROOT / "cx16/INSTALL.BASL").read_text()
        cls.makefile = (ROOT / "Makefile").read_text()

    def test_x16_basic_start_is_not_relocated(self):
        self.assertRegex(self.memory, r"APOLLO_BASIC_START\s*=\s*\$0801")
        self.assertNotRegex(self.memory, r"APOLLO_BASIC_START\s*=\s*\$0F01")
        self.assertIn('PRINT "APOLLO BBS - COMMANDER X16"', self.installer)
        self.assertIn('BLOAD "CX16-STATE.BIN",8,1,$0500', self.installer)
        self.assertIn('BLOAD "CX16-GATEWAY.BIN",8,1,$0400', self.installer)
        self.assertIn('BLOAD "CX16-INTERFACE.BIN",8,1,$A000', self.installer)
        self.assertIn('BLOAD "CX16-PUNTER.BIN",8,2,$A000', self.installer)
        self.assertIn("POKE 1280,0:POKE 1281,1:POKE 1282,0", self.installer)
        self.assertIn("POKE 1285,0:POKE 1294,0", self.installer)
        self.assertIn("POKE 1376,1", self.installer)
        self.assertIn("SYS 1184", self.installer)

    def test_fixed_ram_regions_do_not_overlap(self):
        expected = {
            "APOLLO_GATEWAY": "$0400",
            "APOLLO_STATE": "$0500",
            "APOLLO_PLATFORM": "$0600",
            "APOLLO_PLATFORM_END": "$0680",
            "APOLLO_DATA_STAGE": "$0680",
            "APOLLO_DATA_STAGE_END": "$0800",
        }
        for name, value in expected.items():
            self.assertRegex(self.memory, rf"{name}\s*=\s*{re.escape(value)}")

    def test_bank_gateway_has_guard_and_restores_bank(self):
        self.assertIn("cmp #$00", self.gateway)
        self.assertIn("cpx #APOLLO_MAX_BANK_DEPTH", self.gateway)
        self.assertIn("sta X16_RAM_BANK", self.gateway)
        self.assertIn("lda STATE_BANK_SAVED,x", self.gateway)
        self.assertIn("plp", self.gateway)
        self.assertIn('.include "memory.inc"', self.gateway)
        self.assertIn("apollo_data_read_api:", self.gateway)
        self.assertIn("apollo_data_write_api:", self.gateway)
        self.assertIn("apollo_data_to_stage_api:", self.gateway)
        self.assertIn("apollo_data_from_stage_api:", self.gateway)

    def test_data_bank_bounds_and_layout(self):
        self.assertIn("cmp #$A1", self.data)
        self.assertIn("cmp #$AA", self.data)
        self.assertIn(".fill $0400, 0", self.data)
        self.assertRegex(self.memory, r"APOLLO_DATA_RX_BUFFER\s*=\s*\$A500")
        self.assertRegex(self.memory, r"APOLLO_DATA_BASE_BUFFER\s*=\s*\$A600")
        self.assertRegex(self.memory, r"APOLLO_DATA_TX_BUFFER\s*=\s*\$A800")
        self.assertRegex(self.memory, r"APOLLO_DATA_UTILITY\s*=\s*\$A900")
        self.assertRegex(self.memory, r"APOLLO_DATA_END\s*=\s*\$AA00")
        self.assertEqual(self.data.count(".fill $0100, 0"), 3)
        self.assertIn("apollo_base_buffer:", self.data)
        self.assertIn(".fill $01D8, 0", self.data)
        self.assertIn("apollo_data_end != APOLLO_DATA_END", self.data)
        self.assertIn("apollo_data_to_stage_loop:", self.data)
        self.assertIn("apollo_data_from_stage_loop:", self.data)
        self.assertIn("STATE_DATA_ZP_SAVE", self.memory)
        self.assertIn("lbl_state_data_zp_save:", self.state)
        self.assertIn(".fill STATE_STATUS_NAME - *, 0", self.state)
        self.assertIn("cmp #$AA", self.data)

    def test_uart_stays_inside_platform_slot_and_exports_stable_api(self):
        self.assertIn("* = APOLLO_PLATFORM", self.serial)
        self.assertIn("serial_init_api:       jmp serial_init", self.serial)
        self.assertIn("serial_try_get_api:    jmp serial_try_get", self.serial)
        self.assertIn("serial_put_api:        jmp serial_put", self.serial)
        self.assertIn(".cerror * > APOLLO_PLATFORM_END", self.serial)

    def test_interface_ports_apollo_terminal_io_to_uart1(self):
        self.assertIn("SERIAL_TRY_GET  = APOLLO_PLATFORM + 3", self.interface)
        self.assertIn("SERIAL_PUT      = APOLLO_PLATFORM + 12", self.interface)
        self.assertNotIn("APOLLO_PLATFORM + $2B", self.interface)
        self.assertIn("apollo_interface_term:", self.interface)
        self.assertIn("STATE_REMOTE_ONLY", self.interface)
        self.assertIn("STATE_ADD_LF", self.interface)
        self.assertIn("STATE_INPUT_KEY", self.interface)
        self.assertIn("STATE_TERMINAL_MODE", self.interface)
        self.assertIn("UART_MSR", self.interface)
        self.assertIn("jsr X16_CHROUT", self.interface)
        self.assertIn("jsr X16_GETIN", self.interface)
        self.assertNotIn("APOLLO CX16 UART CONSOLE", self.interface)

    def test_apollo_message_file_reader_port(self):
        bbs = self.installer
        self.assertIn('63200 IF MF$="" THEN', bbs)
        self.assertIn('63205 MF$=""', bbs)
        self.assertIn('DV$(2,1)+":"+F$+",S,R"', bbs)
        self.assertIn('63230 GOSUB63900:NU$=F$', bbs)
        self.assertIn('63240 GOSUB63900:MB$=F$', bbs)
        self.assertIn('63250 GOSUB63900:NA$=F$', bbs)
        self.assertIn('63261 X=0:FOR A=1 TO LEN(F$)', bbs)
        self.assertIn('63265 I%=X', bbs)
        self.assertIn('63290 GOSUB63900:SU$=F$', bbs)
        self.assertIn('63300 T$=CHR$(13)+"MESSAGE #"+STR$(M%)', bbs)
        self.assertIn('63310 PG%=VAL(S$(0,14))', bbs)
        self.assertIn('63311 WL%=40:IF S$(0,15)="Y" THEN WL%=80', bbs)
        self.assertIn('63338 B$=B$+C$:IF LEN(B$)<WL% THEN 63330', bbs)
        self.assertIn('63261 X=0:FOR A=1 TO LEN(F$)', bbs)
        self.assertIn('63265 I%=X', bbs)
        self.assertIn('63600 POKE 1376,3:SYS 1184:IF PEEK(1315)=0 THEN 63600', bbs)
        self.assertIn('63610 K$=CHR$(PEEK(1377)):RETURN', bbs)
        self.assertIn('63330 GET#5,C$:FE=ST:IF FE=64 THEN 63360', bbs)
        self.assertIn('63332 IF C$<>CHR$(13) THEN 63338', bbs)
        self.assertIn('63335 T$="-- MORE --":GOSUB63800:GOSUB63600', bbs)
        self.assertIn('63380 OU=1', bbs)
        self.assertNotIn('SYS49161', bbs)

    def test_apollo_message_index_read_port(self):
        self.assertIn("STATE_MSG_POINTER     = APOLLO_STATE + $64", self.memory)
        self.assertIn("STATE_MSG_BASE_COUNT  = APOLLO_STATE + $6C", self.memory)
        self.assertIn("STATE_MSG_INDEX_LENGTH = APOLLO_STATE + $6D", self.memory)
        self.assertIn("STATE_MSG_INSERT_POINTER = APOLLO_STATE + $B0", self.memory)
        self.assertIn("STATE_MSG_NAME_BUFFER = APOLLO_STATE + $70", self.memory)
        self.assertIn("cmp #$08", self.interface)
        self.assertIn("jmp apollo_message_reset", self.interface)
        self.assertIn("jmp apollo_message_select", self.interface)
        self.assertIn("jmp apollo_message_next", self.interface)
        self.assertIn("jmp apollo_message_post", self.interface)
        self.assertIn("apollo_message_post:", self.interface)
        self.assertIn("STATE_MSG_INDEX_LENGTH", self.memory)
        self.assertIn("jmp apollo_message_post", self.interface)
        self.assertIn("apollo_message_post:", self.interface)
        self.assertIn("jsr apollo_msg_write_byte", self.interface)
        self.assertIn("lda #$12", self.interface)
        self.assertIn("lda #$a1", self.interface)
        self.assertIn("jsr APOLLO_DATA_READ_API_ADDR", self.interface)
        self.assertIn("jsr apollo_msg_skip_four", self.interface)
        self.assertIn("STATE_MSG_BASE_COUNT", self.interface)
        self.assertIn("STATE_MSG_NAME_BUFFER,x", self.interface)
        self.assertIn("cmp STATE_FIRST_NEW+1", self.interface)
        self.assertIn("cmp STATE_FIRST_NEW", self.interface)
        self.assertIn("lda #$32", self.interface)
        self.assertIn("cmp #$a5", self.interface)

    def test_boot_prg_embeds_and_installs_all_modules(self):
        for name in ("gateway", "state", "serial", "interface", "punter", "data"):
            self.assertIn(f"../build/cx16-{name}.bin", self.boot)
        self.assertIn("lda #APOLLO_PUNTER_BANK", self.boot)
        self.assertIn("sta X16_RAM_BANK", self.boot)
        self.assertIn("jsr APOLLO_CALL_INTERFACE_ADDR", self.boot)
        self.assertIn("cx16-boot: cx16-core", self.makefile)

    def test_core_build_includes_raw_bank_images(self):
        self.assertIn("cx16-core: cx16-gateway cx16-state cx16-serial cx16-data cx16-interface", self.makefile)
        for name in ("gateway", "state", "serial", "data", "interface", "punter"):
            self.assertIn(f"build/cx16-{name}.bin", self.makefile)

    def test_original_interface_selects_the_cx16_terminal_port(self):
        self.assertIn("apollo_interface_entry:", self.original_interface)
        self.assertIn("-D APOLLO_CX16=1", self.makefile)
        self.assertIn("src/interface.asm", self.makefile)

    def test_bbs_installer_has_uart_login_and_userlog_reader(self):
        bbs = self.installer
        self.assertIn('DIM U$(18)', bbs)
        self.assertIn('POKE 1376,1:SYS 1184', bbs)
        self.assertIn('POKE 1376,3:SYS 1184', bbs)
        self.assertIn('POKE 1376,2:SYS 1184', bbs)
        self.assertIn('OPEN 5,DV,5,"0:+USERLOG,S,R"', bbs)
        self.assertIn('IF A$<>U$(2) THEN', bbs)
        self.assertIn('GET#5,C$:FE=ST', bbs)
        self.assertIn('APOLLO MAIN MENU', bbs)
        self.assertIn('OPEN 5,DV,5,"0:+CONFIG,S,R"', bbs)
        self.assertIn('OPEN5,DV,5,"0:+MESSAGE BASE,P,R"', bbs)
        self.assertIn('765 POKE 1388,MB', bbs)
        self.assertIn('ONAGOTO11000,12000,13000,14000,15000,52000,52100', bbs)
        self.assertIn('BAK$=CF$+".OLD"', bbs)
        self.assertIn('R0:"+BAK$+"="+CF$', bbs)
        self.assertIn('R0:"+CF$+"="+BAK$', bbs)
        self.assertNotIn('R0:+A64.OLD=', bbs)
        self.assertIn('S0:+A64.NEW', bbs)
        self.assertIn('0:+MESSAGE BASE,P,R', bbs)
        self.assertIn('PARTITION (0 OR 1)', bbs)
        self.assertIn('GOSUB 53710', bbs)
        self.assertNotIn('MESSAGE AND SYSOP SERVICES ARE NEXT', bbs)
        self.assertNotIn('@P', bbs)
        self.assertNotIn('@KA$', bbs)
        self.assertNotIn('@I1,', bbs)
        numbers = [int(line.split()[0]) for line in bbs.splitlines() if line.strip()]
        self.assertEqual(len(numbers), len(set(numbers)))
        self.assertTrue(all(len(line) <= 250 for line in bbs.splitlines()))
        self.assertIn('DV=VAL(A$):IF DV<8 OR DV>15 OR DV<>INT(DV) THEN 540', bbs)
        self.assertIn('63600 POKE 1376,3:SYS 1184', bbs)
        self.assertIn('63800 FOR K=1 TO LEN(T$)', bbs)
        self.assertIn('INPUT#14,E,EM$,ET,ES$', bbs)
        self.assertNotIn('PRINT#14,"P"+CHR$(101)', bbs)
        self.assertNotIn('LOAD"+MESSAGE BASE', bbs)
        self.assertIn('GOTO 8000', bbs)
        self.assertIn('F$="+MENU"+STR$(VAL(S$(0,8))):GOSUB1000', bbs)
        self.assertIn('GOSUB26000', bbs)
        self.assertIn('IF ZG=4 THEN GOSUB22000', bbs)
        self.assertIn('IF ZG=5 THEN GOSUB23000', bbs)
        self.assertIn('8801 LD=VAL(DV$(2,0))', bbs)
        self.assertIn('SYS1168', bbs)
        self.assertIn('POKE1382,Z%', bbs)
        self.assertIn('POKE1376,9:SYS1184', bbs)
        self.assertIn('POKE1376,10:SYS1184', bbs)
        self.assertIn('GOSUB8800', bbs)
        self.assertIn('GOSUB22450', bbs)
        self.assertIn('IF ZG=6 AND ID%=1 THEN GOTO40010', bbs)
        self.assertIn('40150 M$=CM$(1):N$=AC$(1):GOSUB26000', bbs)
        self.assertIn('41200 FN$="+LOG"', bbs)
        self.assertIn('42000 FN$="+FEEDBACK"', bbs)
        self.assertIn('45000 T$="MAKE WHAT FILE>"', bbs)
        self.assertIn('45500 T$="READ WHAT FILE>"', bbs)
        self.assertIn('46000 GOSUB1700:LD=DV:OPEN14,LD,15', bbs)
        self.assertIn('GOSUB22800', bbs)
        self.assertIn('63200 IF MF$="" THEN', bbs)
        self.assertIn('25000 T$=CHR$(13)+"SEND FEEDBACK TO SYSOP', bbs)
        self.assertIn('25100 OPEN14,LD,15:OPEN5,LD,5,DV$(3,1)+":+FEEDBACK,S,A"', bbs)
        self.assertIn('POKE1376,11:SYS1184', bbs)
        self.assertIn('8820 REM SAVE THE UPDATED MESSAGE INDEX', bbs)
        self.assertIn('120 GOTO 500', bbs)
        self.assertIn('550 T$="{clr}HOLD...":GOSUB 63800:GOSUB 63700:GOTO 700', bbs)
        self.assertIn('892 GOTO 10000', bbs)
        self.assertIn('10000 T$=CHR$(13)+"{clr}{white}APOLLO64 BBS V1.1 - COMMANDER X16"', bbs)
        self.assertIn('10050 IF A$="L" THEN GOSUB 62600:GOTO 10000', bbs)
        self.assertIn('62730 ID%=I%:D=0:FOR J=1 TO 18:S$(0,J)=U$(J):NEXT', bbs)
        self.assertIn('10055 IF A$="N" THEN GOSUB 62800:GOTO 10000', bbs)
        self.assertIn('62810 H$=A$:OPEN14,DV,15:OPEN5,DV,5,"0:+USERLOG,S,R"', bbs)
        self.assertIn('62850 IF F$=H$ THEN CLOSE5:CLOSE14:T$="HANDLE ALREADY EXISTS"', bbs)
        self.assertIn('62940 OPEN14,DV,15:OPEN5,DV,5,"0:+USERLOG,S,A"', bbs)
        self.assertIn('62970 FOR J=1 TO 18:PRINT#5,S$(0,J):NEXT', bbs)
        self.assertIn('62990 I%=I%+1:ID%=I%', bbs)
        self.assertIn('3100 IF ID%=0 THEN E=0:RETURN', bbs)
        self.assertIn('3105 GOSUB 63900:IF FE=64 THEN 3115', bbs)
        self.assertIn('R0:+USERLOG.OLD=+USERLOG', bbs)
        self.assertIn('R0:+USERLOG=+USERLOG.NEW', bbs)
        self.assertIn('R0:+USERLOG=+USERLOG.OLD', bbs)
        self.assertIn('ACCOUNT SAVE FAILED', bbs)
        self.assertIn('IF FE=64 THEN 62858', bbs)
        self.assertIn('IF FE=64 THEN 62700', bbs)
        self.assertIn('3800 CLOSE5:OPEN5,DV,5,"0:+USERLOG,S,R"', bbs)
        self.assertIn('63750 OPEN 14,DV,15:OPEN 5,DV,5,"0:+CONFIG,S,R"', bbs)

    def test_original_punter_uses_cx16_gateway_and_uart1(self):
        self.assertIn("STATE_PUNTER_COMMAND", self.memory)
        self.assertIn("apollo_punter_entry:", self.punter)
        self.assertIn("SERIAL_TRY_GET_API", self.punter)
        self.assertIn("SERIAL_PUT_API", self.punter)
        self.assertIn("jsr SERIAL_INIT_API", self.punter)
        self.assertIn("STATE_ABORT_FLAG", self.punter)
        self.assertIn("sta saved_rom_bank", self.punter)
        self.assertIn("sta X16_ROM_BANK", self.punter)
