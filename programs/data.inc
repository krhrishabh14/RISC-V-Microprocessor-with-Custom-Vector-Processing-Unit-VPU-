// Two 4x4 signed 8-bit matrices and their product.
.balign 16
mat_a:  .byte  1, 2, 3, 4,   -5, 6, -7, 8,   9, -10, 11, -12,   127, -128, 0, 1
mat_b:  .byte  2, 0, -1, 3,   4, -4, 5, 1,   -6, 7, 8, -9,   127, -128, 10, 1
expected:
        .word  500, -499, 73, -18
        .word  1072, -1097, 59, 62
        .word  -1612, 1653, -91, -94
        .word  -131, 384, -757, 254
result: .zero 64
