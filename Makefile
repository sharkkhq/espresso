# Espresso — Cross-Platform, OS-Agnostic ECMAScript Runtime in Sapphire & Hydro

SAPPHIRE  ?= $(HOME)/Projects/sapphire/sapphire
HYDRO     ?= $(HOME)/Projects/sapphire/hydro
BUILD_DIR ?= build
QEMU_A64  ?= qemu-aarch64

UNAME_S := $(shell uname -s)
UNAME_M := $(shell uname -m)
ifeq ($(UNAME_S),Darwin)
  HOST_ABI := darwin_a64
  CODESIGN = codesign -s - -f $@
else ifeq ($(UNAME_M),aarch64)
  HOST_ABI := aapcs64
  CODESIGN = @true
else ifeq ($(UNAME_M),arm64)
  HOST_ABI := aapcs64
  CODESIGN = @true
else
  HOST_ABI := sysv_x64
  CODESIGN = @true
endif

CORE_ASM := espresso/core.asm

.PHONY: all hydro check test test-m0 test-m0-arm64 exe clean

all: hydro check test exe

$(BUILD_DIR):
	@mkdir -p $(BUILD_DIR)

hydro: $(CORE_ASM) tests/m0_core_test.asm

espresso/core.asm: src/core.hydro espresso/rt.asm
	$(HYDRO) compile -t portable $< -o $@

tests/m0_core_test.asm: tests/m0_core_test.hydro espresso/core.asm
	$(HYDRO) compile -t portable $< -o $@

$(BUILD_DIR)/smoke_test_x64: tests/smoke_test.asm espresso/lib.asm espresso/rt.asm $(CORE_ASM) tests/m0_core_test.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target sysv_x64 -o $@ tests/smoke_test.asm
	@chmod +x $@

$(BUILD_DIR)/smoke_test_a64: tests/smoke_test.asm espresso/lib.asm espresso/rt.asm $(CORE_ASM) tests/m0_core_test.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target aapcs64 -o $@ tests/smoke_test.asm
	@chmod +x $@

test-m0: $(BUILD_DIR)/smoke_test_x64
	./$(BUILD_DIR)/smoke_test_x64

test-m0-arm64: $(BUILD_DIR)/smoke_test_a64
	$(QEMU_A64) ./$(BUILD_DIR)/smoke_test_a64

ifeq ($(HOST_ABI),sysv_x64)
test: test-m0 test-m0-arm64
else
test: test-m0-arm64
endif

exe: espresso/lib.asm espresso/rt.asm $(CORE_ASM) tests/exe_smoke.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --emit exe --target sysv_x64 --prune -o $(BUILD_DIR)/espresso_smoke_x64.exe tests/exe_smoke.asm
	$(SAPPHIRE) build --emit exe --target aapcs64  --prune -o $(BUILD_DIR)/espresso_smoke_a64.exe tests/exe_smoke.asm

check: hydro
	$(SAPPHIRE) check --emit exe --prune --target sysv_x64,aapcs64,darwin_a64 --contracts tests/exe_smoke.asm
	$(SAPPHIRE) check --target sysv_x64,aapcs64,darwin_a64 --contracts tests/smoke_test.asm

clean:
	rm -rf $(BUILD_DIR)
