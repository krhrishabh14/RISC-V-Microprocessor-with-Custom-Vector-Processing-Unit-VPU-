# RISC-V Processor with a Vector Unit (SystemVerilog)

A 5-stage RV32I core with a small vector unit for 4×4 integer matrix work. It runs in simulation and has not been synthesised for an FPGA.

```text
IF --> ID --> EX --> MEM --> WB
       |      |
       |      +-- ALU, branches, 4 vector lanes, 4x4 MAC array
       +--------- decoder, 32 scalar registers, 16 vector registers
```

## Features

- All RV32I instructions. `FENCE` does nothing, and `ECALL`/`EBREAK` stop the core
- Forwarding to EX, with one stall cycle after a load and two lost cycles per taken branch
- 16 vector registers of 128 bits
- A MAC array with 16 cells that multiplies two signed 8-bit 4×4 matrices in four cycles

## Vector instructions

They use the `custom-0` opcode. `programs/vector.inc` has assembler macros for them. This is not the standard RISC-V "V" extension.

| Instruction | Effect |
| --- | --- |
| `vlw vd, imm(rs1)` / `vsw vs, imm(rs1)` | Load or store 16 aligned bytes |
| `vadd`, `vsub`, `vmul` | Four 32-bit lanes |
| `vmclr` | Clear the MAC array |
| `vmmac vs1, vs2` | Add the matrix product of vs1 and vs2 to the array |
| `vmrow vd, row` | Copy one row of 32-bit results to a vector register |

## Run the tests

You need Verilator 5, make, a C++ compiler and Python 3.

```bash
cd sim
make lint
make test
```

`make test` runs unit tests for the vector register file and the MAC array, three programs, and 500 random programs. The random ones are compared with a separate Python model of the instruction set (`tests/iss.py`): registers, memory and instruction count must all match.

`make riscv-tests` downloads and runs 41 of the official `rv32ui` tests, and all 41 pass. It also needs the `riscv64-unknown-elf` binutils. Two tests are left out: `fence_i` needs an extension this core does not have, and `ma_data` needs misaligned accesses, which stop this core.

## Matrix multiply

One 4×4 product, including the code that checks the result:

| Program | Instructions | Cycles |
| --- | --- | --- |
| `matmul_scalar` | 1,934 | 2,742 |
| `matmul_vector` | 137 | 223 |

The scalar version has to multiply by shifting and adding, because RV32I has no multiply instruction. A core with the M extension would narrow the gap.

## Known limits

- No CSRs, interrupts or trap handlers: an illegal instruction or misaligned access stops the core and raises `trapped`
- Both memories must answer reads in the same cycle, so block RAM or a cache would need pipeline changes

## Author

**Hrishabh Kumar** · [GitHub](https://github.com/krhrishabh14) · [LinkedIn](https://www.linkedin.com/in/hrishabh-kumar-01b941282)
