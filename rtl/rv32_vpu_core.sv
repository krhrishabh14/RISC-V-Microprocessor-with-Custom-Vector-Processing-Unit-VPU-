// Five-stage in-order RV32I core with a small vector unit.
//
//   IF -> ID -> EX -> MEM -> WB
//
// - Scalar results are forwarded from MEM and WB to EX. A load followed
//   directly by an instruction that uses it costs one stall cycle.
// - Branches and jumps are resolved in EX. A taken one costs two cycles.
// - A vector instruction waits in ID until its vector sources are in WB.
// - VMMAC holds EX for four cycles.
// - ECALL and EBREAK raise `halted`. Illegal instructions and misaligned
//   accesses raise `trapped`. Either one stops the core for good: there are
//   no CSRs, interrupts or trap handlers.
//
// Both memory ports answer reads in the same cycle. The data port is 128 bits
// wide and always addressed in units of 16 bytes.
module rv32_vpu_core
    import rv_pkg::*;
#(
    parameter logic [31:0] RESET_PC = 32'h0
) (
    input  logic         clk,
    input  logic         rst_n,

    output logic [31:0]  imem_addr,
    input  logic [31:0]  imem_rdata,

    output logic [31:0]  dmem_addr,
    output logic [15:0]  dmem_wstrb,
    output logic [127:0] dmem_wdata,
    input  logic [127:0] dmem_rdata,

    output logic         retired,   // one instruction completed this cycle
    output logic         halted,
    output logic         trapped
);
    logic stall_id, stall_ex, redirect, stop_ex;
    logic [31:0] redirect_pc;

    // ------------------------------------------------------------------ IF
    logic [31:0] pc;
    logic        stopped;   // a halt or trap has passed EX: fetch nothing more

    assign imem_addr = pc;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc      <= RESET_PC;
            stopped <= 1'b0;
        end else begin
            if (stop_ex) stopped <= 1'b1;
            if (redirect)                     pc <= redirect_pc;
            else if (!stall_id && !stall_ex)  pc <= pc + 32'd4;
        end
    end

    logic        id_valid;
    logic [31:0] id_pc, id_instr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_valid <= 1'b0;
            id_pc    <= '0;
            id_instr <= '0;
        end else if (redirect || stop_ex || stopped) begin
            id_valid <= 1'b0;
        end else if (!stall_id && !stall_ex) begin
            id_valid <= 1'b1;
            id_pc    <= pc;
            id_instr <= imem_rdata;
        end
    end

    // ------------------------------------------------------------------ ID
    ctrl_t        id_ctrl;
    logic [4:0]   id_rs1, id_rs2, id_rd;
    logic [31:0]  id_rdata1, id_rdata2;
    logic [127:0] id_vrf1, id_vrf2, id_vdata1, id_vdata2;

    logic         wb_reg_we, wb_vec_we;
    logic [4:0]   wb_rd;
    logic [31:0]  wb_data;
    logic [127:0] wb_vdata;

    assign id_rs1 = id_instr[19:15];
    assign id_rs2 = id_instr[24:20];
    assign id_rd  = id_instr[11:7];

    decoder u_decoder (.instr(id_instr), .ctrl(id_ctrl));

    regfile u_regfile (
        .clk, .rst_n,
        .we(wb_reg_we), .waddr(wb_rd), .wdata(wb_data),
        .raddr1(id_rs1), .raddr2(id_rs2),
        .rdata1(id_rdata1), .rdata2(id_rdata2)
    );

    vector_regfile u_vregfile (
        .clk, .rst_n,
        .we(wb_vec_we), .waddr(wb_rd[3:0]), .wdata(wb_vdata),
        .raddr1(id_rs1[3:0]), .raddr2(id_rs2[3:0]),
        .rdata1(id_vrf1), .rdata2(id_vrf2)
    );

    // The vector register file has no internal bypass, so add one for WB.
    assign id_vdata1 = (wb_vec_we && wb_rd[3:0] == id_rs1[3:0]) ? wb_vdata : id_vrf1;
    assign id_vdata2 = (wb_vec_we && wb_rd[3:0] == id_rs2[3:0]) ? wb_vdata : id_vrf2;

    // ID/EX registers
    logic         ex_valid;
    // verilator lint_off UNUSEDSIGNAL
    ctrl_t        ex_ctrl;      // the uses_* fields only matter in ID
    // verilator lint_on UNUSEDSIGNAL
    logic [31:0]  ex_pc, ex_rdata1, ex_rdata2;
    logic [127:0] ex_vdata1, ex_vdata2;
    logic [4:0]   ex_rs1, ex_rs2, ex_rd;
    logic [2:0]   ex_funct3;

    // EX/MEM registers
    logic         mem_valid, mem_halt, mem_trap;
    logic         mem_reg_write, mem_vec_write, mem_read, mem_vec;
    logic [15:0]  mem_wstrb;
    logic [31:0]  mem_result;
    logic [127:0] mem_vdata, mem_wdata;
    logic [4:0]   mem_rd;
    logic [2:0]   mem_funct3;

    logic load_use, vec_hazard;

    function automatic logic reads_vec(logic [4:0] rd);
        return (id_ctrl.uses_vs1 && id_rs1 == rd) || (id_ctrl.uses_vs2 && id_rs2 == rd);
    endfunction

    assign load_use = ex_valid && ex_ctrl.mem_read && ex_ctrl.reg_write && ex_rd != 0 &&
                      ((id_ctrl.uses_rs1 && id_rs1 == ex_rd) ||
                       (id_ctrl.uses_rs2 && id_rs2 == ex_rd));
    assign vec_hazard =
        (ex_valid  && ex_ctrl.vec_write && reads_vec(ex_rd)) ||
        (mem_valid && mem_vec_write     && reads_vec(mem_rd));
    assign stall_id = id_valid && (load_use || vec_hazard);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ex_valid  <= 1'b0;
            ex_ctrl   <= '0;
            ex_pc     <= '0;
            ex_rdata1 <= '0;
            ex_rdata2 <= '0;
            ex_vdata1 <= '0;
            ex_vdata2 <= '0;
            ex_rs1    <= '0;
            ex_rs2    <= '0;
            ex_rd     <= '0;
            ex_funct3 <= '0;
        end else if (!stall_ex) begin
            ex_valid  <= id_valid && !stall_id && !redirect && !stop_ex;
            ex_ctrl   <= id_ctrl;
            ex_pc     <= id_pc;
            ex_rdata1 <= id_rdata1;
            ex_rdata2 <= id_rdata2;
            ex_vdata1 <= id_vdata1;
            ex_vdata2 <= id_vdata2;
            ex_rs1    <= id_rs1;
            ex_rs2    <= id_rs2;
            ex_rd     <= id_rd;
            ex_funct3 <= id_instr[14:12];
        end
    end

    // ------------------------------------------------------------------ EX
    logic [31:0] ex_a, ex_b, alu_a, alu_b, alu_y;

    // Newest value first. A load in MEM never matches: load_use prevents it.
    function automatic logic [31:0] forward(logic [4:0] rs, logic [31:0] value);
        if (rs != 0 && mem_valid && mem_reg_write && mem_rd == rs) return mem_result;
        if (rs != 0 && wb_reg_we && wb_rd == rs)                   return wb_data;
        return value;
    endfunction

    always_comb begin
        ex_a = forward(ex_rs1, ex_rdata1);
        ex_b = forward(ex_rs2, ex_rdata2);
        unique case (ex_ctrl.a_sel)
            A_PC:    alu_a = ex_pc;
            A_ZERO:  alu_a = '0;
            default: alu_a = ex_a;
        endcase
        alu_b = ex_ctrl.b_imm ? ex_ctrl.imm : ex_b;
    end

    alu u_alu (.op(ex_ctrl.alu_op), .a(alu_a), .b(alu_b), .y(alu_y));

    logic        taken, ex_misaligned, ex_trap;
    logic [31:0] target;

    always_comb begin
        unique case (ex_funct3)
            3'b000:  taken = ex_a == ex_b;
            3'b001:  taken = ex_a != ex_b;
            3'b100:  taken = $signed(ex_a) < $signed(ex_b);
            3'b101:  taken = $signed(ex_a) >= $signed(ex_b);
            3'b110:  taken = ex_a < ex_b;
            3'b111:  taken = ex_a >= ex_b;
            default: taken = 1'b0;
        endcase
        taken  = ex_ctrl.jump || (ex_ctrl.branch && taken);
        target = (ex_ctrl.jalr ? ex_a : ex_pc) + ex_ctrl.imm;
        if (ex_ctrl.jalr) target[0] = 1'b0;

        ex_misaligned = taken && target[1];
        if (ex_ctrl.mem_read || ex_ctrl.mem_write) begin
            if (ex_ctrl.vec_mem) ex_misaligned = alu_y[3:0] != 0;
            else unique case (ex_funct3[1:0])
                2'b01:   ex_misaligned = alu_y[0];
                2'b10:   ex_misaligned = alu_y[1:0] != 0;
                default: ex_misaligned = 1'b0;
            endcase
        end
    end

    assign ex_trap     = ex_ctrl.illegal || ex_misaligned;
    assign stop_ex     = ex_valid && (ex_trap || ex_ctrl.halt);
    assign redirect    = ex_valid && taken && !ex_trap;
    assign redirect_pc = target;

    // Vector unit
    logic         mac_start, mac_done;
    logic [127:0] mac_row, ex_vresult;

    assign mac_start = ex_valid && ex_ctrl.mac_op == MAC_RUN;
    assign stall_ex  = mac_start && !mac_done;

    mac_array u_mac (
        .clk, .rst_n,
        .clear(ex_valid && ex_ctrl.mac_op == MAC_CLEAR),
        .start(mac_start), .a(ex_vdata1), .b(ex_vdata2), .done(mac_done),
        .row(ex_rs2[1:0]), .row_data(mac_row)
    );

    always_comb begin
        ex_vresult = mac_row;
        for (int i = 0; i < 4; i++) begin
            unique case (ex_ctrl.vec_op)
                V_ADD: ex_vresult[32*i +: 32] = ex_vdata1[32*i +: 32] + ex_vdata2[32*i +: 32];
                V_SUB: ex_vresult[32*i +: 32] = ex_vdata1[32*i +: 32] - ex_vdata2[32*i +: 32];
                V_MUL: ex_vresult[32*i +: 32] = ex_vdata1[32*i +: 32] * ex_vdata2[32*i +: 32];
                default: ;
            endcase
        end
    end

    // Place store data on the right bytes of the 128-bit port.
    logic [15:0]  ex_wstrb;
    logic [127:0] ex_wdata;

    always_comb begin
        ex_wdata = ex_ctrl.vec_mem ? ex_vdata2 : 128'(ex_b) << {alu_y[3:0], 3'b000};
        unique case (ex_funct3[1:0])
            2'b00:   ex_wstrb = 16'h0001 << alu_y[3:0];
            2'b01:   ex_wstrb = 16'h0003 << alu_y[3:0];
            default: ex_wstrb = 16'h000f << alu_y[3:0];
        endcase
        if (ex_ctrl.vec_mem) ex_wstrb = '1;
        if (!ex_ctrl.mem_write) ex_wstrb = '0;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_valid     <= 1'b0;
            mem_halt      <= 1'b0;
            mem_trap      <= 1'b0;
            mem_reg_write <= 1'b0;
            mem_vec_write <= 1'b0;
            mem_read      <= 1'b0;
            mem_vec       <= 1'b0;
            mem_wstrb     <= '0;
            mem_result    <= '0;
            mem_vdata     <= '0;
            mem_wdata     <= '0;
            mem_rd        <= '0;
            mem_funct3    <= '0;
        end else begin
            mem_valid     <= ex_valid && !stall_ex;
            mem_halt      <= ex_ctrl.halt;
            mem_trap      <= ex_trap;
            mem_reg_write <= ex_ctrl.reg_write && !ex_trap;
            mem_vec_write <= ex_ctrl.vec_write && !ex_trap;
            mem_read      <= ex_ctrl.mem_read;
            mem_vec       <= ex_ctrl.vec_mem;
            mem_wstrb     <= ex_trap ? '0 : ex_wstrb;
            mem_result    <= ex_ctrl.jump ? ex_pc + 32'd4 : alu_y;
            mem_vdata     <= ex_vresult;
            mem_wdata     <= ex_wdata;
            mem_rd        <= ex_rd;
            mem_funct3    <= ex_funct3;
        end
    end

    // ----------------------------------------------------------------- MEM
    logic [31:0] load_word, load_value;

    assign dmem_addr  = {mem_result[31:4], 4'b0000};
    assign dmem_wstrb = mem_valid ? mem_wstrb : '0;
    assign dmem_wdata = mem_wdata;
    assign load_word  = 32'(dmem_rdata >> {mem_result[3:0], 3'b000});

    always_comb begin
        unique case (mem_funct3)
            3'b000:  load_value = {{24{load_word[7]}}, load_word[7:0]};
            3'b001:  load_value = {{16{load_word[15]}}, load_word[15:0]};
            3'b100:  load_value = {24'b0, load_word[7:0]};
            3'b101:  load_value = {16'b0, load_word[15:0]};
            default: load_value = load_word;
        endcase
    end

    logic wb_valid, wb_reg_write, wb_vec_write, wb_halt, wb_trap;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wb_valid     <= 1'b0;
            wb_reg_write <= 1'b0;
            wb_vec_write <= 1'b0;
            wb_halt      <= 1'b0;
            wb_trap      <= 1'b0;
            wb_rd        <= '0;
            wb_data      <= '0;
            wb_vdata     <= '0;
        end else begin
            wb_valid     <= mem_valid;
            wb_reg_write <= mem_reg_write;
            wb_vec_write <= mem_vec_write;
            wb_halt      <= mem_halt;
            wb_trap      <= mem_trap;
            wb_rd        <= mem_rd;
            wb_data      <= mem_read ? load_value : mem_result;
            wb_vdata     <= (mem_read && mem_vec) ? dmem_rdata : mem_vdata;
        end
    end

    // ------------------------------------------------------------------ WB
    assign wb_reg_we = wb_valid && wb_reg_write && wb_rd != 0;
    assign wb_vec_we = wb_valid && wb_vec_write;
    assign retired   = wb_valid && !wb_trap;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            halted  <= 1'b0;
            trapped <= 1'b0;
        end else if (wb_valid) begin
            if (wb_halt) halted  <= 1'b1;
            if (wb_trap) trapped <= 1'b1;
        end
    end
endmodule
