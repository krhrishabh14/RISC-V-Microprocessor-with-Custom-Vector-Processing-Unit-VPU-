// Minimal environment for running riscv-tests on a core without CSRs.
// The program ends with ECALL, and a0 = 0 means every case passed.
#ifndef _ENV_RV32_VPU_H
#define _ENV_RV32_VPU_H
#define RVTEST_RV32U
#define RVTEST_RV64U
#define TESTNUM gp
#define RVTEST_CODE_BEGIN .text; .globl _start; _start: li TESTNUM, 0;
#define RVTEST_CODE_END
#define RVTEST_PASS li a0, 0; ecall
#define RVTEST_FAIL mv a0, TESTNUM; ecall
#define EXTRA_DATA
#define RVTEST_DATA_BEGIN .balign 16;
#define RVTEST_DATA_END
#endif
