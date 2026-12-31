PYTHON ?= python3
VICE ?= x64sc
TASS_VERSION := 1.60.3243
TASS_DIR := .tools/64tass-$(TASS_VERSION)
TASS ?= $(TASS_DIR)/64tass
TASS_SHA256 := 293d07eee73e0c6053fed60b65ed6f0559c7266f703b8ded92b25f2817c50ac8

.PHONY: all test classic smoke integrity stability correctness y2k run cx16-serial cx16-gateway cx16-state cx16-data cx16-punter cx16-interface cx16-boot cx16-core cx16-test

# Refresh the distribution disk, even if an emulator has written to it.
all:
	mkdir -p build
	"$(TASS)" -q --cbm-prg -Wall -Werror --labels=build/interface.lbl -o build/interface.prg src/interface.asm
	"$(TASS)" -q --cbm-prg -Wall -Werror --labels=build/punter.lbl -o build/punter.prg src/punter.asm
	$(PYTHON) -m tools.build

# A local, pinned toolchain. Set TASS=64tass to use an existing installation.
ifeq ($(TASS),$(TASS_DIR)/64tass)
all: $(TASS_DIR)/64tass
cx16-serial cx16-gateway cx16-state cx16-data cx16-punter cx16-interface cx16-boot: $(TASS_DIR)/64tass
endif

$(TASS_DIR)/64tass:
	mkdir -p .tools
	curl -fLsS --retry 3 https://deb.debian.org/debian/pool/main/6/64tass/64tass_$(TASS_VERSION).orig.tar.xz -o .tools/64tass.tar.xz
	echo "$(TASS_SHA256)  .tools/64tass.tar.xz" | shasum -a 256 -c -
	tar -xf .tools/64tass.tar.xz -C .tools
	$(MAKE) -C $(TASS_DIR)

test: all
	$(PYTHON) -m unittest discover -s tests -v

classic: test
	$(PYTHON) -m tools.classic

smoke: all
	$(PYTHON) -m tools.smoke "$(VICE)"

integrity: all
	$(PYTHON) -m tools.integrity "$(VICE)"

stability: all
	$(PYTHON) -m tools.stability "$(VICE)"

correctness: all
	$(PYTHON) -m tools.correctness "$(VICE)"

y2k: all
	$(PYTHON) -m tools.y2k "$(VICE)"

# Each session gets its own writable disk, safe from subsequent builds.
run: all
	@set -e; command -v "$(VICE)" >/dev/null || { echo "Install VICE or set VICE=/path/to/x64sc"; exit 1; }; \
	dir=$$(mktemp -d build/session.XXXXXX); \
	cp build/apollo64.d64 "$$dir/apollo64.d64"; \
	echo "Session disk: $$dir/apollo64.d64"; \
	"$(VICE)" -ntsc -autostart "$$dir/apollo64.d64"

# Commander X16 fixed-RAM foundation; independent of the C64 disk build.
cx16-core: cx16-gateway cx16-state cx16-serial cx16-data cx16-interface cx16-punter

cx16-test: cx16-boot
	$(PYTHON) -m unittest discover -s tests -p 'test_cx16.py' -v

cx16-gateway:
	mkdir -p build
	"$(TASS)" -q -Wall -Werror --labels=build/cx16-gateway.lbl -o build/cx16-gateway.bin cx16/bank_gateway.asm
	"$(TASS)" -q --cbm-prg -Wall -Werror -o build/cx16-gateway.prg cx16/bank_gateway.asm

cx16-state:
	mkdir -p build
	"$(TASS)" -q -Wall -Werror --labels=build/cx16-state.lbl -o build/cx16-state.bin cx16/apollo_state.asm
	"$(TASS)" -q --cbm-prg -Wall -Werror -o build/cx16-state.prg cx16/apollo_state.asm

cx16-serial:
	mkdir -p build
	"$(TASS)" -q -Wall -Werror --labels=build/cx16-serial.lbl -o build/cx16-serial.bin cx16/serial_uart.asm
	"$(TASS)" -q --cbm-prg -Wall -Werror -o build/cx16-serial.prg cx16/serial_uart.asm

cx16-data:
	mkdir -p build
	"$(TASS)" -q -Wall -Werror --labels=build/cx16-data.lbl -o build/cx16-data.bin cx16/data_bank.asm
	"$(TASS)" -q --cbm-prg -Wall -Werror -o build/cx16-data.prg cx16/data_bank.asm

# The original Apollo Punter protocol, assembled for bank 2 with UART1 transport.
cx16-punter:
	mkdir -p build
	"$(TASS)" -q -D APOLLO_CX16=1 -Wall -Werror --labels=build/cx16-punter.lbl -o build/cx16-punter.bin src/punter.asm

cx16-interface:
	mkdir -p build
	"$(TASS)" -q -D APOLLO_CX16=1 -Wall -Werror --labels=build/cx16-interface.lbl -o build/cx16-interface.bin src/interface.asm
	"$(TASS)" -q -D APOLLO_CX16=1 --cbm-prg -Wall -Werror -o build/cx16-interface.prg src/interface.asm

# A single self-contained PRG embeds and installs every module before launch.
cx16-boot: cx16-core
	"$(TASS)" -q --cbm-prg -Wall -Werror --labels=build/cx16-boot.lbl -o build/cx16-boot.prg cx16/boot.asm
