# Needs Verilator 5 or newer, make, a C++ compiler and Python 3.
VERILATOR ?= verilator
PREFIX    ?= riscv64-unknown-elf-
JOBS      ?= 4
COUNT     ?= 500

RTL = ../rtl/rv_pkg.sv ../rtl/alu.sv ../rtl/regfile.sv ../rtl/decoder.sv \
      ../rtl/vector_regfile.sv ../rtl/mac_array.sv ../rtl/rv32_vpu_core.sv
PROGRAMS = vector_ops matmul_vector matmul_scalar

.PHONY: all lint test unit programs random riscv-tests hex clean
all: lint test

lint:
	$(VERILATOR) --lint-only -Wall -sv --top-module rv32_vpu_core $(RTL)

work/%/sim: ../tb/%.sv $(RTL)
	@mkdir -p work
	$(VERILATOR) --binary --timing --assert -sv -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND -j $(JOBS) \
	  --top-module $* --Mdir work/$* -o sim $(RTL) $< > work/$*.log 2>&1 || (cat work/$*.log; false)

test: unit programs random

unit: work/tb_vector_regfile/sim work/tb_mac_array/sim
	work/tb_vector_regfile/sim +verilator+quiet
	work/tb_mac_array/sim +verilator+quiet

programs: work/tb_core/sim
	@for p in $(PROGRAMS); do $< +hex=../programs/$$p.hex +check +verilator+quiet || exit 1; done

random: work/tb_core/sim
	python3 ../tests/random_test.py $< --count $(COUNT) --jobs $(JOBS)

# Official RISC-V tests. Downloads them, and needs the RISC-V binutils.
riscv-tests: work/tb_core/sim
	PREFIX=$(PREFIX) ../tests/run_riscv_tests.sh $<

# Reassemble programs/*.hex. Needs the RISC-V binutils.
hex: $(PROGRAMS:%=../programs/%.hex)

../programs/%.hex: ../programs/%.S $(wildcard ../programs/*.inc)
	@mkdir -p work
	gcc -E -P -x assembler-with-cpp -I ../programs $< > work/$*.s
	$(PREFIX)as -march=rv32i -mabi=ilp32 -o work/$*.o work/$*.s
	$(PREFIX)ld -m elf32lriscv --no-relax -Ttext=0 -o work/$*.elf work/$*.o
	$(PREFIX)objcopy -O binary work/$*.elf work/$*.bin
	python3 ../tests/bin2hex.py work/$*.bin $@

clean:
	rm -rf work obj_dir *.vcd
