// Compare result with expected. Ends with a0 = 0 if all 16 values match.
    la   t0, result
    la   t1, expected
    li   t2, 16
    li   a0, 0
compare:
    lw   t3, 0(t0)
    lw   t4, 0(t1)
    beq  t3, t4, same
    addi a0, a0, 1
same:
    addi t0, t0, 4
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, compare
    ecall
