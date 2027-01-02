// The same product in plain RV32I. There is no multiply instruction, so each
// multiplication is a shift-and-add loop over the eight bits of |b|.
.globl _start
_start:
    la   a0, mat_a
    la   a1, mat_b
    la   a2, result
    li   s0, 4              // rows left
row:
    li   s1, 4              // columns left
    mv   s2, a1             // column of B
col:
    li   s3, 4              // terms left
    mv   s4, a0
    mv   s5, s2
    li   s6, 0              // sum
term:
    lb   t0, 0(s4)
    lb   t1, 0(s5)
    bgez t1, positive
    neg  t0, t0
    neg  t1, t1
positive:
    beqz t1, multiplied
bit:
    andi t2, t1, 1
    beqz t2, no_add
    add  s6, s6, t0
no_add:
    slli t0, t0, 1
    srli t1, t1, 1
    bnez t1, bit
multiplied:
    addi s4, s4, 1
    addi s5, s5, 4
    addi s3, s3, -1
    bnez s3, term
    sw   s6, 0(a2)
    addi a2, a2, 4
    addi s2, s2, 1
    addi s1, s1, -1
    bnez s1, col
    addi a0, a0, 4
    addi s0, s0, -1
    bnez s0, row
#include "check.inc"
#include "data.inc"
