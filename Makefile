PYTHON ?= python3
TASS_VERSION := 1.60.3243
TASS_DIR := .tools/64tass-$(TASS_VERSION)
TASS ?= $(TASS_DIR)/64tass
TASS_SHA256 := 293d07eee73e0c6053fed60b65ed6f0559c7266f703b8ded92b25f2817c50ac8

.PHONY: all clean

all: build/apollox16.prg

ifeq ($(TASS),$(TASS_DIR)/64tass)
all: $(TASS_DIR)/64tass
endif

build/apollox16.prg: src/apollox16.asm
	mkdir -p build
	"$(TASS)" --m65c02 -q --cbm-prg -Wall -Werror -o $@ $<

ifeq ($(TASS),$(TASS_DIR)/64tass)
$(TASS_DIR)/64tass:
	mkdir -p .tools
	curl -fLsS --retry 3 https://deb.debian.org/debian/pool/main/6/64tass/64tass_$(TASS_VERSION).orig.tar.xz -o .tools/64tass.tar.xz
	echo "$(TASS_SHA256)  .tools/64tass.tar.xz" | shasum -a 256 -c -
	tar -xf .tools/64tass.tar.xz -C .tools
	$(MAKE) -C $(TASS_DIR)
endif

clean:
	rm -f build/apollox16.prg
