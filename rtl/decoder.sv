// Combinational decoder for RV32I and the custom vector instructions.
module decoder
    import rv_pkg::*;
(
    input  logic [31:0] instr,
    output ctrl_t       ctrl
);
    logic [2:0] funct3;
    logic [6:0] funct7;
    assign funct3 = instr[14:12];
    assign funct7 = instr[31:25];

    logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;
    assign imm_i = {{20{instr[31]}}, instr[31:20]};
    assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    assign imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    assign imm_u = {instr[31:12], 12'b0};
    assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    // Only v0 to v15 exist, so the top bit of a vector register field is zero.
    logic vd_ok, vs1_ok, vs2_ok;
    assign vd_ok  = !instr[11];
    assign vs1_ok = !instr[19];
    assign vs2_ok = !instr[24];

    function automatic alu_op_t int_op(logic [2:0] f3, logic alt);
        unique case (f3)
            3'b000: return alt ? ALU_SUB : ALU_ADD;
            3'b001: return ALU_SLL;
            3'b010: return ALU_SLT;
            3'b011: return ALU_SLTU;
            3'b100: return ALU_XOR;
            3'b101: return alt ? ALU_SRA : ALU_SRL;
            3'b110: return ALU_OR;
            3'b111: return ALU_AND;
        endcase
    endfunction

    always_comb begin
        ctrl = '0;
        unique case (instr[6:0])
            7'b0110111: begin // LUI
                ctrl.reg_write = 1; ctrl.a_sel = A_ZERO; ctrl.b_imm = 1; ctrl.imm = imm_u;
            end
            7'b0010111: begin // AUIPC
                ctrl.reg_write = 1; ctrl.a_sel = A_PC; ctrl.b_imm = 1; ctrl.imm = imm_u;
            end
            7'b1101111: begin // JAL
                ctrl.reg_write = 1; ctrl.jump = 1; ctrl.imm = imm_j;
            end
            7'b1100111: begin // JALR
                ctrl.reg_write = 1; ctrl.jump = 1; ctrl.jalr = 1; ctrl.imm = imm_i;
                ctrl.uses_rs1 = 1;
                ctrl.illegal = funct3 != 0;
            end
            7'b1100011: begin // Branches
                ctrl.branch = 1; ctrl.imm = imm_b;
                ctrl.uses_rs1 = 1; ctrl.uses_rs2 = 1;
                ctrl.illegal = funct3[2:1] == 2'b01;
            end
            7'b0000011: begin // Loads
                ctrl.reg_write = 1; ctrl.mem_read = 1; ctrl.b_imm = 1; ctrl.imm = imm_i;
                ctrl.uses_rs1 = 1;
                ctrl.illegal = funct3 == 3'b011 || funct3[2:1] == 2'b11;
            end
            7'b0100011: begin // Stores
                ctrl.mem_write = 1; ctrl.b_imm = 1; ctrl.imm = imm_s;
                ctrl.uses_rs1 = 1; ctrl.uses_rs2 = 1;
                ctrl.illegal = funct3[2] || funct3[1:0] == 2'b11;
            end
            7'b0010011: begin // Register-immediate
                ctrl.reg_write = 1; ctrl.b_imm = 1; ctrl.imm = imm_i;
                ctrl.uses_rs1 = 1;
                ctrl.alu_op = int_op(funct3, funct3 == 3'b101 && instr[30]);
                if (funct3 == 3'b001) ctrl.illegal = funct7 != 0;
                if (funct3 == 3'b101) ctrl.illegal = (funct7 & 7'b1011111) != 0;
            end
            7'b0110011: begin // Register-register
                ctrl.reg_write = 1; ctrl.uses_rs1 = 1; ctrl.uses_rs2 = 1;
                ctrl.alu_op = int_op(funct3, instr[30]);
                ctrl.illegal = !(funct7 == 0 ||
                    (funct7 == 7'b0100000 && (funct3 == 3'b000 || funct3 == 3'b101)));
            end
            7'b0001111: ctrl.illegal = funct3 != 0; // FENCE does nothing here
            7'b1110011: begin // ECALL, EBREAK
                ctrl.halt    = instr == 32'h00000073 || instr == 32'h00100073;
                ctrl.illegal = !ctrl.halt;
            end
            7'b0001011: begin // custom-0: the vector instructions
                unique case (funct3)
                    3'b000: begin // VLW vd, imm(rs1)
                        ctrl.mem_read = 1; ctrl.vec_mem = 1; ctrl.vec_write = 1;
                        ctrl.b_imm = 1; ctrl.imm = imm_i; ctrl.uses_rs1 = 1;
                        ctrl.illegal = !vd_ok;
                    end
                    3'b001: begin // VSW vs2, imm(rs1)
                        ctrl.mem_write = 1; ctrl.vec_mem = 1; ctrl.uses_vs2 = 1;
                        ctrl.b_imm = 1; ctrl.imm = imm_s; ctrl.uses_rs1 = 1;
                        ctrl.illegal = !vs2_ok;
                    end
                    3'b010: begin // VADD, VSUB, VMUL: four 32-bit lanes
                        ctrl.vec_write = 1; ctrl.uses_vs1 = 1; ctrl.uses_vs2 = 1;
                        ctrl.illegal = !(vd_ok && vs1_ok && vs2_ok);
                        unique case (funct7)
                            7'd0: ctrl.vec_op = V_ADD;
                            7'd1: ctrl.vec_op = V_SUB;
                            7'd2: ctrl.vec_op = V_MUL;
                            default: ctrl.illegal = 1;
                        endcase
                    end
                    3'b011: begin // The 4x4 MAC array
                        unique case (funct7)
                            7'd0: begin // VMCLR
                                ctrl.mac_op  = MAC_CLEAR;
                                ctrl.illegal = {instr[24:15], instr[11:7]} != 0;
                            end
                            7'd1: begin // VMMAC vs1, vs2
                                ctrl.mac_op = MAC_RUN; ctrl.uses_vs1 = 1; ctrl.uses_vs2 = 1;
                                ctrl.illegal = !(vs1_ok && vs2_ok) || instr[11:7] != 0;
                            end
                            7'd2: begin // VMROW vd, row
                                ctrl.vec_op = V_ROW; ctrl.vec_write = 1;
                                ctrl.illegal = !vd_ok || instr[19:15] != 0 || instr[24:22] != 0;
                            end
                            default: ctrl.illegal = 1;
                        endcase
                    end
                    default: ctrl.illegal = 1;
                endcase
            end
            default: ctrl.illegal = 1;
        endcase

        // An illegal instruction must have no side effects.
        if (ctrl.illegal) begin
            ctrl = '0;
            ctrl.illegal = 1;
        end
    end
endmodule
