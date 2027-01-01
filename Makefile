PYTHON ?= python3
TASS_VERSION := 1.60.3243
TASS_DIR := .tools/64tass-$(TASS_VERSION)
TASS ?= $(TASS_DIR)/64tass
TASS_SHA256 := 293d07eee73e0c6053fed60b65ed6f0559c7266f703b8ded92b25f2817c50ac8

.PHONY: all sdcard clean

ifeq ($(TASS),$(TASS_DIR)/64tass)
all: $(TASS_DIR)/64tass
endif

all: build/apollox16.prg

build/apollox16.prg: src/apollox16.asm
	mkdir -p build
	"$(TASS)" --m65c02 -q --cbm-prg -Wall -Werror -o $@ $<

# Assemble a ready-to-copy SD-card directory. Display files must sit beside
# APOLLOX16.PRG in the card root because the BBS opens them by filename.
sdcard: all
	rm -rf build/sdcard
	mkdir -p build/sdcard
	cp build/apollox16.prg build/sdcard/APOLLOX16.PRG
	cp assets/* build/sdcard/

ifeq ($(TASS),$(TASS_DIR)/64tass)
$(TASS_DIR)/64tass:
	mkdir -p .tools
	curl -fLsS --retry 3 https://deb.debian.org/debian/pool/main/6/64tass/64tass_$(TASS_VERSION).orig.tar.xz -o .tools/64tass.tar.xz
	echo "$(TASS_SHA256)  .tools/64tass.tar.xz" | shasum -a 256 -c -
	tar -xf .tools/64tass.tar.xz -C .tools
	$(MAKE) -C $(TASS_DIR)
endif

clean:
	rm -rf build/apollox16.prg build/sdcard
