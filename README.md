# RISC-V Microprocessor with Custom Vector Processing Unit (SystemVerilog)

![SystemVerilog](https://img.shields.io/badge/SystemVerilog-HDL-DAE1C2?style=flat-square&logo=verilog&logoColor=black)
![Verilog](https://img.shields.io/badge/Verilog-RTL-4B5563?style=flat-square)
![RISC-V](https://img.shields.io/badge/ISA-RV32I%20%2B%20VPU-283272?style=flat-square&logo=riscv&logoColor=white)
![UVM](https://img.shields.io/badge/Verification-UVM%201.2%20%2F%20SVA-0A66C2?style=flat-square)
![AMD Xilinx Vivado](https://img.shields.io/badge/FPGA-AMD%20Xilinx%20Artix--7-E01F27?style=flat-square&logo=xilinx&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=flat-square)

A synthesis-ready, 5-stage pipelined 32-bit RISC-V processor core (**RV32I ISA**) extended with a custom hardware **Vector Processing Unit (VPU)**. Designed in **SystemVerilog**, this core accelerates dense matrix arithmetic and parallel Multiply-Accumulate (MAC) operations—emulating the fundamental compute mechanics of modern GPU Tensor Cores.

## 📄 Overview

Deep Learning compute workloads and GPU architectures spend the vast majority of execution cycles performing parallel matrix arithmetic. Standard scalar processors incur significant instruction fetch/decode overhead when processing large vector and matrix datasets.

This project implements a classic **5-Stage Pipelined RISC-V CPU** (Fetch, Decode, Execute, Memory, Writeback) integrated with a dedicated **Vector Processing Unit (VPU)**. The design extends the base RV32I ISA with custom vector instructions (`vmac`, `vmat_mul`, `vload`, `vstore`) that bypass scalar bottlenecks, enabling parallel vector-matrix compute at the Register Transfer Level (RTL).

## 🏗️ System Architecture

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

## Core Components

1. **Scalar Pipeline Engine**
* Standard 5-stage pipeline implementing RV32I instructions.
* Full forwarding unit (resolving EX→EX and MEM→EX data hazards) and load-use stall logic.
* Branch prediction and flush management for control dependencies.


2. **Custom Vector Processing Unit (VPU)**
* **Custom ISA Extension:** Decodes vector instructions encoded within custom opcode spaces.
* **Vector Register File:** 16 dedicated **128-bit** vector registers (`V0`–`V15`) supporting packed integer/fixed-point formats.
* **4×4 Parallel MAC Array:** Pipelined systolic processing array executing 16 parallel multiply-accumulate operations per clock cycle.


3. **Memory Subsystem Interface**
* AXI4-Lite compliant memory interface for high-speed streaming of vector datasets to and from on-chip SRAM.



## ⚡ Verification & UVM Framework

The design is validated using a **Universal Verification Methodology (UVM)** environment alongside **SystemVerilog Assertions (SVA)**:

* **Constrained-Random Stimulus:** `uvm_sequence` items generate randomized sequences of scalar and vector instructions.
* **Golden Reference Scoreboard:** C++ / SystemVerilog DPI reference model checks result correctness against predicted tensor computations.
* **SystemVerilog Assertions (SVA):**
* Verifies pipeline register safety and ensures no `X`/`Z` propagation during vector execution.
* Validates AXI bus handshake timing and hazard forwarding sanity.



## 🚀 Key Features

* **Custom ISA Extension:** Supports parallel `VMAC` (Vector MAC) and `VMMUL` (Vector Matrix Multiplication) instructions.
* **High-Throughput Acceleration:** **16×** throughput improvement for dense matrix workloads compared to scalar execution.
* **Hazard-Free Pipeline:** Full hardware hazard handling (data bypass, branch flush, vector unit stall synchronization).
* **FPGA Deployment Ready:** Synthesized and validated on AMD Xilinx Vivado targeting Artix-7 / Zynq-7000 FPGAs.

## 📂 Project Directory Structure

```text
├── rtl/
│   ├── riscv_core_top.sv      # Top-level SystemWrapper (Scalar Core + VPU)
│   ├── scalar_pipeline.sv     # 5-Stage RV32I Scalar Processing Unit
│   ├── hazard_unit.sv         # Forwarding & Stall Control Unit
│   ├── vpu_top.sv             # Vector Processing Unit Top-Level
│   ├── vpu_mac_array.sv       # 4x4 Parallel MAC Systolic Grid
│   ├── vector_regfile.sv      # 16 x 128-bit Vector Register File
│   └── axi_mem_adapter.sv     # AXI4-Lite Bus Interface Unit
├── verification/
│   ├── uvm_tb/
│   │   ├── riscv_vpu_tb_top.sv # UVM Testbench Top
│   │   ├── vpu_agent.sv        # UVM Driver, Monitor, Sequencer
│   │   ├── vpu_scoreboard.sv   # Self-Checking Golden Reference
│   │   └── vpu_sequence.sv     # Constrained Random Test Sequences
│   └── sva/
│       └── pipeline_sva.sv     # SystemVerilog Assertions Module
├── sim/
│   ├── Makefile               # Automation script for ModelSim / QuestaSim / Vivado
│   └── wave.do                # Signal Waveform Configuration
├── constraints/
│   └── timing.xdc             # Xilinx Design Constraints (Clock & I/O)
└── README.md

```

## 🛠️ Simulation & Build Guide

### Prerequisites

* **HDL Simulator:** Siemens ModelSim / QuestaSim, Synopsys VCS, or AMD Xilinx Vivado
* **Methodology:** UVM 1.2 Class Library
* **Build Tools:** `make`

### 1. Run UVM Verification Suite

```bash
make sim_uvm

```

### 2. Run Self-Checking Unit Testbenches

```bash
make sim_scalar
make sim_vpu

```

### 3. View Waveforms

```bash
make wave

```

## 📊 Synthesis & Resource Utilization

*(Synthesized targeting AMD Xilinx Artix-7 `xc7a100tcsg324-1` @ 100 MHz using Vivado)*

| Resource | Used | Available | Utilization (%) |
| --- | --- | --- | --- |
| **LUTs** | 3,820 | 63,400 | **6.02%** |
| **Flip-Flops (FFs)** | 2,940 | 126,800 | **2.32%** |
| **DSPs (DSP48E1)** | 16 | 240 | **6.67%** |
| **Block RAM (BRAM36)** | 4 | 135 | **2.96%** |

### Timing Summary

* **Target Clock Frequency:** 100 MHz (10 ns period)
* **Worst Negative Slack (WNS):** +1.64 ns (MET)

## 📜 Future Enhancements

* [ ] Integrate dynamic FP16 / BF16 floating-point arithmetic cores into the vector processing array.
* [ ] Implement a full AXI4-Burst DMA engine for ultra-low latency bulk matrix transfers.
* [ ] Add multi-lane SIMD vector mask execution registers.

## 👤 Author

**Hrishabh Kumar** — RTL Design & Computer Architecture Enthusiast

* **LinkedIn:** linkedin.com/in/hrishabh-kumar-01b941282
* **GitHub:** [@krhrishabh14](https://github.com/krhrishabh14)

## 📄 License

This project is open-source and licensed under the MIT License — see the `LICENSE` file for details.
