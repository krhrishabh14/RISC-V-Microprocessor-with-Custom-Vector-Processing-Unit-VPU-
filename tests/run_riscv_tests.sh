#!/usr/bin/env bash
# Run the official rv32ui tests: run_riscv_tests.sh SIMULATOR
# Needs git and the riscv64-unknown-elf binutils (set PREFIX for another name).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sim=$(realpath "$1")
PREFIX=${PREFIX:-riscv64-unknown-elf-}
work=$here/../sim/work/riscv-tests
[ -d "$work/src" ] || git clone -q --depth 1 https://github.com/riscv-software-src/riscv-tests "$work/src"

# Left out: fence_i needs Zifencei, and ma_data needs misaligned accesses.
tests="simple add addi and andi auipc beq bge bgeu blt bltu bne fence jal jalr lb lbu
lh lhu lw ld_st st_ld lui or ori sb sh sll slli slt slti sltiu sltu sra srai srl srli
sub sw xor xori"
fail=0 count=0
for t in $tests; do
	src=$work/src/isa/rv32ui/$t.S
	[ -f "$src" ] || { echo "missing test: $t"; fail=1; continue; }
	gcc -E -D__riscv_xlen=32 -x assembler-with-cpp -I "$here" -I "$work/src/isa/macros/scalar" "$src" > "$work/$t.s"
	"${PREFIX}as" -march=rv32i -mabi=ilp32 -o "$work/$t.o" "$work/$t.s"
	"${PREFIX}ld" -m elf32lriscv --no-relax -Ttext=0 -Tdata=0x4000 -o "$work/$t.elf" "$work/$t.o"
	"${PREFIX}objcopy" -O binary "$work/$t.elf" "$work/$t.bin"
	python3 "$here/bin2hex.py" "$work/$t.bin" "$work/$t.hex"
	"$sim" "+hex=$work/$t.hex" +check +verilator+quiet || fail=1
	count=$((count + 1))
done
[ $fail = 0 ] && echo "PASS all $count rv32ui tests"
exit $fail
