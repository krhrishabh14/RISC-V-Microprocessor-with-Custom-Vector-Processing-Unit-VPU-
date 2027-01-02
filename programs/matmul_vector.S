// 4x4 matrix product on the MAC array.
#include "vector.inc"
.globl _start
_start:
    la   a0, mat_a
    la   a1, mat_b
    la   a2, result
    vlw  0, 0, a0
    vlw  1, 0, a1
    vmclr
    vmmac 0, 1
    vmrow 2, 0
    vmrow 3, 1
    vmrow 4, 2
    vmrow 5, 3
    vsw  2, 0, a2
    vsw  3, 16, a2
    vsw  4, 32, a2
    vsw  5, 48, a2
#include "check.inc"
#include "data.inc"
