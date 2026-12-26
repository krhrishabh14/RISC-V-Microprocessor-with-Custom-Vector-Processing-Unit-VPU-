module vector_regfile (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         we,
    input  logic [3:0]   waddr,
    input  logic [127:0] wdata,
    input  logic [3:0]   raddr1,
    input  logic [3:0]   raddr2,
    output logic [127:0] rdata1,
    output logic [127:0] rdata2
);
    logic [127:0] regs [0:15];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < 16; i++) regs[i] <= '0;
        end else if (we) begin
            regs[waddr] <= wdata;
        end
    end

    assign rdata1 = regs[raddr1];
    assign rdata2 = regs[raddr2];
endmodule
