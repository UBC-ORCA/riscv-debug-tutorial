###############################################################
#Debug testbench, same structure as cva5.mak
#Usage, from WSL in the cva5 directory:
#   make -f tools/cva5_debug.mak run-debug-test TEST=halt_basic
CVA5_DIR?=$(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
VERILATOR_DIR=$(CVA5_DIR)/test_benches/verilator
DEBUG_TEST_DIR=$(VERILATOR_DIR)/debug

# Sources for verilator
CVA5_HW_SRCS = $(addprefix $(CVA5_DIR)/, $(shell cat $(CVA5_DIR)/tools/compile_order))
CVA5_DEBUG_SIM_SRCS = $(addprefix $(VERILATOR_DIR)/, CVA5Tracer.cc SimMem.cc AXIMem.cc cva5_debug_sim.cc)
CVA5_DEBUG_SIM_TOP = $(VERILATOR_DIR)/cva5_debug_sim.sv

#Simulation Binary Name
CVA5_DEBUG_SIM_DIR?=$(VERILATOR_DIR)/build/debug_sim
CVA5_DEBUG_SIM?=$(CVA5_DEBUG_SIM_DIR)/cva5-debug-sim
DEBUG_RUN_DIR?=$(VERILATOR_DIR)/build/debug_runs

#AXI DDR Parameters
#Deterministic memory timing, so every run of a test takes the same cycles
DETERMINISTIC=1

CFLAGS = -g0 -O3 -std=c++14 -march=native -DDETERMINISTIC=$(DETERMINISTIC) -DDEBUG_HALT_ADDR=0x$(HALT_ADDR)U

#Verilator
################################################################################
VERILATOR_LINT_IGNORE= -Wno-LITENDIAN -Wno-SYMRSVDWORD
VERILATOR_CFLAGS = --trace-fst --trace-structs --CFLAGS "$(CFLAGS)  -D TRACE_ON -D PC_TRACE_ON"

#Test programs
################################################################################
RISCV_PREFIX?=riscv64-unknown-elf-
RISCV_ARCH = -march=rv32im_zicsr -mabi=ilp32
#Must match DEBUG_SIM_CONFIG in cva5_debug_sim.sv
HALT_ADDR = 80001000
EXCEPTION_ADDR = 80001008

TEST_OUT = $(DEBUG_RUN_DIR)/$(TEST)

#Runs the simulator in a directory and reports PASS or FAIL
#1: run directory, 2: extra simulator arguments, 3: run name
define run_sim
	@mkdir -p $(1); cd $(1) || exit 1; \
	status=0; \
	timeout 60 $(CVA5_DEBUG_SIM) run.log $(TEST_OUT)/$(TEST).hex wave.fst pc.log $(2) > sim.out 2>&1 || status=$$?; \
	grep "^DEBUG" sim.out || true; \
	if [ $$status -ne 0 ]; then \
		echo "FAIL $(3): simulator exit $$status, see $(1)/sim.out"; exit 1; \
	elif grep -q "Error" sim.out; then \
		echo "FAIL $(3): $$(grep -m 1 -A 1 "Error" sim.out | tail -1)"; exit 1; \
	else \
		echo "PASS $(3)"; \
	fi
endef

##################################################################################

#Build CVA5 Debug Sim
$(CVA5_DEBUG_SIM): $(CVA5_HW_SRCS) $(CVA5_DEBUG_SIM_SRCS) $(CVA5_DEBUG_SIM_TOP) $(wildcard $(VERILATOR_DIR)/*.h)
	mkdir -p $(CVA5_DEBUG_SIM_DIR)
	verilator --cc --exe --Mdir $(CVA5_DEBUG_SIM_DIR) --assert \
		-o cva5-debug-sim \
		$(VERILATOR_LINT_IGNORE) $(VERILATOR_CFLAGS) \
		$(CVA5_DEBUG_SIM_SRCS) \
		$(CVA5_HW_SRCS) $(CVA5_DEBUG_SIM_TOP) --top-module cva5_debug_sim --prefix Vcva5_sim
	$(MAKE) -C $(CVA5_DEBUG_SIM_DIR) -f Vcva5_sim.mk

#Assemble and run one test program from test_benches/verilator/debug
.PHONY: run-debug-test
run-debug-test: $(CVA5_DEBUG_SIM)
	@test -n "$(TEST)" || { echo "Usage: make -f tools/cva5_debug.mak run-debug-test TEST=halt_basic"; exit 1; }
	mkdir -p $(TEST_OUT)
	$(RISCV_PREFIX)gcc $(RISCV_ARCH) -nostdlib -nostartfiles -Wl,-Ttext=0x80000000 \
		-o $(TEST_OUT)/$(TEST).elf $(DEBUG_TEST_DIR)/$(TEST).S
	@rom_halt=$$($(RISCV_PREFIX)nm $(TEST_OUT)/$(TEST).elf | awk '$$3 == "debug_rom_halt" {print $$1}'); \
	rom_exception=$$($(RISCV_PREFIX)nm $(TEST_OUT)/$(TEST).elf | awk '$$3 == "debug_rom_exception" {print $$1}'); \
	if [ "$$rom_halt" != "$(HALT_ADDR)" ] || [ "$$rom_exception" != "$(EXCEPTION_ADDR)" ]; then \
		echo "FAIL: debug ROM at $$rom_halt and $$rom_exception, expected $(HALT_ADDR) and $(EXCEPTION_ADDR)"; exit 1; \
	fi
	$(RISCV_PREFIX)objcopy -O binary $(TEST_OUT)/$(TEST).elf $(TEST_OUT)/$(TEST).bin
	@printf '%s' "$$(od -An -tx4 -v -w4 $(TEST_OUT)/$(TEST).bin | tr -d ' ')" > $(TEST_OUT)/$(TEST).hex
	$(call run_sim,$(TEST_OUT)/reference,,reference)

#Privilege the program is halted in, checked against dcsr.prv: 3 is M, 0 is U
EXPECT_PRV ?= 3
#Debug entries the run must see: the halt request plus any step, trigger or ebreak entries after it
EXPECT_ENTRIES ?= 1

#Same test, with one halt request HALT_CYCLE cycles after reset, checked against the reference run
.PHONY: run-halt-test
run-halt-test: run-debug-test
	@test -n "$(HALT_CYCLE)" || { echo "Usage: make -f tools/cva5_debug.mak run-halt-test TEST=halt_basic HALT_CYCLE=40"; exit 1; }
	$(call run_sim,$(TEST_OUT)/halt_$(HALT_CYCLE),+halt_cycle=$(HALT_CYCLE) +expect_prv=$(EXPECT_PRV) +expect_entries=$(EXPECT_ENTRIES) +reference=$(TEST_OUT)/reference/pc.log,halt at cycle $(HALT_CYCLE))

#Same test, halted once per run at every cycle from HALT_FROM to HALT_TO
#Passing runs are deleted, failing runs are kept in sweep/halt_N for the waveform
.PHONY: run-halt-sweep
run-halt-sweep: run-debug-test
	@test -n "$(HALT_FROM)" -a -n "$(HALT_TO)" || { echo "Usage: make -f tools/cva5_debug.mak run-halt-sweep TEST=halt_inflight HALT_FROM=1 HALT_TO=200"; exit 1; }
	@rm -rf $(TEST_OUT)/sweep; pass=0; fail=0; \
	for c in $$(seq $(HALT_FROM) $(HALT_TO)); do \
		dir=$(TEST_OUT)/sweep/halt_$$c; mkdir -p $$dir; \
		if (cd $$dir && timeout 60 $(CVA5_DEBUG_SIM) run.log $(TEST_OUT)/$(TEST).hex wave.fst pc.log +halt_cycle=$$c +expect_prv=$(EXPECT_PRV) +expect_entries=$(EXPECT_ENTRIES) +reference=$(TEST_OUT)/reference/pc.log > sim.out 2>&1) && ! grep -q "Error" $$dir/sim.out; then \
			pass=$$((pass + 1)); rm -rf $$dir; \
		else \
			fail=$$((fail + 1)); echo "FAIL halt at cycle $$c: $$(grep -m 1 "FAILED\|Error" $$dir/sim.out)"; \
		fi; \
	done; \
	echo "Sweep $(HALT_FROM) to $(HALT_TO): $$pass pass, $$fail fail"; \
	test $$fail -eq 0

#Random regression
################################################################################
#SEEDS random RV32IM programs from tools/gen_random_debug_test.py, starting at SEED_START
#Each runs once with no halt as the reference, then HALTS times with one halt request at a cycle picked from the seed
#Every halted run must match the reference PC trace and the reference final registers
#Passing runs are deleted, failing runs are kept in random/random_SEED/halt_N for the waveform
SEED_START ?= 1
SEEDS ?= 3
HALTS ?= 20
#Instructions in each random program body
RANDOM_LENGTH ?= 600
#No halt is requested in the last cycles of the reference, so every halt is taken before the program ends
RANDOM_HALT_MARGIN ?= 100
RANDOM_TEST_DIR = $(DEBUG_TEST_DIR)/random
RANDOM_RUN_DIR = $(DEBUG_RUN_DIR)/random

.PHONY: run-random-debug
run-random-debug: $(CVA5_DEBUG_SIM)
	@mkdir -p $(RANDOM_TEST_DIR); total_pass=0; total_fail=0; \
	for seed in $$(seq $(SEED_START) $$(($(SEED_START) + $(SEEDS) - 1))); do \
		name=random_$$seed; out=$(RANDOM_RUN_DIR)/$$name; \
		rm -rf $$out; mkdir -p $$out/reference; \
		python3 $(CVA5_DIR)/tools/gen_random_debug_test.py --seed $$seed --length $(RANDOM_LENGTH) --out $(RANDOM_TEST_DIR)/$$name.S || exit 1; \
		$(RISCV_PREFIX)gcc $(RISCV_ARCH) -nostdlib -nostartfiles -Wl,-Ttext=0x80000000 -o $$out/$$name.elf $(RANDOM_TEST_DIR)/$$name.S || exit 1; \
		rom_halt=$$($(RISCV_PREFIX)nm $$out/$$name.elf | awk '$$3 == "debug_rom_halt" {print $$1}'); \
		rom_exception=$$($(RISCV_PREFIX)nm $$out/$$name.elf | awk '$$3 == "debug_rom_exception" {print $$1}'); \
		if [ "$$rom_halt" != "$(HALT_ADDR)" ] || [ "$$rom_exception" != "$(EXCEPTION_ADDR)" ]; then \
			echo "FAIL seed $$seed: debug ROM at $$rom_halt and $$rom_exception, expected $(HALT_ADDR) and $(EXCEPTION_ADDR)"; exit 1; \
		fi; \
		$(RISCV_PREFIX)objcopy -O binary $$out/$$name.elf $$out/$$name.bin; \
		printf '%s' "$$(od -An -tx4 -v -w4 $$out/$$name.bin | tr -d ' ')" > $$out/$$name.hex; \
		if ! (cd $$out/reference && timeout 60 $(CVA5_DEBUG_SIM) run.log $$out/$$name.hex wave.fst pc.log +regs_out=regs.txt > sim.out 2>&1) || grep -q "Error" $$out/reference/sim.out; then \
			echo "FAIL seed $$seed: reference run failed, see $$out/reference/sim.out"; total_fail=$$((total_fail + 1)); continue; \
		fi; \
		cycles=$$(sed -n 's/^DEBUG: \([0-9]*\) cycles.*/\1/p' $$out/reference/sim.out); \
		pass=0; fail=0; \
		for c in $$(python3 $(CVA5_DIR)/tools/gen_random_debug_test.py --seed $$seed --halts $(HALTS) --max-cycle $$((cycles - $(RANDOM_HALT_MARGIN)))); do \
			dir=$$out/halt_$$c; mkdir -p $$dir; \
			if (cd $$dir && timeout 60 $(CVA5_DEBUG_SIM) run.log $$out/$$name.hex wave.fst pc.log +halt_cycle=$$c +reference=$$out/reference/pc.log +regs_out=regs.txt +regs_ref=$$out/reference/regs.txt > sim.out 2>&1) && ! grep -q "Error" $$dir/sim.out; then \
				pass=$$((pass + 1)); rm -rf $$dir; \
			else \
				fail=$$((fail + 1)); echo "FAIL seed $$seed halt at cycle $$c: $$(grep -m 1 "FAILED\|Error" $$dir/sim.out)"; \
			fi; \
		done; \
		echo "Seed $$seed: $$pass pass, $$fail fail, reference $$cycles cycles"; \
		total_pass=$$((total_pass + pass)); total_fail=$$((total_fail + fail)); \
		if [ $$fail -eq 0 ]; then rm -rf $$out; fi; \
	done; \
	echo "Random $(SEEDS) seeds from $(SEED_START), $(HALTS) halts each: $$total_pass pass, $$total_fail fail"; \
	test $$total_fail -eq 0

#Open a run's waveform with the debug signals already added, RUN is reference or halt_N
.PHONY: waves
waves:
	@test -n "$(TEST)" -a -n "$(RUN)" || { echo "Usage: make -f tools/cva5_debug.mak waves TEST=halt_basic RUN=halt_100"; exit 1; }
	cd $(DEBUG_TEST_DIR) && gtkwave $(TEST_OUT)/$(RUN)/wave.fst debug_waves.gtkw

.PHONY: clean-cva5-debug-sim
clean-cva5-debug-sim:
	rm -rf $(CVA5_DEBUG_SIM_DIR) $(DEBUG_RUN_DIR)
