// 32 scalar registers. x0 always reads as zero. A value being written is
// visible to reads in the same cycle.
module regfile (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        we,
    input  logic [4:0]  waddr,
    input  logic [31:0] wdata,
    input  logic [4:0]  raddr1,
    input  logic [4:0]  raddr2,
    output logic [31:0] rdata1,
    output logic [31:0] rdata2
);
    logic [31:0] regs [0:31];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < 32; i++) regs[i] <= '0;
        end else if (we && waddr != 0) begin
            regs[waddr] <= wdata;
        end
    end

    assign rdata1 = (raddr1 == 0) ? '0 : (we && waddr == raddr1) ? wdata : regs[raddr1];
    assign rdata2 = (raddr2 == 0) ? '0 : (we && waddr == raddr2) ? wdata : regs[raddr2];
endmodule
