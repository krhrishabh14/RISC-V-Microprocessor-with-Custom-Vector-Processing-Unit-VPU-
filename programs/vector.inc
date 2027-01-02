// Assembler macros for the custom vector instructions (opcode custom-0, 0x0b).
// Vector registers are given by number, for example: vlw 3, 16, a0
.macro vlw vd, offset, base
    .insn i 0x0b, 0, x\vd, \base, \offset
.endm
.macro vsw vs, offset, base
    .insn s 0x0b, 1, x\vs, \offset(\base)
.endm
.macro vadd vd, vs1, vs2
    .insn r 0x0b, 2, 0, x\vd, x\vs1, x\vs2
.endm
.macro vsub vd, vs1, vs2
    .insn r 0x0b, 2, 1, x\vd, x\vs1, x\vs2
.endm
.macro vmul vd, vs1, vs2
    .insn r 0x0b, 2, 2, x\vd, x\vs1, x\vs2
.endm
.macro vmclr
    .insn r 0x0b, 3, 0, x0, x0, x0
.endm
.macro vmmac vs1, vs2
    .insn r 0x0b, 3, 1, x0, x\vs1, x\vs2
.endm
.macro vmrow vd, row
    .insn r 0x0b, 3, 2, x\vd, x0, x\row
.endm
