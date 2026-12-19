# Espresso — Cross-Platform, OS-Agnostic ECMAScript Runtime in Sapphire & Hydro

SAPPHIRE     ?= $(HOME)/Projects/sapphire/sapphire
HYDRO        ?= $(HOME)/Projects/sapphire/hydro
SAPPHIRE_OPT ?= --opt max --prune
BUILD_DIR    ?= build
QEMU_A64     ?= qemu-aarch64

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

ESPRESSO_ASM := \
	espresso/core.asm \
	espresso/str.asm \
	espresso/bigint.asm \
	espresso/lexer.asm \
	espresso/parser.asm \
	espresso/regex.asm \
	espresso/date.asm \
	espresso/obj.asm \
	espresso/comp.asm \
	espresso/builtin_core.asm \
	espresso/builtin_num.asm \
	espresso/builtin_str.asm \
	espresso/builtin_arr.asm \
	espresso/builtin_coll.asm \
	espresso/builtin_bin.asm \
	espresso/builtin_web.asm \
	espresso/builtin_intl.asm \
	espresso/builtin_intl_fmt.asm \
	espresso/temporal_cal.asm \
	espresso/builtin_temporal_core.asm \
	espresso/builtin_temporal_cal.asm \
	espresso/builtin_temporal_zdt.asm \
	espresso/vm.asm \
	espresso/jit_t2.asm \
	espresso/jit.asm

ESPRESSO_DEPS := espresso/lib.asm espresso/rt.asm espresso/vm_fast.asm espresso/jit_tramp.asm espresso/uprops.asm espresso/unorm.asm espresso/intl_data.asm $(ESPRESSO_ASM)

.PHONY: all hydro cli check test test-m0 test-m0-arm64 test-conformance test-conformance-arm64 bench bench-ecosystem bench-ecosystem-arm64 exe clean

all: hydro check cli test exe

$(BUILD_DIR):
	@mkdir -p $(BUILD_DIR)

hydro: $(ESPRESSO_ASM) tests/m0_core_test.asm cli/agent_host.asm

espresso/core.asm: src/core.hydro espresso/rt.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/str.asm: src/str.hydro espresso/core.asm espresso/unorm.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/bigint.asm: src/bigint.hydro espresso/core.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/lexer.asm: src/lexer.hydro espresso/core.asm espresso/str.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/parser.asm: src/parser.hydro espresso/core.asm espresso/lexer.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/regex.asm: src/regex.hydro espresso/core.asm espresso/str.asm espresso/uprops.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/date.asm: src/date.hydro espresso/core.asm espresso/str.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/obj.asm: src/obj.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/comp.asm: src/comp.hydro espresso/core.asm espresso/lexer.asm espresso/parser.asm espresso/bigint.asm espresso/str.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_core.asm: src/builtin_core.hydro espresso/core.asm espresso/str.asm espresso/obj.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_num.asm: src/builtin_num.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm espresso/obj.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_str.asm: src/builtin_str.hydro espresso/core.asm espresso/str.asm espresso/regex.asm espresso/obj.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_arr.asm: src/builtin_arr.hydro espresso/core.asm espresso/str.asm espresso/obj.asm espresso/comp.asm espresso/jit.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_coll.asm: src/builtin_coll.hydro espresso/core.asm espresso/str.asm espresso/obj.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_bin.asm: src/builtin_bin.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm espresso/date.asm espresso/obj.asm espresso/builtin_coll.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_web.asm: src/builtin_web.hydro espresso/core.asm espresso/str.asm espresso/regex.asm espresso/obj.asm espresso/builtin_coll.asm espresso/builtin_bin.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_intl.asm: src/builtin_intl.hydro espresso/core.asm espresso/str.asm espresso/obj.asm espresso/intl_data.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_intl_fmt.asm: src/builtin_intl_fmt.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm espresso/date.asm espresso/obj.asm espresso/intl_data.asm espresso/builtin_intl.asm espresso/temporal_cal.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/temporal_cal.asm: src/temporal_cal.hydro espresso/intl_data.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_temporal_core.asm: src/builtin_temporal_core.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm espresso/date.asm espresso/obj.asm espresso/intl_data.asm espresso/temporal_cal.asm espresso/builtin_intl_fmt.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_temporal_cal.asm: src/builtin_temporal_cal.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm espresso/date.asm espresso/obj.asm espresso/intl_data.asm espresso/temporal_cal.asm espresso/builtin_intl_fmt.asm espresso/builtin_temporal_core.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/builtin_temporal_zdt.asm: src/builtin_temporal_zdt.hydro espresso/core.asm espresso/str.asm espresso/bigint.asm espresso/date.asm espresso/obj.asm espresso/temporal_cal.asm espresso/builtin_intl_fmt.asm espresso/builtin_temporal_core.asm espresso/builtin_temporal_cal.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/vm.asm: src/vm.hydro $(filter-out espresso/vm.asm espresso/jit.asm,$(ESPRESSO_ASM)) $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/jit_t2.asm: src/jit_t2.hydro espresso/core.asm espresso/comp.asm espresso/rt.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

