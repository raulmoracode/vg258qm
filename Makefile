CC := clang
CFLAGS ?= -fobjc-arc -O2 -Wall -Wextra -Wno-deprecated-declarations
BIN_DIR := bin
SRC_DIR := src
EDID := edid/vg258qm_edid.bin
IOKIT_FRAMEWORKS := -framework Foundation -framework IOKit
CG_FRAMEWORKS := -framework Foundation -framework CoreGraphics

.PHONY: all build test check probe modes apply dry-run reset install-agent uninstall-agent clean

all: build

build: $(BIN_DIR)/force_edid $(BIN_DIR)/edid_probe $(BIN_DIR)/list_modes

$(BIN_DIR):
	mkdir -p $(BIN_DIR)

$(BIN_DIR)/force_edid: $(SRC_DIR)/force_edid.m | $(BIN_DIR)
	$(CC) $(CFLAGS) $(IOKIT_FRAMEWORKS) -o $@ $<

$(BIN_DIR)/edid_probe: $(SRC_DIR)/edid_probe.m | $(BIN_DIR)
	$(CC) $(CFLAGS) $(IOKIT_FRAMEWORKS) -o $@ $<

$(BIN_DIR)/list_modes: $(SRC_DIR)/list_modes.m | $(BIN_DIR)
	$(CC) $(CFLAGS) $(CG_FRAMEWORKS) -o $@ $<

test: build
	python3 tests/test_edid.py
	bash -n scripts/install_launchagent.sh scripts/uninstall_launchagent.sh

check: test

probe: build
	./$(BIN_DIR)/edid_probe

modes: build
	./$(BIN_DIR)/list_modes

apply: build
	./$(BIN_DIR)/force_edid $(EDID)

dry-run: build
	./$(BIN_DIR)/force_edid $(EDID) --dry-run

reset: build
	./$(BIN_DIR)/force_edid --reset

install-agent: build
	./scripts/install_launchagent.sh

uninstall-agent:
	./scripts/uninstall_launchagent.sh

clean:
	rm -rf $(BIN_DIR)
