// Vector add, subtract and multiply, with every result used straight away.
#include "vector.inc"
.globl _start
_start:
    la   a0, in
    la   a2, result
    vlw  1, 0, a0
    vlw  2, 16, a0
    vadd 3, 1, 2
    vsub 4, 3, 2            // back to v1
    vmul 5, 4, 3            // v1 * (v1 + v2)
    vsw  5, 0, a2
    la   t1, expected
    li   t2, 4
    li   a0, 0
compare:
    lw   t3, 0(a2)
    lw   t4, 0(t1)
    beq  t3, t4, same
    addi a0, a0, 1
same:
    addi a2, a2, 4
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, compare
    ecall
.balign 16
in:       .word 1, -2, 300000, 0x7fffffff
          .word 5, 7, 400000, 1
expected: .word 0x6, 0xfffffff6, 0xe4f9b400, 0x80000000
result:   .zero 16
