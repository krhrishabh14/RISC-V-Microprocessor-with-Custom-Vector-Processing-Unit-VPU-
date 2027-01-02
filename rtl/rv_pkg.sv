// Types shared by the decoder and the pipeline.
package rv_pkg;
    typedef enum logic [3:0] {
        ALU_ADD, ALU_SUB, ALU_SLL, ALU_SLT, ALU_SLTU, ALU_XOR,
        ALU_SRL, ALU_SRA, ALU_OR, ALU_AND
    } alu_op_t;

    typedef enum logic [1:0] { A_RS1, A_PC, A_ZERO } a_sel_t;
    typedef enum logic [2:0] { V_NONE, V_ADD, V_SUB, V_MUL, V_ROW } vec_op_t;
    typedef enum logic [1:0] { MAC_IDLE, MAC_CLEAR, MAC_RUN } mac_op_t;

    typedef struct packed {
        logic        illegal;
        logic        halt;        // ECALL or EBREAK
        logic        reg_write;
        logic        mem_read;
        logic        mem_write;
        logic        branch;
        logic        jump;        // JAL or JALR
        logic        jalr;
        alu_op_t     alu_op;
        a_sel_t      a_sel;
        logic        b_imm;
        logic [31:0] imm;
        logic        uses_rs1;
        logic        uses_rs2;
        logic        vec_mem;     // the memory access is 128 bits wide
        logic        vec_write;
        logic        uses_vs1;
        logic        uses_vs2;
        vec_op_t     vec_op;
        mac_op_t     mac_op;
    } ctrl_t;
endpackage