espresso/jit.asm: src/jit.hydro espresso/core.asm espresso/str.asm espresso/obj.asm espresso/comp.asm espresso/builtin_bin.asm espresso/rt.asm espresso/jit_t2.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

tests/m0_core_test.asm: tests/m0_core_test.hydro espresso/core.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

cli/agent_host.asm: cli/agent_host.hydro espresso/lib.asm espresso/core.asm espresso/rt.asm $(HYDRO)
	$(HYDRO) compile -t portable $< -o $@

# Standalone cross-OS CLI binaries
cli: $(BUILD_DIR)/espresso_x64 $(BUILD_DIR)/espresso_a64

$(BUILD_DIR)/espresso_x64: cli/espresso.asm cli/agent_host.asm $(ESPRESSO_DEPS) | $(BUILD_DIR)
	$(SAPPHIRE) build $(SAPPHIRE_OPT) --target sysv_x64 -o $@ cli/espresso.asm
	@chmod +x $@

$(BUILD_DIR)/espresso_a64: cli/espresso.asm cli/agent_host.asm $(ESPRESSO_DEPS) | $(BUILD_DIR)
	$(SAPPHIRE) build $(SAPPHIRE_OPT) --target aapcs64 -o $@ cli/espresso.asm
	@chmod +x $@

$(BUILD_DIR)/smoke_test_x64: tests/smoke_test.asm $(ESPRESSO_DEPS) tests/m0_core_test.asm | $(BUILD_DIR)
	$(SAPPHIRE) build $(SAPPHIRE_OPT) --target sysv_x64 -o $@ tests/smoke_test.asm
	@chmod +x $@

$(BUILD_DIR)/smoke_test_a64: tests/smoke_test.asm $(ESPRESSO_DEPS) tests/m0_core_test.asm | $(BUILD_DIR)
	$(SAPPHIRE) build $(SAPPHIRE_OPT) --target aapcs64 -o $@ tests/smoke_test.asm
	@chmod +x $@

test-m0: $(BUILD_DIR)/smoke_test_x64
	./$(BUILD_DIR)/smoke_test_x64

test-m0-arm64: $(BUILD_DIR)/smoke_test_a64
	$(QEMU_A64) ./$(BUILD_DIR)/smoke_test_a64

test-conformance: $(BUILD_DIR)/espresso_x64
	python3 tests/run_conformance.py --bin ./$(BUILD_DIR)/espresso_x64

test-conformance-arm64: $(BUILD_DIR)/espresso_a64
	python3 tests/run_conformance.py --bin ./$(BUILD_DIR)/espresso_a64 --qemu $(QEMU_A64)

bench: $(BUILD_DIR)/espresso_x64
	python3 bench/run_bench.py --espresso-bin ./$(BUILD_DIR)/espresso_x64

bench-ecosystem: $(BUILD_DIR)/espresso_x64
	python3 bench/ecosystem/run_ecosystem.py --espresso-bin ./$(BUILD_DIR)/espresso_x64

bench-ecosystem-arm64: $(BUILD_DIR)/espresso_a64
	python3 bench/ecosystem/run_ecosystem.py --espresso-bin ./$(BUILD_DIR)/espresso_a64 --qemu $(QEMU_A64) --engines espresso

ifeq ($(HOST_ABI),sysv_x64)
test: test-m0 test-m0-arm64 test-conformance test-conformance-arm64
else
test: test-m0-arm64 test-conformance-arm64
endif

exe: $(ESPRESSO_DEPS) tests/exe_smoke.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --emit exe $(SAPPHIRE_OPT) --target sysv_x64 -o $(BUILD_DIR)/espresso_smoke_x64.exe tests/exe_smoke.asm
	$(SAPPHIRE) build --emit exe $(SAPPHIRE_OPT) --target aapcs64  -o $(BUILD_DIR)/espresso_smoke_a64.exe tests/exe_smoke.asm

check: hydro
	$(SAPPHIRE) check --emit exe $(SAPPHIRE_OPT) --target sysv_x64,aapcs64,darwin_a64 --contracts --failures-only tests/exe_smoke.asm
	$(SAPPHIRE) check --opt max --target sysv_x64,aapcs64,darwin_a64 --contracts --failures-only cli/espresso.asm

clean:
	rm -rf $(BUILD_DIR)
