# RISC-V Processor with a Vector Unit (SystemVerilog)

A planned 5-stage RV32I core with a small vector unit for matrix multiply-accumulate work.

> **Status: early.** Only the vector register file is written. The scalar pipeline, the vector MAC array and the testbenches are not.

## What's here

- `rtl/vector_regfile.sv`: 16 registers of 128 bits, with one write port and two read ports
- `sim/Makefile`: a Verilator lint check

```bash
cd sim
make lint
```

## Planned architecture

```text
+-------------+     +-------------+     +-------------+     +-------------+     +-------------+
|   Fetch     | --> |   Decode    | --> |   Execute   | --> |   Memory    | --> |  Writeback  |
|   (IF)      |     |   (ID)      |     |   (EX)      |     |   (MEM)     |     |   (WB)      |
+-------------+     +------+------+     +------+------+     +-------------+     +-------------+
                           |                   |
                           v                   v
                    +--------------+    +--------------+
                    | Vector Decoder|   | Vector Regs  |
                    |  & Custom ISA|    | (V0 - V15)   |
                    +-------+------+    +------+-------+
                            |                  |
                            +--------+---------+
                                     |
                                     v
                            +------------------+
                            | Vector Processing|
                            |  Unit (4x4 MAC)  |
                            +------------------+

```

## Next steps

- [ ] Write a testbench for the vector register file
- [ ] Build the scalar 5-stage pipeline
- [ ] Add the 4×4 MAC array and the custom vector instructions

## Author

**Hrishabh Kumar** · [GitHub](https://github.com/krhrishabh14) · [LinkedIn](https://www.linkedin.com/in/hrishabh-kumar-01b941282)
